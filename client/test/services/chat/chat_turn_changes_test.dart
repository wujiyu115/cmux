import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/chat/chat_turn_changes.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_service.dart';

/// Scripted loader: no git process, controllable delays and failures.
class _FakeLoader implements GitTurnChangesLoader {
  _FakeLoader({this.root = '/repo', this.status = ''});

  String? root;
  String status;
  Object? failure;

  /// Blocks `repoRoot` while non-null (slow/unreachable host).
  Completer<void>? rootGate;
  final List<Completer<void>> _gates = [];
  int rootCalls = 0;
  int statusCalls = 0;

  /// Makes the next `status` call wait until the returned completer fires.
  Completer<void> gate() {
    final completer = Completer<void>();
    _gates.add(completer);
    return completer;
  }

  @override
  Future<String?> repoRoot(String directory) async {
    rootCalls++;
    final gate = rootGate;
    if (gate != null) await gate.future;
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

/// Every directory is its own work tree; used to exercise the LRU bounds.
class _TreeLoader implements GitTurnChangesLoader {
  final List<String> rootCalls = [];
  final List<String> statusCalls = [];

  @override
  Future<String?> repoRoot(String directory) async {
    rootCalls.add(directory);
    return directory;
  }

  @override
  Future<String> statusPorcelain(String root) async {
    statusCalls.add(root);
    return '# branch.head main\n? file.dart';
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 32; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const _tracked = '1 .M N... 100644 100644 100644 0 0 ';

String _status(String body) => '# branch.head main\n$body';

void main() {
  group('parseGitPorcelainV2', () {
    test('merges staged, unstaged, untracked and submodule entries', () {
      final snapshot = parseGitPorcelainV2(
        'local',
        '/repo',
        _status(
          [
            '? lib/new.dart',
            '${_tracked}lib/a.dart',
            '1 M. N... 100644 100644 100644 0 0 lib/staged.dart',
            '1 MM N... 100644 100644 100644 0 0 lib/partial.dart',
            '1 .M SC.. 160000 160000 160000 0 0 vendor/sub',
            'u UU N... 100644 100644 100644 100644 0 0 0 conflict.dart',
          ].join('\n'),
        ),
      );

      expect(snapshot.targetId, 'local');
      expect(snapshot.root, '/repo');
      expect(snapshot.branch, 'main');
      expect(snapshot.entries.map((e) => e.path).toList(), [
        'conflict.dart',
        'lib/a.dart',
        'lib/new.dart',
        'lib/partial.dart',
        'lib/staged.dart',
        'vendor/sub',
      ]);
      final byPath = {for (final e in snapshot.entries) e.path: e};
      expect(byPath['lib/new.dart']!.kind, GitChangeKind.untracked);
      expect(byPath['lib/new.dart']!.badge, '?');
      expect(byPath['lib/a.dart']!.staged, isFalse);
      expect(byPath['lib/a.dart']!.unstaged, isTrue);
      expect(byPath['lib/staged.dart']!.staged, isTrue);
      expect(byPath['lib/staged.dart']!.unstaged, isFalse);
      // Partially staged: one row that carries both areas.
      expect(byPath['lib/partial.dart']!.staged, isTrue);
      expect(byPath['lib/partial.dart']!.unstaged, isTrue);
      // A gitlink is reported once, never expanded.
      expect(byPath['vendor/sub']!.submodule, isTrue);
      expect(byPath['vendor/sub']!.path, 'vendor/sub');
      expect(byPath['conflict.dart']!.kind, GitChangeKind.conflicted);
      expect(snapshot.stagedCount, 2);
      expect(snapshot.unstagedCount, 5);
      expect(snapshot.untrackedCount, 1);
      expect(snapshot.submoduleCount, 1);
    });

    test('reads renames in both -z and newline output', () {
      final nul = parseGitPorcelainV2(
        'local',
        '/repo',
        '# branch.head main\u0000'
            '2 R. N... 100644 100644 100644 0 0 R100 lib/new.dart\u0000'
            'lib/old.dart\u0000',
      );
      final lines = parseGitPorcelainV2(
        'local',
        '/repo',
        _status(
          '2 R. N... 100644 100644 100644 0 0 R100 lib/new.dart\tlib/old.dart',
        ),
      );
      for (final snapshot in [nul, lines]) {
        expect(snapshot.entries, hasLength(1));
        final entry = snapshot.entries.single;
        expect(entry.path, 'lib/new.dart');
        expect(entry.originalPath, 'lib/old.dart');
        expect(entry.kind, GitChangeKind.renamed);
        expect(entry.staged, isTrue);
      }
    });

    test('a newline rename without a tab never eats the next record', () {
      final snapshot = parseGitPorcelainV2(
        'local',
        '/repo',
        _status(
          [
            '2 R. N... 100644 100644 100644 0 0 R100 lib/new.dart',
            '${_tracked}lib/other.dart',
          ].join('\n'),
        ),
      );
      expect(snapshot.entries.map((e) => e.path).toList(), [
        'lib/new.dart',
        'lib/other.dart',
      ]);
      expect(snapshot.entries.first.originalPath, isNull);
      expect(snapshot.entries.last.kind, GitChangeKind.modified);
    });

    test('a -z rename keeps a tab inside a path intact', () {
      final snapshot = parseGitPorcelainV2(
        'local',
        '/repo',
        '# branch.head main\u0000'
            '2 R. N... 100644 100644 100644 0 0 R100 lib/a\tb.dart\u0000'
            'lib/old.dart\u0000',
      );
      final entry = snapshot.entries.single;
      expect(entry.path, 'lib/a\tb.dart');
      expect(entry.originalPath, 'lib/old.dart');
    });

    test('a partially staged rename carries both areas', () {
      final snapshot = parseGitPorcelainV2(
        'local',
        '/repo',
        _status(
          '2 RM N... 100644 100644 100644 0 0 R100 lib/new.dart\tlib/old',
        ),
      );
      final entry = snapshot.entries.single;
      expect(entry.path, 'lib/new.dart');
      expect(entry.originalPath, 'lib/old');
      expect(entry.staged, isTrue);
      expect(entry.unstaged, isTrue);
      expect(entry.kind, GitChangeKind.modified);
    });

    test('reads a conflicted submodule and a detached head', () {
      final snapshot = parseGitPorcelainV2(
        'local',
        '/repo',
        [
          '# branch.head (detached)',
          'u UU SC.. 160000 160000 160000 160000 0 0 0 vendor/conflict',
          '? "dir/odd\\tname.txt"',
        ].join('\n'),
      );
      expect(snapshot.branch, isNull);
      final conflicted = snapshot.entries.firstWhere(
        (e) => e.path == 'vendor/conflict',
      );
      expect(conflicted.kind, GitChangeKind.conflicted);
      expect(conflicted.submodule, isTrue);
      // git C-quotes odd paths in the newline format only.
      expect(
        snapshot.entries.map((e) => e.path),
        contains('dir/odd\tname.txt'),
      );
    });

    test('keeps untracked nested repositories as a directory entry', () {
      final snapshot = parseGitPorcelainV2(
        'local',
        '/repo',
        _status('? tools/nested/'),
      );
      final entry = snapshot.entries.single;
      expect(entry.path, 'tools/nested');
      expect(entry.directory, isTrue);
      expect(entry.kind, GitChangeKind.untracked);
    });

    test('truncates long lists but keeps the real total', () {
      final body = [
        for (var i = 0; i < 5; i++) '${_tracked}lib/f$i.dart',
      ].join('\n');
      final snapshot = parseGitPorcelainV2(
        'local',
        '/repo',
        _status(body),
        maxEntries: 2,
      );
      expect(snapshot.entries, hasLength(2));
      expect(snapshot.total, 5);
      expect(snapshot.truncated, isTrue);
    });
  });

  group('CommandGitTurnChangesLoader', () {
    test(
      'uses one status call with porcelain=v2, -z and no submodule walk',
      () async {
        final runner = _FakeRunner({
          'rev-parse --show-toplevel': const GitCommandResult(
            exitCode: 0,
            stdout: '/repo\n',
            stderr: '',
          ),
          'status --porcelain=v2': const GitCommandResult(
            exitCode: 0,
            stdout: '# branch.head main\n? a.dart\n',
            stderr: '',
          ),
        });
        final loader = CommandGitTurnChangesLoader(runner);

        expect(await loader.repoRoot('/repo/sub'), '/repo');
        final out = await loader.statusPorcelain('/repo');

        expect(out, contains('? a.dart'));
        expect(runner.calls.last, [
          'status',
          '--porcelain=v2',
          '--branch',
          '--untracked-files=all',
          '--ignore-submodules=dirty',
          '-z',
        ]);
      },
    );

    test('throws GitException when git exits non-zero', () async {
      final runner = _FakeRunner({
        'status': const GitCommandResult(
          exitCode: 128,
          stdout: '',
          stderr: 'fatal: not a git repository',
        ),
      });
      final loader = CommandGitTurnChangesLoader(runner);
      await expectLater(
        loader.statusPorcelain('/repo'),
        throwsA(isA<GitException>()),
      );
    });
  });

  group('ChatTurnChangesHub', () {
    test(
      'large status is parsed off the UI isolate and capped at the display limit',
      () async {
        final raw = [
          for (var i = 0; i < 10000; i++) '? file $i.txt',
        ].join('\x00');
        final loader = _FakeLoader(status: raw);
        final snapshot = (await ChatTurnChangesHub().load(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
        ))!;
        expect(snapshot.total, 10000);
        expect(snapshot.entries, hasLength(200));
        expect(snapshot.entries.first.path, 'file 0.txt');
        expect(loader.statusCalls, 1);
      },
    );
    test('coalesces duplicate refreshes into one git status', () async {
      final hub = ChatTurnChangesHub();
      final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
      final gate = loader.gate();

      final first = hub.load(
        targetId: 'local',
        directory: '/repo/sub',
        loader: loader,
      );
      final second = hub.load(
        targetId: 'local',
        directory: '/repo/sub',
        loader: loader,
      );
      await _settle();
      expect(loader.rootCalls, 1);
      expect(loader.statusCalls, 1);

      gate.complete();
      final results = await Future.wait([first, second]);
      expect(results[0], results[1]);
      expect(results[0]!.entries.single.path, 'lib/a.dart');
      expect(loader.statusCalls, 1);
    });

    test(
      'a fresh refresh while one is running queues one trailing run',
      () async {
        final hub = ChatTurnChangesHub();
        final loader = _FakeLoader(status: _status('${_tracked}lib/a.dart'));
        final firstGate = loader.gate();
        final secondGate = loader.gate();

        final first = hub.load(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
        );
        await _settle();
        final second = hub.load(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          fresh: true,
        );
        final third = hub.load(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          fresh: true,
        );
        await _settle();
        expect(loader.statusCalls, 1, reason: 'no second git process');

        loader.status = _status('${_tracked}lib/b.dart');
        firstGate.complete();
        expect((await first)!.entries.single.path, 'lib/a.dart');
        await _settle();
        expect(loader.statusCalls, 2);

        secondGate.complete();
        final results = await Future.wait([second, third]);
        expect(results[0]!.entries.single.path, 'lib/b.dart');
        expect(results[1], results[0]);
        expect(loader.statusCalls, 2);
      },
    );

    test('isolates runtime targets and work trees', () async {
      final hub = ChatTurnChangesHub(clock: () => DateTime(2024));
      final local = _FakeLoader(root: '/repo', status: _status('? a.dart'));
      final ssh = _FakeLoader(root: '/repo', status: _status('? b.dart'));
      final worktree = _FakeLoader(
        root: '/wt/feature',
        status: _status('? c.dart'),
      );

      final a = await hub.load(
        targetId: 'local',
        directory: '/repo',
        loader: local,
      );
      final b = await hub.load(
        targetId: 'ssh',
        directory: '/repo',
        loader: ssh,
      );
      final c = await hub.load(
        targetId: 'local',
        directory: '/wt/feature',
        loader: worktree,
      );
      // Same work tree, different launch directory: root is cached and the
      // snapshot is still fresh, so no second `git status` is spawned.
      await hub.load(targetId: 'local', directory: '/repo/sub', loader: local);

      expect(a!.entries.single.path, 'a.dart');
      expect(b!.entries.single.path, 'b.dart');
      expect(c!.entries.single.path, 'c.dart');
      expect(local.rootCalls, 2);
      expect(
        local.statusCalls,
        1,
        reason: 'two directories share one work tree',
      );
      expect(ssh.statusCalls, 1);
      expect(worktree.statusCalls, 1);

      final again = await hub.load(
        targetId: 'local',
        directory: '/repo/sub',
        loader: local,
      );
      expect(again!.entries.single.path, 'a.dart');
      expect(local.rootCalls, 2);
      expect(local.statusCalls, 1, reason: 'still inside the cache window');

      // A forced read always asks git again, for the same work tree.
      await hub.load(
        targetId: 'local',
        directory: '/repo/sub',
        loader: local,
        fresh: true,
      );
      expect(local.rootCalls, 2);
      expect(local.statusCalls, 2);
    });

    test(
      'reuses a snapshot inside the cache window, expires past it',
      () async {
        var now = DateTime(2024);
        final hub = ChatTurnChangesHub(
          cacheTtl: const Duration(seconds: 5),
          clock: () => now,
        );
        final loader = _FakeLoader(status: _status('? a.dart'));

        await hub.load(targetId: 'local', directory: '/repo', loader: loader);
        await _settle();
        await hub.load(targetId: 'local', directory: '/repo', loader: loader);
        expect(loader.statusCalls, 1, reason: 'served from the cache');
        await _settle();

        await hub.load(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          fresh: true,
        );
        expect(loader.statusCalls, 2, reason: 'fresh never uses the cache');
        await _settle();

        now = now.add(const Duration(seconds: 6));
        await hub.load(targetId: 'local', directory: '/repo', loader: loader);
        expect(loader.statusCalls, 3, reason: 'expired cache re-runs git');
      },
    );

    test('bounds its caches and re-probes an evicted root', () async {
      final hub = ChatTurnChangesHub(
        maxCachedRoots: 2,
        maxCachedSnapshots: 2,
        maxSlots: 2,
        cacheTtl: Duration.zero,
      );
      final loader = _TreeLoader();

      for (final directory in ['/a', '/b', '/c']) {
        final snapshot = await hub.load(
          targetId: 'local',
          directory: directory,
          loader: loader,
        );
        expect(snapshot!.root, directory);
        // Let the slot release its in-flight pointer before the next work
        // tree arrives, so LRU eviction only sees idle slots.
        await _settle();
      }
      expect(loader.rootCalls, ['/a', '/b', '/c']);
      expect(hub.debugCachedRootCount, 2);
      expect(hub.debugCachedSnapshotCount, 2);
      expect(hub.debugSlotCount, 2);

      // `/a` fell out of the root cache: the next read probes again (retry)
      // and still answers.
      final again = await hub.load(
        targetId: 'local',
        directory: '/a',
        loader: loader,
      );
      expect(again!.entries.single.path, 'file.dart');
      expect(again.root, '/a');
      expect(loader.rootCalls, ['/a', '/b', '/c', '/a']);
      expect(hub.debugCachedRootCount, 2);
    });

    test(
      'returns null outside a repository and retries the root probe',
      () async {
        final hub = ChatTurnChangesHub();
        final loader = _FakeLoader(root: null);

        expect(
          await hub.load(targetId: 'local', directory: '/tmp', loader: loader),
          isNull,
        );
        expect(loader.statusCalls, 0);
        expect(hub.debugCachedRootCount, 0);
        await hub.load(targetId: 'local', directory: '/tmp', loader: loader);
        expect(loader.rootCalls, 2);
      },
    );

    test('propagates a git failure without caching it', () async {
      final hub = ChatTurnChangesHub();
      final loader = _FakeLoader(status: _status('? a.dart'));
      loader.failure = GitException('Connection closed');
      await expectLater(
        hub.load(targetId: 'ssh', directory: '/repo', loader: loader),
        throwsA(isA<GitException>()),
      );
      loader.failure = null;
      final ok = await hub.load(
        targetId: 'ssh',
        directory: '/repo',
        loader: loader,
      );
      expect(ok!.entries.single.path, 'a.dart');
      expect(loader.statusCalls, 2);
      expect(hub.debugCachedSnapshotCount, 1);
    });

    test(
      'a root probe past the deadline fails, is dropped and retried',
      () async {
        final hub = ChatTurnChangesHub(
          rootTimeout: const Duration(milliseconds: 30),
        );
        final loader = _FakeLoader()..rootGate = Completer<void>();

        await expectLater(
          hub.load(targetId: 'local', directory: '/repo', loader: loader),
          throwsA(isA<TimeoutException>()),
        );
        expect(hub.debugCachedRootCount, 0, reason: 'a timeout is not cached');

        loader.rootGate = null;
        final snapshot = await hub.load(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
        );
        expect(snapshot!.root, '/repo');
        expect(loader.rootCalls, 2);
      },
    );

    test('a hung status stops blocking new reads; late results lose', () async {
      final hub = ChatTurnChangesHub(
        statusTimeout: const Duration(milliseconds: 30),
      );
      final loader = _FakeLoader(status: _status('? lib/old.dart'));
      final staleGate = loader.gate();

      final stale = hub.load(
        targetId: 'local',
        directory: '/repo',
        loader: loader,
      );
      await _settle();
      expect(loader.statusCalls, 1);

      await Future<void>.delayed(const Duration(milliseconds: 60));
      loader.status = _status('? lib/new.dart');
      final fresh = await hub.load(
        targetId: 'local',
        directory: '/repo',
        loader: loader,
      );
      expect(loader.statusCalls, 2, reason: 'the slot was released');
      expect(fresh!.entries.single.path, 'lib/new.dart');

      staleGate.complete();
      expect((await stale)!.entries.single.path, 'lib/old.dart');
      final lastGood = await hub.lastGood(
        targetId: 'local',
        directory: '/repo',
        loader: loader,
      );
      expect(lastGood!.entries.single.path, 'lib/new.dart');
    });

    test('a turn that overlaps another can not claim exclusivity', () async {
      final hub = ChatTurnChangesHub();
      final loader = _FakeLoader();

      hub.enterTurn(
        targetId: 'local',
        directory: '/repo',
        loader: loader,
        turnId: 'a',
      );
      hub.enterTurn(
        targetId: 'local',
        directory: '/repo',
        loader: loader,
        turnId: 'b',
      );
      await _settle();

      expect(
        await hub.leaveTurn(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          turnId: 'b',
        ),
        isTrue,
        reason: 'b shared its window with a',
      );
      expect(
        await hub.leaveTurn(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          turnId: 'a',
        ),
        isTrue,
        reason: 'a shared its window with b, even though b left first',
      );
      expect(hub.debugTurnCount, 0, reason: 'no turn mark left behind');

      // A turn that runs alone afterwards is exclusive again.
      hub.enterTurn(
        targetId: 'local',
        directory: '/repo',
        loader: loader,
        turnId: 'c',
      );
      await _settle();
      expect(
        await hub.leaveTurn(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          turnId: 'c',
        ),
        isFalse,
      );
    });

    test('forgetTurn releases a pane that died mid-turn', () async {
      final hub = ChatTurnChangesHub();
      final loader = _FakeLoader();

      hub.enterTurn(
        targetId: 'local',
        directory: '/repo',
        loader: loader,
        turnId: 'dead',
      );
      await _settle();
      hub.forgetTurn('dead');
      expect(hub.debugTurnCount, 0);

      hub.enterTurn(
        targetId: 'local',
        directory: '/repo',
        loader: loader,
        turnId: 'alive',
      );
      await _settle();
      expect(
        await hub.leaveTurn(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          turnId: 'alive',
        ),
        isFalse,
        reason: 'the disposed pane no longer blocks the work tree',
      );
    });

    test(
      'leaveTurn waits for a registration that is still resolving',
      () async {
        final hub = ChatTurnChangesHub();
        final loader = _FakeLoader()..rootGate = Completer<void>();

        hub.enterTurn(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          turnId: 'a',
        );
        hub.enterTurn(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          turnId: 'b',
        );
        final leaving = hub.leaveTurn(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          turnId: 'a',
        );
        loader.rootGate!.complete();

        expect(await leaving, isTrue);
        expect(
          await hub.leaveTurn(
            targetId: 'local',
            directory: '/repo',
            loader: loader,
            turnId: 'b',
          ),
          isTrue,
        );
        expect(loader.rootCalls, 1, reason: 'one shared root probe');
      },
    );

    test('an untracked turn can not claim exclusivity', () async {
      final hub = ChatTurnChangesHub();
      final loader = _FakeLoader();

      expect(
        await hub.leaveTurn(
          targetId: 'local',
          directory: '/repo',
          loader: loader,
          turnId: 'ghost',
        ),
        isTrue,
      );
      // Outside a repository there is nothing to be exclusive about.
      expect(
        await hub.leaveTurn(
          targetId: 'local',
          directory: '/tmp',
          loader: _FakeLoader(root: null),
          turnId: 'ghost',
        ),
        isFalse,
      );
    });
  });
}

class _FakeRunner implements GitCommandRunner {
  _FakeRunner(this.responses);

  final Map<String, GitCommandResult> responses;
  final List<List<String>> calls = [];

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    final cmd = args.join(' ');
    calls.add(args);
    for (final entry in responses.entries) {
      if (cmd.startsWith(entry.key)) return entry.value;
    }
    return const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
  }
}
