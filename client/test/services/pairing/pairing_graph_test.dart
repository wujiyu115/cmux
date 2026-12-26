import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_transcript_session.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/io/local_filesystem.dart';
import 'package:teampilot/services/pairing/pairing_graph.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';

class _Agent extends Mock implements RpcChat {}

typedef _Data = Map<String, Object?>;

const _ready = ChatTranscriptSnapshot(controls: ChatControls(ready: true));

final _spec = const WorkspaceTerminalLocalSpec('shell');

_Agent _worker(String dir, ValueNotifier<ChatTranscriptSnapshot> state) {
  final agent = _Agent();
  when(() => agent.transcript).thenReturn(state);
  when(() => agent.directory).thenReturn(dir);
  when(
    () => agent.dispatchConfirmed(
      any(),
      any(),
      requestId: any(named: 'requestId'),
    ),
  ).thenReturn(true);
  return agent;
}

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void _finish(ValueNotifier<ChatTranscriptSnapshot> state, String outcome) {
  state.value = const ChatTranscriptSnapshot(
    busy: true,
    controls: ChatControls(ready: true),
  );
  state.value = ChatTranscriptSnapshot(
    controls: ChatControls(ready: true, turnOutcome: outcome),
  );
}

List<_Data> _tasks(_Data reply) => (reply['tasks'] as List).cast<_Data>();

void main() {
  late WorkspaceTerminalRegistry registry;
  late AgentCliSessionService sessions;
  late Directory temp;
  final target = RuntimeTarget.local();

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('tp-graph');
    registry = WorkspaceTerminalRegistry();
    sessions = AgentCliSessionService(
      resolveContext: (_) async => RuntimeContext(
        target: target,
        filesystem: LocalFilesystem(),
        home: temp.path,
        cwd: temp.path,
        appDataRoot: temp.path,
        paths: AppPaths(temp.path),
      ),
    );
  });
  tearDown(() async {
    registry.disposeAll();
    await temp.delete(recursive: true);
  });

  WorkspaceTerminalEntry pane(String workspace) => registry
      .groupFor(workspace)
      .addEntry(
        cwd: temp.path,
        spec: _spec,
        session: TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
        ),
        select: true,
        mode: PaneMode.chat,
        chatAgentCommand: NativeChatCommand.codex.setting,
      );

  void attach(WorkspaceTerminalEntry entry, RpcChat agent) {
    registry.chatTranscripts.register(
      entry.id,
      ChatTranscriptSession(
        paneId: entry.id,
        resolveContext: sessions.resolveContextFor,
        target: () => target,
        directory: () => temp.path,
        startedAt: DateTime.now(),
        rpc: agent,
      ),
    );
  }

  test('view and mutations stay inside the subscribed group', () async {
    final a = pane('one');
    final b = pane('one');
    final foreign = pane('two');
    final aState = ValueNotifier(_ready);
    final bState = ValueNotifier(_ready);
    final wa = _worker('/wt/a', aState);
    final wb = _worker('/wt/b', bState);
    final wc = _worker('/wt/foreign', ValueNotifier(_ready));
    attach(a, wa);
    attach(b, wb);
    attach(foreign, wc);
    final group = registry.groupFor('one');
    _Data call(_Data args) =>
        pairingGraphCall(group, registry.chatTranscripts, args);

    final empty = call(const {});
    expect(empty['ok'], isTrue);
    expect(empty['paused'], isTrue);
    expect(empty['concurrency'], 2);
    expect(empty['tasks'], isEmpty);
    expect((empty['workers'] as List).cast<_Data>(), [
      {'id': a.id, 'label': group.paneAttribution(a.id)},
      {'id': b.id, 'label': group.paneAttribution(b.id)},
    ]);

    // Hostile or oversized input never reaches the graph.
    expect(() => call({'op': 'shell'}), throwsFormatException);
    expect(() => call({'op': 7}), throwsFormatException);
    expect(
      () => call({'op': 'add', 'title': '', 'prompt': 'go'}),
      throwsFormatException,
    );
    expect(
      () => call({'op': 'add', 'title': 'x' * 121, 'prompt': 'go'}),
      throwsFormatException,
    );
    expect(
      () => call({'op': 'add', 'title': 't', 'prompt': 'x' * 8001}),
      throwsFormatException,
    );
    expect(
      () =>
          call({'op': 'add', 'title': 't', 'prompt': 'go', 'dependsOn': 't1'}),
      throwsFormatException,
    );
    expect(
      () => call({
        'op': 'add',
        'title': 't',
        'prompt': 'go',
        'dependsOn': [for (var i = 0; i < 33; i++) 't$i'],
      }),
      throwsFormatException,
    );
    expect(
      () => call({
        'op': 'add',
        'title': 't',
        'prompt': 'go',
        'dependsOn': ['t9'],
      }),
      throwsFormatException,
    );
    expect(
      () => call({
        'op': 'add',
        'title': 't',
        'prompt': 'go',
        'workerId': foreign.id,
      }),
      throwsFormatException,
    );
    expect(
      () => call({'op': 'add', 'title': 't', 'prompt': 'go', 'workerId': 'x'}),
      throwsFormatException,
    );
    expect(() => call({'op': 'retry', 'id': 't9'}), throwsFormatException);
    expect(() => call({'op': 'cancel', 'id': 't9'}), throwsFormatException);
    expect(() => call({'op': 'remove', 'id': 't9'}), throwsFormatException);
    expect(
      () => call({'op': 'deps', 'id': 't9', 'dependsOn': []}),
      throwsFormatException,
    );
    expect(
      () => call({'op': 'assign', 'id': 't9', 'workerId': null}),
      throwsFormatException,
    );
    expect(
      () => call({'op': 'concurrency', 'value': 0}),
      throwsFormatException,
    );
    expect(
      () => call({'op': 'concurrency', 'value': 9}),
      throwsFormatException,
    );
    expect(
      () => call({'op': 'concurrency', 'value': '2'}),
      throwsFormatException,
    );
    expect(call(const {}), containsPair('tasks', isEmpty));

    final added = call({
      'op': 'add',
      'title': ' dev ',
      'prompt': ' do it ',
      'workerId': a.id,
      'env': {'PATH': '/usr/bin'},
      'shell': 'sh -c id',
    });
    expect(added['ok'], isTrue);
    final id1 = _tasks(added).single['id'] as String;
    expect(_tasks(added).single['title'], 'dev');
    expect(_tasks(added).single['prompt'], 'do it');
    expect(_tasks(added).single['workerId'], a.id);
    expect(_tasks(added).single['status'], 'ready');

    final second = call({
      'op': 'add',
      'title': 'test',
      'prompt': 'verify',
      'workerId': b.id,
      'dependsOn': [id1],
    });
    final id2 = _tasks(second).last['id'] as String;
    expect(_tasks(second).last['status'], 'blocked');
    expect(_tasks(second).last['dependsOn'], [id1]);

    // A loop would stall both nodes forever.
    final loop = call({
      'op': 'deps',
      'id': id1,
      'dependsOn': [id2],
    });
    expect(loop['ok'], isFalse);
    expect(loop['error'], 'rejected');
    expect(_tasks(loop).first['dependsOn'], isEmpty);

    final cleared = call({'op': 'deps', 'id': id2, 'dependsOn': <String>[]});
    expect(cleared['ok'], isTrue);
    expect(_tasks(cleared).last['status'], 'ready');
    expect(
      () => call({
        'op': 'deps',
        'id': id2,
        'dependsOn': [id2],
      }),
      throwsFormatException,
    );
    expect(
      call({
        'op': 'deps',
        'id': id2,
        'dependsOn': [id1],
      })['ok'],
      isTrue,
    );

    final reassigned = call({'op': 'assign', 'id': id2, 'workerId': a.id});
    expect(_tasks(reassigned).last['workerId'], a.id);
    final unassigned = call({'op': 'assign', 'id': id2, 'workerId': null});
    expect(_tasks(unassigned).last['workerId'], isNull);
    expect(call({'op': 'assign', 'id': id2, 'workerId': b.id})['ok'], isTrue);

    expect(call({'op': 'concurrency', 'value': 1})['concurrency'], 1);
    expect(call({'op': 'start'})['ok'], isTrue);
    await _flush();
    final running = call({'op': 'state'});
    expect(running['paused'], isFalse);
    expect(running['running'], 1);
    expect(_tasks(running).first['status'], 'running');
    expect(_tasks(running).last['status'], 'blocked');
    verify(
      () => wa.dispatchConfirmed(
        'send',
        'do it',
        requestId: any(named: 'requestId'),
      ),
    ).called(1);
    verifyNever(
      () => wb.dispatchConfirmed(
        'send',
        any(),
        requestId: any(named: 'requestId'),
      ),
    );

    _finish(aState, 'completed');
    await _flush();
    final afterFirst = call({'op': 'state'});
    expect(_tasks(afterFirst).first['status'], 'completed');
    expect(_tasks(afterFirst).last['status'], 'running');
    verify(
      () => wb.dispatchConfirmed(
        'send',
        'verify',
        requestId: any(named: 'requestId'),
      ),
    ).called(1);
    final encoded = jsonEncode(afterFirst);
    expect(encoded, isNot(contains(temp.path)));
    expect(encoded, isNot(contains('/wt/a')));
    expect(encoded, isNot(contains('worktree')));

    final cancelled = call({'op': 'cancel', 'id': id2});
    expect(cancelled['ok'], isTrue);
    expect(_tasks(cancelled).last['status'], 'cancelled');
    expect(call({'op': 'cancel', 'id': id2})['ok'], isFalse);

    final paused = call({'op': 'pause'});
    expect(paused['paused'], isTrue);
    expect(paused['running'], 0);

    // Retrying while paused releases the node without dispatching it again.
    final retried = call({'op': 'retry', 'id': id2});
    expect(retried['ok'], isTrue);
    expect(_tasks(retried).last['status'], 'ready');
    expect(call({'op': 'retry', 'id': id2})['ok'], isFalse);

    // A node with dependents cannot be dropped; the leaf can.
    expect(call({'op': 'remove', 'id': id1})['ok'], isFalse);
    final removed = call({'op': 'remove', 'id': id2});
    expect(removed['ok'], isTrue);
    expect(_tasks(removed), hasLength(1));
    expect(call({'op': 'remove', 'id': id1})['ok'], isTrue);
    expect(_tasks(call(const {})), isEmpty);
  });

  test('long text and error details are clamped and scrubbed', () async {
    final a = pane('one');
    final state = ValueNotifier(_ready);
    attach(a, _worker('/wt/secret', state));
    final group = registry.groupFor('one');
    _Data call(_Data args) =>
        pairingGraphCall(group, registry.chatTranscripts, args);

    final long = 'line ' * 400;
    final added = call({
      'op': 'add',
      'title': 'deploy',
      'prompt': long,
      'workerId': a.id,
    });
    final preview = _tasks(added).single['prompt'] as String;
    expect(preview.length, lessThanOrEqualTo(401));
    expect(preview, endsWith('…'));

    expect(call({'op': 'start'})['ok'], isTrue);
    await _flush();
    state.value = const ChatTranscriptSnapshot(
      busy: true,
      controls: ChatControls(ready: true),
    );
    state.value = const ChatTranscriptSnapshot(
      controls: ChatControls(
        ready: true,
        failed: true,
        error: 'cannot open C:\\Users\\phone\\worktrees\\repo\\notes.md',
        turnOutcome: 'failed',
      ),
    );
    await _flush();
    final failed = call({'op': 'state'});
    final task = _tasks(failed).single;
    expect(task['status'], 'failed');
    final attempt = (task['attempts'] as List).cast<_Data>().single;
    expect(attempt['outcome'], 'failed');
    expect(attempt['detail'], isNot(contains('worktrees')));
    expect(attempt['detail'], contains('<path>'));
    expect(jsonEncode(failed), isNot(contains('Users')));
    expect(jsonEncode(failed), isNot(contains('/wt/secret')));
  });

  test('approval gates one node and flags survive the round trip', () async {
    final a = pane('one');
    final state = ValueNotifier(_ready);
    final wa = _worker('/wt/a', state);
    attach(a, wa);
    final group = registry.groupFor('one');
    _Data call(_Data args) =>
        pairingGraphCall(group, registry.chatTranscripts, args);

    final plain = call({
      'op': 'add',
      'title': 'plain',
      'prompt': 'first',
      'workerId': a.id,
    });
    final plainId = _tasks(plain).single['id'] as String;
    expect(_tasks(plain).single['includeSummaries'], isFalse);
    expect(_tasks(plain).single['requireApproval'], isFalse);
    expect(_tasks(plain).single['awaitingApproval'], isFalse);
    expect(
      () => call({
        'op': 'add',
        'title': 't',
        'prompt': 'p',
        'includeSummaries': 'yes',
      }),
      throwsFormatException,
    );
    expect(
      () => call({
        'op': 'add',
        'title': 't',
        'prompt': 'p',
        'requireApproval': 1,
      }),
      throwsFormatException,
    );

    final gated = call({
      'op': 'add',
      'title': 'gated',
      'prompt': 'second',
      'workerId': a.id,
      'includeSummaries': true,
      'requireApproval': true,
    });
    final gatedId = _tasks(gated).last['id'] as String;
    expect(_tasks(gated).last['includeSummaries'], isTrue);
    expect(_tasks(gated).last['requireApproval'], isTrue);
    expect(_tasks(gated).last['awaitingApproval'], isTrue);

    expect(call({'op': 'start'})['ok'], isTrue);
    await _flush();
    verify(
      () => wa.dispatchConfirmed(
        'send',
        'first',
        requestId: any(named: 'requestId'),
      ),
    ).called(1);
    verifyNever(
      () => wa.dispatchConfirmed(
        'send',
        'second',
        requestId: any(named: 'requestId'),
      ),
    );
    final waiting = call({'op': 'state'});
    expect(_tasks(waiting).last['status'], 'ready');
    expect(_tasks(waiting).last['awaitingApproval'], isTrue);

    // Approving names one node of this graph; other nodes stay gated.
    expect(call({'op': 'approve', 'id': plainId})['ok'], isFalse);
    expect(() => call({'op': 'approve', 'id': 't9'}), throwsFormatException);
    expect(() => call(const {'op': 'approve'}), throwsFormatException);

    final ticket = _tasks(waiting).last['ticket'];
    expect(call({'op': 'approve', 'id': gatedId})['ok'], isFalse);
    final approved = call({'op': 'approve', 'id': gatedId, 'ticket': ticket});
    expect(approved['ok'], isTrue);
    expect(_tasks(approved).last['awaitingApproval'], isFalse);

    _finish(state, 'completed');
    await _flush();
    verify(
      () => wa.dispatchConfirmed(
        'send',
        'second',
        requestId: any(named: 'requestId'),
      ),
    ).called(1);
    // Approving again never replays a dispatched node.
    expect(call({'op': 'approve', 'id': gatedId})['ok'], isFalse);
  });

  test('approval never crosses into another workspace graph', () async {
    final a = pane('one');
    final b = pane('two');
    attach(a, _worker('/wt/a', ValueNotifier(_ready)));
    attach(b, _worker('/wt/b', ValueNotifier(_ready)));
    final one = registry.groupFor('one');
    final two = registry.groupFor('two');
    _Data oneCall(_Data args) =>
        pairingGraphCall(one, registry.chatTranscripts, args);
    _Data twoCall(_Data args) =>
        pairingGraphCall(two, registry.chatTranscripts, args);

    final mine = oneCall({
      'op': 'add',
      'title': 'mine',
      'prompt': 'a',
      'workerId': a.id,
      'requireApproval': true,
    });
    final myId = _tasks(mine).single['id'] as String;
    twoCall({
      'op': 'add',
      'title': 'theirs',
      'prompt': 'b',
      'workerId': b.id,
      'requireApproval': true,
    });
    twoCall({'op': 'add', 'title': 'extra', 'prompt': 'x'});
    final theirs = _tasks(twoCall(const {'op': 'state'}));
    final foreignId = theirs.last['id'] as String;
    expect(theirs.first['awaitingApproval'], isTrue);
    expect(
      () => oneCall({'op': 'approve', 'id': foreignId}),
      throwsFormatException,
    );

    expect(
      oneCall({
        'op': 'approve',
        'id': myId,
        'ticket': theirs.first['ticket'],
      })['ok'],
      isFalse,
    );
    expect(
      oneCall({
        'op': 'approve',
        'id': myId,
        'ticket': _tasks(mine).single['ticket'],
      })['ok'],
      isTrue,
    );
    // The other graph's node is still waiting for its own approval.
    final untouched = _tasks(twoCall(const {'op': 'state'}));
    expect(untouched.first['awaitingApproval'], isTrue);
  });

  test('persistence is read-only and summaries stay off the phone', () async {
    final a = pane('one');
    final state = ValueNotifier(_ready);
    attach(a, _worker('/wt/a', state));
    final group = registry.groupFor('one');
    _Data call(_Data args) =>
        pairingGraphCall(group, registry.chatTranscripts, args);

    final empty = call(const {});
    expect(empty['persistent'], isFalse);
    expect(empty['persistenceAvailable'], isA<bool>());
    expect(empty['restored'], isFalse);
    expect(empty['saveFailed'], isFalse);
    expect(
      () => call({'op': 'persistent', 'value': true}),
      throwsFormatException,
    );
    expect(
      () => call({'op': 'setPersistent', 'value': true}),
      throwsFormatException,
    );

    final added = call({
      'op': 'add',
      'title': 'summary source',
      'prompt': 'first',
      'workerId': a.id,
      'includeSummaries': true,
    });
    expect(added['ok'], isTrue);
    expect(call({'op': 'start'})['ok'], isTrue);
    await _flush();
    _finish(state, 'completed');
    await _flush();
    final view = call(const {'op': 'state'});
    expect(_tasks(view).single['status'], 'completed');
    expect(view['persistent'], isFalse);
    final encoded = jsonEncode(view);
    expect(encoded, isNot(contains('"summary"')));
    expect(encoded, isNot(contains('"summaries"')));
  });

  test('tasks without a worktree keep the old task shape', () async {
    final a = pane('one');
    attach(a, _worker('/wt/a', ValueNotifier(_ready)));
    final group = registry.groupFor('one');
    _Data call(_Data args) =>
        pairingGraphCall(group, registry.chatTranscripts, args);
    expect(
      call({
        'op': 'add',
        'title': 'plain',
        'prompt': 'go',
        'workerId': a.id,
      })['ok'],
      isTrue,
    );
    final task = _tasks(call(const {'op': 'state'})).single;
    expect(task.containsKey('workspace'), isFalse);
  });

  group('workspace preview', () {
    const workspace = AgentWorkspace(
      source: 'D:/git/teampilot',
      directory: 'D:/wt/t1',
      branch: 'refs/heads/feature/mobile',
      base: 'base0000',
      targetBranch: 'main',
    );

    test('drops directories, secrets, absolute paths and long lists', () {
      final report = AgentWorkspaceReport(
        sourceHead: 'src1234',
        head: 'head5678',
        committed: [
          for (var i = 1; i <= 8; i++) 'lib/a$i.dart',
          '/etc/passwd',
          'C:/Windows/win.ini',
          r'D:\vault\token.txt',
          '../escape.txt',
          'lib/../../escape2.txt',
          '.env',
          'config/.ssh/id_rsa',
          'keys/server.PEM',
          'lib//double.dart',
          '',
        ],
        pending: const ['lib/b.dart', 'docs/c.md'],
        truncated: true,
        sourceDirty: true,
        merge: AgentMergeState.conflict,
        conflicts: const ['lib/a1.dart', r'lib\\win.dart'],
      );
      final preview = pairingWorkspacePreview(
        workspace,
        report,
        busy: true,
        error: true,
      );
      expect(preview['branch'], 'feature/mobile');
      expect(preview['targetBranch'], 'main');
      expect(preview['merge'], 'conflict');
      expect(preview['busy'], isTrue);
      expect(preview['error'], isTrue);
      expect(preview['truncated'], isTrue);
      expect(preview['sourceDirty'], isTrue);
      expect(preview['committedCount'], report.committed.length);
      expect(preview['pendingCount'], 2);
      expect(preview['conflictsCount'], 2);
      expect(preview['committed'], [
        'lib/a1.dart',
        'lib/a2.dart',
        'lib/a3.dart',
        'lib/a4.dart',
        'lib/a5.dart',
      ]);
      expect(preview['pending'], ['lib/b.dart', 'docs/c.md']);
      expect(preview['conflicts'], ['lib/a1.dart']);
      final encoded = jsonEncode(preview);
      for (final leak in [
        'D:/git/teampilot',
        'D:/wt/t1',
        'base0000',
        'src1234',
        'head5678',
        '/etc/passwd',
        'win.ini',
        'token.txt',
        'escape',
        '.env',
        'id_rsa',
        'server.PEM',
        'lib/a6.dart',
      ]) {
        expect(encoded, isNot(contains(leak)), reason: leak);
      }
    });

    test('a task without a cached report only reports unavailable', () {
      final preview = pairingWorkspacePreview(workspace, null);
      expect(preview['branch'], 'feature/mobile');
      expect(preview['merge'], 'unavailable');
      expect(preview['busy'], isFalse);
      expect(preview['error'], isFalse);
      expect(preview['committed'], isEmpty);
      expect(preview['pending'], isEmpty);
      expect(preview['conflicts'], isEmpty);
      expect(preview['committedCount'], 0);
      expect(preview['pendingCount'], 0);
      expect(preview['sourceDirty'], isFalse);
      expect(preview['truncated'], isFalse);
      expect(jsonEncode(preview), isNot(contains('/wt')));
    });
  });
}
