import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_remote_service.dart';
import 'package:teampilot/services/git/git_service.dart';

const String _oidA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _oidB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const String _oidC = 'cccccccccccccccccccccccccccccccccccccccc';

/// Scripted git runner: answers the read commands from mutable fields, records
/// every invocation and lets tests script or fail mutations.
class _FakeGitRunner implements GitCommandRunner {
  _FakeGitRunner({required this.remotesOut, required this.refsOut, this.head});

  String remotesOut;
  String refsOut;
  String? head;
  String headOid = _oidC;
  bool insideWorkTree = true;

  final List<List<String>> calls = [];
  GitCommandResult Function(List<String> args)? onMutate;

  List<List<String>> get mutations => [
    for (final call in calls)
      if (_mutations.contains(call.first)) call,
  ];

  static const Set<String> _mutations = {'fetch', 'checkout', 'branch', 'push'};

  GitCommandResult _ok(String out) =>
      GitCommandResult(exitCode: 0, stdout: out, stderr: '');

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add(args);
    switch (args.first) {
      case 'rev-parse':
        if (args.contains('--is-inside-work-tree')) {
          return insideWorkTree
              ? _ok('true\n')
              : const GitCommandResult(
                  exitCode: 128,
                  stdout: '',
                  stderr: 'fatal: not a git repository',
                );
        }
        return _ok('$headOid\n');
      case 'remote':
        return _ok(remotesOut);
      case 'for-each-ref':
        return _ok(refsOut);
      case 'symbolic-ref':
        return head == null
            ? const GitCommandResult(exitCode: 1, stdout: '', stderr: '')
            : _ok('$head\n');
      case 'status':
        return _ok(
          '# branch.oid $headOid\n'
          '# branch.head ${head ?? '(detached)'}\n'
          '# branch.upstream origin/main\n'
          '# branch.ab +0 -0\n',
        );
      default:
        final handler = onMutate;
        if (handler != null) return handler(args);
        return _ok('');
    }
  }
}

/// [GitService] that counts write-lock entries, so tests can prove mutations
/// run inside `withWriteLock`.
class _LockCountingGitService extends GitService {
  _LockCountingGitService({required super.runner});

  int lockEntries = 0;
  final List<String> lockedRoots = [];

  @override
  Future<T> withWriteLock<T>(String root, Future<T> Function() action) {
    lockEntries++;
    lockedRoots.add(root);
    return super.withWriteLock(root, action);
  }
}

String _ref({
  required String refName,
  required String oid,
  String upstream = '',
  String upstreamRemote = '',
  String upstreamMerge = '',
  String symref = '',
}) {
  return [
    refName,
    oid,
    upstream,
    upstreamRemote,
    upstreamMerge,
    symref,
  ].join('\x00');
}

String _remoteList(Map<String, String> remotes) {
  final buffer = StringBuffer();
  for (final entry in remotes.entries) {
    buffer.writeln('${entry.key}\t${entry.value} (fetch)');
    buffer.writeln('${entry.key}\t${entry.value} (push)');
  }
  return buffer.toString();
}

/// Repo with `main` (tracks origin/main), `dev` (no upstream), and remote
/// branches origin/main, origin/feature/x, upstream/trunk plus origin/HEAD.
String _refs({String devOid = _oidA}) {
  return [
    _ref(refName: 'refs/heads/dev', oid: devOid),
    _ref(
      refName: 'refs/heads/main',
      oid: _oidA,
      upstream: 'refs/remotes/origin/main',
      upstreamRemote: 'origin',
      upstreamMerge: 'refs/heads/main',
    ),
    _ref(
      refName: 'refs/remotes/origin/HEAD',
      oid: _oidA,
      symref: 'refs/remotes/origin/main',
    ),
    _ref(refName: 'refs/remotes/origin/feature/x', oid: _oidB),
    _ref(refName: 'refs/remotes/origin/main', oid: _oidA),
    _ref(refName: 'refs/remotes/upstream/trunk', oid: _oidA),
    '',
  ].join('\n');
}

_FakeGitRunner _runner({String? head = 'main', String? refs}) => _FakeGitRunner(
  remotesOut: _remoteList({
    'upstream': 'git@example.invalid:up/repo.git',
    'origin': 'git@example.invalid:me/repo.git',
  }),
  refsOut: refs ?? _refs(),
  head: head,
);

/// Loads a snapshot for the scripted runner.
Future<(GitRemoteSnapshot, _FakeGitRunner, _LockCountingGitService)> _load({
  String? head = 'main',
  String? refs,
}) async {
  final runner = _runner(head: head, refs: refs);
  final service = _LockCountingGitService(runner: runner);
  final remote = GitRemoteService(service);
  final snapshot = await remote.load('/repo');
  runner.calls.clear();
  return (snapshot, runner, service);
}

void main() {
  group('load', () {
    test(
      'parses remotes, local branches and remote-tracking branches',
      () async {
        final (snapshot, _, _) = await _load();

        expect(snapshot.root, '/repo');
        expect(snapshot.headBranch, 'main');
        expect(snapshot.headOid, _oidC);
        expect(snapshot.remotes.map((r) => r.name), ['upstream', 'origin']);
        expect(
          snapshot.remoteInfo('origin')!.fetchUrl,
          contains('me/repo.git'),
        );

        // origin/HEAD is a symbolic pointer, never listed as a branch.
        expect(snapshot.remoteBranches.map((b) => b.shortName), [
          'origin/feature/x',
          'origin/main',
          'upstream/trunk',
        ]);
        final main = snapshot.findRemoteBranch('origin', 'main')!;
        expect(main.refName, 'refs/remotes/origin/main');
        expect(main.oid, _oidA);

        final localMain = snapshot.localBranches.firstWhere(
          (b) => b.name == 'main',
        );
        expect(localMain.hasUpstream, isTrue);
        expect(localMain.upstreamShort, 'origin/main');
        expect(localMain.tracks(main), isTrue);
        expect(localMain.upstreamMerge, 'refs/heads/main');

        final localDev = snapshot.localBranches.firstWhere(
          (b) => b.name == 'dev',
        );
        expect(localDev.hasUpstream, isFalse);
        expect(localDev.upstreamShort, isNull);
      },
    );

    test('reports detached HEAD', () async {
      final (snapshot, _, _) = await _load(head: null);
      expect(snapshot.headBranch, isNull);
      expect(snapshot.isDetached, isTrue);
    });

    test('rejects a directory outside a work tree', () async {
      final runner = _runner()..insideWorkTree = false;
      final remote = GitRemoteService(GitService(runner: runner));
      await expectLater(
        remote.load('/nowhere'),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.notRepository,
          ),
        ),
      );
      expect(runner.calls.where((c) => c.first == 'for-each-ref'), isEmpty);
    });

    test('rejects an empty root before spawning git', () async {
      final runner = _runner();
      final remote = GitRemoteService(GitService(runner: runner));
      await expectLater(
        remote.load('   '),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.invalidRoot,
          ),
        ),
      );
      expect(runner.calls, isEmpty);
    });
  });

  group('grouping and search', () {
    test('groups by remote in declaration order', () async {
      final (snapshot, _, _) = await _load();
      final groups = snapshot.groups();
      expect(groups.map((g) => g.remote), ['upstream', 'origin']);
      expect(groups.first.branches.map((b) => b.name), ['trunk']);
      expect(groups.last.branches.map((b) => b.name), ['feature/x', 'main']);
      expect(groups.last.info!.url, contains('me/repo.git'));
    });

    test(
      'search filters branch names and keeps group on remote match',
      () async {
        final (snapshot, _, _) = await _load();

        final byBranch = snapshot.groups(query: 'FEATURE');
        expect(byBranch.map((g) => g.remote), ['origin']);
        expect(byBranch.single.branches.map((b) => b.name), ['feature/x']);

        // A remote-name match keeps every branch of that remote.
        final byRemote = snapshot.groups(query: 'upstr');
        expect(byRemote.map((g) => g.remote), ['upstream']);
        expect(byRemote.single.branches.map((b) => b.name), ['trunk']);

        expect(snapshot.groups(query: 'nothing-here'), isEmpty);
        expect(
          snapshot.remoteBranchesFor(query: 'main').single.shortName,
          'origin/main',
        );
      },
    );

    test('local branch search matches name and upstream', () async {
      final (snapshot, _, _) = await _load();
      expect(snapshot.localBranchesFor(query: 'origin/').map((b) => b.name), [
        'main',
      ]);
      expect(snapshot.localBranchesFor().map((b) => b.name), ['dev', 'main']);
      expect(
        filterLocalBranches(snapshot.localBranches, query: 'zzz'),
        isEmpty,
      );
    });

    test('remote-branch groups keep remotes that have no fetched branches', () {
      final groups = groupGitRemoteBranches(
        remotes: const [
          GitRemoteInfo(name: 'origin'),
          GitRemoteInfo(name: 'empty'),
        ],
        remoteBranches: const [],
      );
      expect(groups.map((g) => g.remote), ['origin', 'empty']);
      expect(groups.every((g) => g.branches.isEmpty), isTrue);
    });
  });

  group('name validation', () {
    test('accepts ordinary branch names', () {
      for (final name in ['main', 'feature/x', 'release-1.0', 'fix_1', 'v2']) {
        expect(isValidGitBranchName(name), isTrue, reason: name);
      }
    });

    test('rejects option lookalikes and refspec metacharacters', () {
      for (final name in [
        '',
        '-D',
        '--force',
        '.hidden',
        'a..b',
        'a b',
        'a:b',
        'a?b',
        'a*b',
        'a[0]',
        'a\\b',
        'a~1',
        'a^2',
        'a@{0}',
        '@',
        'a/',
        '/a',
        'a//b',
        'a.lock',
        'a.lock/b',
        'a.', // trailing dot
        'a\nb',
      ]) {
        expect(isValidGitBranchName(name), isFalse, reason: name);
      }
    });

    test('remote names must be plain identifiers', () {
      expect(isValidGitRemoteName('origin'), isTrue);
      expect(isValidGitRemoteName('up-stream.1'), isTrue);
      expect(isValidGitRemoteName('-o'), isFalse);
      expect(isValidGitRemoteName('origin --upload-pack=evil'), isFalse);
      expect(isValidGitRemoteName('a;rm'), isFalse);
      expect(isValidGitRemoteName('a/b'), isFalse);
      expect(isValidGitRemoteName(''), isFalse);
    });
  });

  group('fetchRemote', () {
    test('fetches only the requested remote inside the write lock', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);

      final next = await remote.fetchRemote(
        '/repo',
        snapshot,
        remote: 'origin',
        active: () => true,
      );

      expect(runner.mutations, [
        ['fetch', '--no-tags', '--recurse-submodules=no', '--', 'origin'],
      ]);
      expect(service.lockEntries, 1);
      expect(service.lockedRoots, ['/repo']);
      expect(next.root, '/repo');
      // Reloaded after the fetch: one snapshot read before, one after.
      expect(runner.calls.where((c) => c.first == 'for-each-ref').length, 2);
    });

    test('refuses an unknown remote without touching git', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await expectLater(
        remote.fetchRemote(
          '/repo',
          snapshot,
          remote: 'nope',
          active: () => true,
        ),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.noSuchRemote,
          ),
        ),
      );
      expect(runner.mutations, isEmpty);
    });

    test('refuses injected remote names before any command runs', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      for (final bad in [
        'origin; rm -rf /',
        '--upload-pack=evil',
        'origin --force',
      ]) {
        await expectLater(
          remote.fetchRemote(
            '/repo',
            snapshot,
            remote: bad,
            active: () => true,
          ),
          throwsA(
            isA<GitRemoteValidationException>().having(
              (e) => e.error,
              'error',
              GitRemoteError.invalidName,
            ),
          ),
        );
      }
      expect(runner.mutations, isEmpty);
    });

    test('props up a failed fetch as GitException', () async {
      final (snapshot, runner, service) = await _load();
      runner.onMutate = (_) => const GitCommandResult(
        exitCode: 128,
        stdout: '',
        stderr: 'fatal: repository does not exist',
      );
      final remote = GitRemoteService(service);
      await expectLater(
        remote.fetchRemote(
          '/repo',
          snapshot,
          remote: 'origin',
          active: () => true,
        ),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('does not exist'),
          ),
        ),
      );
    });
  });

  group('staleness, activity and root fencing', () {
    test('a changed repository rejects the confirmed snapshot', () async {
      final (snapshot, runner, service) = await _load();
      // Another window moved a branch after the dialog was populated.
      runner.refsOut = _refs(devOid: _oidB);
      final remote = GitRemoteService(service);

      await expectLater(
        remote.fetchRemote(
          '/repo',
          snapshot,
          remote: 'origin',
          active: () => true,
        ),
        throwsA(isA<GitRemoteStaleException>()),
      );
      expect(runner.mutations, isEmpty);
    });

    test('changing a remote URL invalidates a confirmed publish', () async {
      final (snapshot, runner, service) = await _load();
      runner.remotesOut = _remoteList({
        'origin': 'https://new.example.invalid/project.git',
        'upstream': 'https://upstream.example.invalid/project.git',
      });
      await expectLater(
        GitRemoteService(service).publishCurrentBranch(
          '/repo',
          snapshot,
          remote: 'origin',
          active: () => true,
        ),
        throwsA(isA<GitRemoteStaleException>()),
      );
      expect(runner.mutations, isEmpty);
    });

    test('a changed HEAD rejects a publish', () async {
      final (snapshot, runner, service) = await _load();
      runner.head = 'dev';
      final remote = GitRemoteService(service);

      await expectLater(
        remote.publishCurrentBranch(
          '/repo',
          snapshot,
          remote: 'origin',
          active: () => true,
        ),
        throwsA(isA<GitRemoteStaleException>()),
      );
      expect(runner.mutations, isEmpty);
    });

    test('an inactive caller aborts before the write', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await expectLater(
        remote.fetchRemote(
          '/repo',
          snapshot,
          remote: 'origin',
          active: () => false,
        ),
        throwsA(isA<GitRemoteAbortedException>()),
      );
      expect(runner.mutations, isEmpty);
    });

    test('a snapshot from another root is rejected', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await expectLater(
        remote.fetchRemote(
          '/other-repo',
          snapshot,
          remote: 'origin',
          active: () => true,
        ),
        throwsA(isA<GitRemoteStaleException>()),
      );
      expect(runner.mutations, isEmpty);
      expect(service.lockEntries, 0);
    });
  });

  group('checkoutTracking', () {
    test('creates a local branch tracking the remote branch', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);

      await remote.checkoutTracking(
        '/repo',
        snapshot,
        remote: 'origin',
        remoteBranch: 'feature/x',
        active: () => true,
      );

      expect(runner.mutations, [
        [
          'checkout',
          '--track',
          '-b',
          'feature/x',
          'refs/remotes/origin/feature/x',
        ],
      ]);
    });

    test('honours an explicit local name', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await remote.checkoutTracking(
        '/repo',
        snapshot,
        remote: 'origin',
        remoteBranch: 'feature/x',
        localBranch: ' local-x ',
        active: () => true,
      );
      expect(runner.mutations.single, [
        'checkout',
        '--track',
        '-b',
        'local-x',
        'refs/remotes/origin/feature/x',
      ]);
    });

    test('never overwrites an existing local branch', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await expectLater(
        remote.checkoutTracking(
          '/repo',
          snapshot,
          remote: 'origin',
          remoteBranch: 'main',
          active: () => true,
        ),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.localBranchExists,
          ),
        ),
      );
      expect(runner.mutations, isEmpty);
    });

    test('refuses a missing remote branch and invalid names', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);

      await expectLater(
        remote.checkoutTracking(
          '/repo',
          snapshot,
          remote: 'origin',
          remoteBranch: 'ghost',
          active: () => true,
        ),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.noSuchRemoteBranch,
          ),
        ),
      );
      await expectLater(
        remote.checkoutTracking(
          '/repo',
          snapshot,
          remote: 'origin',
          remoteBranch: 'feature/x',
          localBranch: '-b',
          active: () => true,
        ),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.invalidName,
          ),
        ),
      );
      expect(runner.mutations, isEmpty);
    });
  });

  group('upstream management', () {
    test('sets an upstream on an existing local branch', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await remote.setUpstream(
        '/repo',
        snapshot,
        localBranch: 'dev',
        remote: 'upstream',
        remoteBranch: 'trunk',
        active: () => true,
      );
      expect(runner.mutations, [
        ['branch', '--set-upstream-to=upstream/trunk', '--', 'dev'],
      ]);
    });

    test('unset requires an existing upstream', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await expectLater(
        remote.unsetUpstream(
          '/repo',
          snapshot,
          localBranch: 'dev',
          active: () => true,
        ),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.noUpstream,
          ),
        ),
      );
      await remote.unsetUpstream(
        '/repo',
        snapshot,
        localBranch: 'main',
        active: () => true,
      );
      expect(runner.mutations, [
        ['branch', '--unset-upstream', '--', 'main'],
      ]);
    });

    test('rejects unknown local branch or remote branch', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await expectLater(
        remote.setUpstream(
          '/repo',
          snapshot,
          localBranch: 'ghost',
          remote: 'origin',
          remoteBranch: 'main',
          active: () => true,
        ),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.noSuchLocalBranch,
          ),
        ),
      );
      await expectLater(
        remote.setUpstream(
          '/repo',
          snapshot,
          localBranch: 'dev',
          remote: 'origin',
          remoteBranch: 'ghost',
          active: () => true,
        ),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.noSuchRemoteBranch,
          ),
        ),
      );
      expect(runner.mutations, isEmpty);
    });
  });

  group('publishCurrentBranch', () {
    test('pushes with --set-upstream and never forces', () async {
      final (snapshot, runner, service) = await _load();
      final remote = GitRemoteService(service);
      await remote.publishCurrentBranch(
        '/repo',
        snapshot,
        remote: 'upstream',
        active: () => true,
      );
      final push = runner.mutations.single;
      expect(push, [
        'push',
        '--set-upstream',
        '--no-follow-tags',
        '--recurse-submodules=no',
        '--',
        'upstream',
        'refs/heads/main:refs/heads/main',
      ]);
      expect(push.any((a) => a.contains('--force')), isFalse);
      expect(push.any((a) => a.contains('--delete')), isFalse);
      expect(push.any((a) => a.startsWith('+')), isFalse);
    });

    test('refuses to publish a detached HEAD', () async {
      final (snapshot, runner, service) = await _load(head: null);
      final remote = GitRemoteService(service);
      await expectLater(
        remote.publishCurrentBranch(
          '/repo',
          snapshot,
          remote: 'origin',
          active: () => true,
        ),
        throwsA(
          isA<GitRemoteValidationException>().having(
            (e) => e.error,
            'error',
            GitRemoteError.detachedHead,
          ),
        ),
      );
      expect(runner.mutations, isEmpty);
    });

    test('refuses a rejected push and leaves the snapshot untouched', () async {
      final (snapshot, runner, service) = await _load();
      runner.onMutate = (_) => const GitCommandResult(
        exitCode: 1,
        stdout: '',
        stderr: '! [rejected] main -> main (non-fast-forward)',
      );
      final remote = GitRemoteService(service);
      await expectLater(
        remote.publishCurrentBranch(
          '/repo',
          snapshot,
          remote: 'origin',
          active: () => true,
        ),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('non-fast-forward'),
          ),
        ),
      );
      expect(runner.mutations, hasLength(1));
    });
  });
}
