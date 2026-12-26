import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_turn_changes.dart';
import 'package:teampilot/services/chat/chat_turn_changes_controller.dart';

class _FakeLoader implements GitTurnChangesLoader {
  _FakeLoader({this.root = '/repo', this.status = ''});

  String? root;
  String status;
  Object? failure;
  final List<Completer<void>> _gates = [];
  int rootCalls = 0;
  int statusCalls = 0;

  Completer<void> gate() {
    final completer = Completer<void>();
    _gates.add(completer);
    return completer;
  }

  @override
  Future<String?> repoRoot(String directory) async {
    rootCalls++;
    return root;
  }

  @override
  Future<String> statusPorcelain(String root) async {
    statusCalls++;
    final out = status;
    final gate = _gates.isNotEmpty ? _gates.removeAt(0) : null;
    if (gate != null) await gate.future;
    final failed = failure;
    if (failed != null) throw failed;
    return out;
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 32; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const _tracked = '1 .M N... 100644 100644 100644 0 0 ';

String _status(String body) => '# branch.head main\n$body';

/// The hub cache is disabled by default here so every call that *should* reach
/// git is visible in [loader.statusCalls]; the caching behaviour itself is
/// covered by the dedicated test below and by the hub tests.
ChatTurnChangesController _controller(
  _FakeLoader loader, {
  ChatTurnChangesHub? hub,
  String targetId = 'local',
  String directory = '/repo',
  Duration timeout = const Duration(seconds: 5),
}) => ChatTurnChangesController(
  hub: hub ?? ChatTurnChangesHub(cacheTtl: Duration.zero),
  targetId: targetId,
  directory: directory,
  loader: loader,
  timeout: timeout,
);

void main() {
  group('ChatTurnChangesController', () {
    test('reports only what changed since the turn baseline', () async {
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final controller = _controller(loader);
      addTearDown(controller.dispose);

      controller.beginTurn();
      await _settle();
      expect(loader.statusCalls, 1, reason: 'baseline captured');

      loader.status = _status(
        ['${_tracked}lib/a.dart', '? lib/b.dart'].join('\n'),
      );
      await controller.endTurn();

      final state = controller.state.value;
      expect(state.phase, ChatTurnChangesPhase.ready);
      expect(state.scope, ChatTurnChangesScope.turn);
      expect(state.entries.map((e) => e.path).toList(), ['lib/b.dart']);
      expect(state.total, 1);
      expect(state.branch, 'main');
    });

    test('an unchanged work tree reports no turn changes', () async {
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final controller = _controller(loader);
      addTearDown(controller.dispose);

      controller.beginTurn();
      await _settle();
      await controller.endTurn();

      final state = controller.state.value;
      expect(state.scope, ChatTurnChangesScope.none);
      expect(state.hasChanges, isFalse);
      expect(state.phase, ChatTurnChangesPhase.ready);
    });

    test('without a baseline only the work tree scope is claimed', () async {
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final controller = _controller(loader);
      addTearDown(controller.dispose);

      // The turn ends before the baseline `git status` came back: an older or
      // later read can not be attributed to this turn.
      final baselineGate = loader.gate();
      final turnGate = loader.gate();
      controller.beginTurn();
      await _settle();
      final ending = controller.endTurn();
      await _settle();
      loader.status = _status('${_tracked}lib/a.dart\n? lib/other.dart');
      baselineGate.complete();
      await _settle();
      turnGate.complete();
      await ending;

      final state = controller.state.value;
      expect(state.scope, ChatTurnChangesScope.worktree);
      expect(state.entries.map((e) => e.path).toList(), [
        'lib/a.dart',
        'lib/other.dart',
      ]);
    });

    test(
      'a parallel turn on the same work tree blocks turn attribution',
      () async {
        final hub = ChatTurnChangesHub(cacheTtl: Duration.zero);
        final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
        final first = ChatTurnChangesController(
          hub: hub,
          targetId: 'local',
          directory: '/repo',
          loader: loader,
        );
        final second = ChatTurnChangesController(
          hub: hub,
          targetId: 'local',
          directory: '/repo',
          loader: loader,
        );
        addTearDown(first.dispose);
        addTearDown(second.dispose);

        first.beginTurn();
        second.beginTurn();
        await _settle();
        // The two batches share one baseline request.
        expect(loader.statusCalls, 1);

        loader.status = _status('${_tracked}lib/a.dart\n? lib/mine.dart');
        await second.endTurn();
        expect(second.state.value.scope, ChatTurnChangesScope.worktree);
        expect(second.state.value.total, 2);

        // `first` shared the work tree with `second` for its whole window, so
        // `second` finishing first does not hand the delta to `first`.
        await first.endTurn();
        expect(first.state.value.scope, ChatTurnChangesScope.worktree);
        expect(first.state.value.total, 2);

        // A turn that runs alone afterwards may claim its own delta again.
        first.beginTurn();
        await _settle();
        loader.status = _status(
          [
            '${_tracked}lib/a.dart',
            '? lib/mine.dart',
            '? lib/later.dart',
          ].join('\n'),
        );
        await first.endTurn();
        expect(first.state.value.scope, ChatTurnChangesScope.turn);
        expect(first.state.value.entries.map((e) => e.path).toList(), [
          'lib/later.dart',
        ]);
      },
    );

    test('a parallel turn in another work tree or target is ignored', () async {
      final hub = ChatTurnChangesHub(cacheTtl: Duration.zero);
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final here = ChatTurnChangesController(
        hub: hub,
        targetId: 'local',
        directory: '/repo',
        loader: loader,
      );
      final there = ChatTurnChangesController(
        hub: hub,
        targetId: 'local',
        directory: '/other',
        loader: _FakeLoader(
          root: '/repo-2',
          status: _status('${_tracked}lib/x.dart'),
        ),
      );
      addTearDown(here.dispose);
      addTearDown(there.dispose);

      there.beginTurn();
      here.beginTurn();
      await _settle();
      loader.status = _status('${_tracked}lib/a.dart\n? lib/mine.dart');
      await here.endTurn();

      expect(here.state.value.scope, ChatTurnChangesScope.turn);
    });

    test(
      'a slow host keeps the last good entries and updates when it lands',
      () async {
        final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
        final controller = _controller(
          loader,
          timeout: const Duration(milliseconds: 40),
        );
        addTearDown(controller.dispose);

        controller.beginTurn();
        await _settle();
        loader.status = _status('? lib/slow.dart');
        final slowGate = loader.gate();
        final ending = controller.endTurn();
        await Future<void>.delayed(const Duration(milliseconds: 90));
        // endTurn itself never blocks the caller.
        var state = controller.state.value;
        expect(state.slow, isTrue);
        expect(state.phase, ChatTurnChangesPhase.ready);
        expect(state.entries, isEmpty, reason: 'nothing good yet');

        slowGate.complete();
        await ending;
        await _settle();
        state = controller.state.value;
        expect(state.slow, isFalse);
        expect(state.entries.single.path, 'lib/slow.dart');
        expect(state.scope, ChatTurnChangesScope.turn);
      },
    );

    test('a disconnected host surfaces an error and recovers', () async {
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final controller = _controller(loader);
      addTearDown(controller.dispose);

      controller.beginTurn();
      await _settle();
      loader.failure = Exception('Connection closed');
      await controller.endTurn();

      var state = controller.state.value;
      expect(state.phase, ChatTurnChangesPhase.failed);
      expect(state.error, contains('Connection closed'));
      expect(state.entries, isEmpty);

      loader.failure = null;
      await controller.refresh();
      state = controller.state.value;
      expect(state.phase, ChatTurnChangesPhase.ready);
      expect(state.error, isNull);
      expect(state.scope, ChatTurnChangesScope.worktree);
      expect(state.entries.single.path, 'lib/a.dart');
    });

    test('outside a repository nothing is shown', () async {
      final loader = _FakeLoader(root: null);
      final controller = _controller(loader, directory: '/tmp');
      addTearDown(controller.dispose);

      controller.beginTurn();
      await _settle();
      await controller.endTurn();

      final state = controller.state.value;
      expect(state.scope, ChatTurnChangesScope.none);
      expect(state.phase, ChatTurnChangesPhase.ready);
      expect(state.hasChanges, isFalse);
      expect(loader.statusCalls, 0);
    });

    test('repeated transcript events do not re-run git', () async {
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final controller = _controller(loader);
      addTearDown(controller.dispose);

      const idle = ChatTranscriptSnapshot(sessionId: 's1');
      controller.handleTranscript(idle);
      await _settle();
      expect(loader.statusCalls, 0, reason: 'idle never asks git');

      const busy = ChatTranscriptSnapshot(sessionId: 's1', busy: true);
      controller.handleTranscript(busy);
      controller.handleTranscript(busy);
      await _settle();
      expect(loader.statusCalls, 1);

      controller.handleTranscript(idle);
      controller.handleTranscript(idle);
      controller.handleTranscript(idle);
      await _settle();
      expect(loader.statusCalls, 2, reason: 'one baseline, one refresh');
      expect(controller.state.value.scope, ChatTurnChangesScope.none);
      expect(controller.state.value.hasChanges, isFalse);

      // Another busy/idle cycle is a new turn and refreshes once.
      controller.handleTranscript(busy);
      await _settle();
      controller.handleTranscript(idle);
      await _settle();
      expect(loader.statusCalls, 4);
    });

    test('switching CLI session mid-turn drops the baseline', () async {
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final controller = _controller(loader);
      addTearDown(controller.dispose);

      controller.beginTurn();
      await _settle();
      expect(loader.statusCalls, 1, reason: 'baseline captured');

      // Another session starts inside this turn's window: the baseline read
      // belongs to someone else's work tree state.
      controller.handleTranscript(
        const ChatTranscriptSnapshot(sessionId: 's2', busy: true),
      );
      loader.status = _status('${_tracked}lib/a.dart\n? lib/x.dart');
      await controller.endTurn();

      expect(controller.state.value.scope, ChatTurnChangesScope.worktree);
      expect(controller.state.value.entries.map((e) => e.path).toList(), [
        'lib/a.dart',
        'lib/x.dart',
      ]);
    });

    test('stays idle until a runtime context resolves, then works', () async {
      final hub = ChatTurnChangesHub(cacheTtl: Duration.zero);
      final controller = ChatTurnChangesController(
        hub: hub,
        targetId: 'local',
        directory: '/repo',
      );
      addTearDown(controller.dispose);

      controller.beginTurn();
      await _settle();
      await controller.endTurn();
      expect(controller.isReady, isFalse);
      expect(controller.state.value.phase, ChatTurnChangesPhase.idle);

      final loader = _FakeLoader(status: _status('? lib/a.dart'));
      controller.retarget(loader: loader);
      await controller.refresh();
      expect(controller.isReady, isTrue);
      expect(controller.state.value.entries.single.path, 'lib/a.dart');
      expect(loader.statusCalls, 1);
    });

    test('a refresh shows checking before the entries land', () async {
      final loader = _FakeLoader(status: _status('? lib/a.dart'));
      final controller = _controller(loader);
      addTearDown(controller.dispose);
      final phases = <ChatTurnChangesPhase>[];
      controller.state.addListener(
        () => phases.add(controller.state.value.phase),
      );

      final gate = loader.gate();
      final refreshing = controller.refresh();
      await _settle();
      expect(controller.state.value.phase, ChatTurnChangesPhase.checking);
      gate.complete();
      await refreshing;

      expect(controller.state.value.phase, ChatTurnChangesPhase.ready);
      expect(phases, [
        ChatTurnChangesPhase.checking,
        ChatTurnChangesPhase.ready,
      ]);
    });

    test('retargeting resets state for another work tree', () async {
      final loader = _FakeLoader(status: _status('? lib/a.dart'));
      final controller = _controller(loader);
      addTearDown(controller.dispose);

      await controller.refresh();
      expect(controller.state.value.hasChanges, isTrue);

      controller.retarget(directory: '/other');
      expect(controller.state.value.phase, ChatTurnChangesPhase.idle);
      expect(controller.state.value.entries, isEmpty);
    });

    test('retargeting mid-turn releases the work tree', () async {
      final hub = ChatTurnChangesHub(cacheTtl: Duration.zero);
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final moved = ChatTurnChangesController(
        hub: hub,
        targetId: 'local',
        directory: '/repo',
        loader: loader,
      );
      final neighbour = ChatTurnChangesController(
        hub: hub,
        targetId: 'local',
        directory: '/repo',
        loader: loader,
      );
      addTearDown(moved.dispose);
      addTearDown(neighbour.dispose);

      moved.beginTurn();
      await _settle();
      // The pane now points at another work tree, so its turn mark for the old
      // one must go with it.
      moved.retarget(directory: '/other');

      neighbour.beginTurn();
      await _settle();
      loader.status = _status('${_tracked}lib/a.dart\n? lib/mine.dart');
      await neighbour.endTurn();
      expect(neighbour.state.value.scope, ChatTurnChangesScope.turn);
    });

    test('disposing a pane mid-turn releases the work tree', () async {
      final hub = ChatTurnChangesHub(cacheTtl: Duration.zero);
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final doomed = ChatTurnChangesController(
        hub: hub,
        targetId: 'local',
        directory: '/repo',
        loader: loader,
      );
      final survivor = ChatTurnChangesController(
        hub: hub,
        targetId: 'local',
        directory: '/repo',
        loader: loader,
      );
      addTearDown(survivor.dispose);

      doomed.beginTurn();
      await _settle();
      doomed.dispose();

      survivor.beginTurn();
      await _settle();
      loader.status = _status('${_tracked}lib/a.dart\n? lib/mine.dart');
      await survivor.endTurn();
      expect(survivor.state.value.scope, ChatTurnChangesScope.turn);
    });

    test('a truncated change list can not claim a turn delta', () async {
      final hub = ChatTurnChangesHub(cacheTtl: Duration.zero, maxEntries: 1);
      final loader = _FakeLoader(status: _status('? lib/a.dart\n? lib/b.dart'));
      final controller = _controller(loader, hub: hub);
      addTearDown(controller.dispose);

      controller.beginTurn();
      await _settle();
      await controller.endTurn();

      final state = controller.state.value;
      expect(state.scope, ChatTurnChangesScope.worktree);
      expect(state.entries, hasLength(1));
      expect(state.total, 2);
      expect(state.truncated, isTrue);
    });

    test('a new turn reuses what the previous turn end just read', () async {
      // A real (non-zero) cache window: the baseline of a new turn does not
      // spawn another `git status` for the snapshot the last turn end forced.
      final hub = ChatTurnChangesHub(clock: () => DateTime(2024));
      final loader = _FakeLoader(status: _status('? lib/a.dart'));
      final controller = _controller(loader, hub: hub);
      addTearDown(controller.dispose);

      controller.beginTurn();
      await _settle();
      await controller.endTurn();
      expect(loader.statusCalls, 2);

      controller.beginTurn();
      await _settle();
      expect(loader.statusCalls, 2, reason: 'baseline reused the cache');

      await controller.endTurn();
      expect(loader.statusCalls, 3, reason: 'the turn end always refreshes');
    });

    test(
      'a failed refresh keeps entries but stops calling them turn work',
      () async {
        final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
        final controller = _controller(loader);
        addTearDown(controller.dispose);

        controller.beginTurn();
        await _settle();
        loader.status = _status('${_tracked}lib/a.dart\n? lib/b.dart');
        await controller.endTurn();
        expect(controller.state.value.scope, ChatTurnChangesScope.turn);

        loader.failure = Exception('Connection closed');
        await controller.refresh();
        final state = controller.state.value;
        expect(state.phase, ChatTurnChangesPhase.failed);
        expect(state.scope, ChatTurnChangesScope.worktree);
        expect(state.entries.single.path, 'lib/b.dart');
      },
    );
  });
}
