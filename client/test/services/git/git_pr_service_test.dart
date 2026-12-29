import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_pr_service.dart';
import 'package:teampilot/services/git/git_service.dart';

const String _oidA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _oidB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const String _oidC = 'cccccccccccccccccccccccccccccccccccccccc';

/// Scripted `git` runner: repository state comes from mutable fields.
class _FakeGitRunner implements GitCommandRunner {
  bool insideWorkTree = true;
  String? head = 'feature/x';
  String headOid = _oidC;
  String? pushedOid = _oidB;
  final List<List<String>> calls = [];

  List<List<String>> get mutations => [
    for (final call in calls)
      if (const {
        'push',
        'commit',
        'checkout',
        'fetch',
        'reset',
      }.contains(call.first))
        call,
  ];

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
      case 'symbolic-ref':
        return head == null
            ? const GitCommandResult(exitCode: 1, stdout: '', stderr: '')
            : _ok('$head\n');
      case 'for-each-ref':
        final refs = [
          if (pushedOid != null)
            [
              'refs/heads/feature/x',
              pushedOid!,
              'refs/remotes/origin/feature/x',
            ].join('\x00'),
          ['refs/heads/main', _oidA, 'refs/remotes/origin/main'].join('\x00'),
          // No upstream configured: not pushed, must be excluded.
          ['refs/heads/local-only', _oidC, ''].join('\x00'),
          '',
        ].join('\n');
        return _ok(refs);
      case 'status':
        return _ok(
          '# branch.oid $headOid\n'
          '# branch.head ${head ?? '(detached)'}\n'
          '# branch.ab +0 -0\n',
        );
      default:
        return _ok('');
    }
  }
}

/// Scripted `gh` runner: records every argv and answers read commands.
class _FakeGhRunner implements GhCommandRunner {
  _FakeGhRunner();

  bool available = true;
  String? slug = 'me/repo';
  String prHeadOid = _oidB;
  String prState = 'OPEN';
  int failCode = 0;
  final List<List<String>> calls = [];

  List<List<String>> get writes => [
    for (final call in calls)
      if (call.length >= 2 &&
          const {'create', 'review', 'merge'}.contains(call[1]))
        call,
  ];

  List<String>? lastWrite() => writes.isEmpty ? null : writes.last;

  GhCommandResult _ok(String out) =>
      GhCommandResult(exitCode: 0, stdout: out, stderr: '');

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<GhCommandResult> run(String dir, List<String> args) async {
    calls.add(args);
    final joined = args.join(' ');
    if (args.first == 'api')
      return _ok(
        jsonEncode({
          'object': {'sha': prHeadOid},
        }),
      );
    if (joined.startsWith('repo view')) {
      if (slug == null) {
        return const GhCommandResult(
          exitCode: 1,
          stdout: '',
          stderr: 'not a git repository',
        );
      }
      return _ok(jsonEncode({'nameWithOwner': slug}));
    }
    if (joined.startsWith('pr list')) {
      return _ok(
        jsonEncode([
          {
            'number': 7,
            'title': 'Add pull request dialog',
            'headRefName': 'feature/x',
            'baseRefName': 'main',
            'state': 'OPEN',
            'isDraft': false,
            'headRefOid': prHeadOid,
            'author': {'login': 'octo'},
            'url': 'https://example.invalid/me/repo/pull/7',
            'updatedAt': '2024-01-01T00:00:00Z',
          },
        ]),
      );
    }
    if (joined.startsWith('pr view 7 --json headRefOid,state,headRefName')) {
      return _ok(
        jsonEncode({
          'headRefOid': prHeadOid,
          'state': prState,
          'headRefName': 'feature/x',
        }),
      );
    }
    if (joined.startsWith('pr view 7')) {
      return _ok(
        jsonEncode({
          'number': 7,
          'title': 'Add pull request dialog',
          'body': 'Body text',
          'state': prState,
          'isDraft': false,
          'headRefName': 'feature/x',
          'baseRefName': 'main',
          'headRefOid': prHeadOid,
          'author': {'login': 'octo'},
          'url': 'https://example.invalid/me/repo/pull/7',
          'reviewDecision': '',
          'mergeable': 'MERGEABLE',
          'additions': 10,
          'deletions': 2,
          'changedFiles': 3,
        }),
      );
    }
    if (joined.startsWith('pr diff')) {
      return _ok('diff --git a/x b/x\n+added\n');
    }
    if (failCode != 0) {
      return GhCommandResult(
        exitCode: failCode,
        stdout: '',
        stderr: 'https://token@example.invalid/me/repo.git failed',
      );
    }
    return _ok('');
  }
}

GitPrService _service(_FakeGitRunner git, _FakeGhRunner gh) =>
    GitPrService(GitService(runner: git), gh: gh);

void main() {
  test(
    'load parses repository slug, pushed branches and open pull requests',
    () async {
      final git = _FakeGitRunner();
      final gh = _FakeGhRunner();
      final snapshot = await _service(git, gh).load('/repo');

      expect(snapshot.slug, 'me/repo');
      expect(snapshot.currentBranch, 'feature/x');
      expect(snapshot.headOid, _oidC);
      // Branches without an upstream are not offered for PR creation.
      expect(snapshot.branches.map((b) => b.name), ['feature/x', 'main']);
      expect(snapshot.pullRequests.single.number, 7);
      expect(snapshot.pullRequests.single.author, 'octo');
      expect(snapshot.token, isNotEmpty);
      expect(git.mutations, isEmpty);
    },
  );

  test(
    'load rejects a non-repository, missing gh and non-GitHub repo',
    () async {
      final git = _FakeGitRunner();
      final gh = _FakeGhRunner();
      await expectLater(
        _service(git, gh).load('   '),
        throwsA(
          isA<GitPrValidationException>().having(
            (e) => e.error,
            'error',
            GitPrError.invalidRoot,
          ),
        ),
      );
      git.insideWorkTree = false;
      await expectLater(
        _service(git, gh).load('/repo'),
        throwsA(
          isA<GitPrValidationException>().having(
            (e) => e.error,
            'error',
            GitPrError.notRepository,
          ),
        ),
      );
      git.insideWorkTree = true;
      gh.available = false;
      await expectLater(
        _service(git, gh).load('/repo'),
        throwsA(
          isA<GitPrValidationException>().having(
            (e) => e.error,
            'error',
            GitPrError.ghUnavailable,
          ),
        ),
      );
      gh.available = true;
      gh.slug = null;
      await expectLater(
        _service(git, gh).load('/repo'),
        throwsA(
          isA<GitPrValidationException>().having(
            (e) => e.error,
            'error',
            GitPrError.noGithubRepo,
          ),
        ),
      );
    },
  );

  test('loadDetail returns detail plus unified diff', () async {
    final git = _FakeGitRunner();
    final gh = _FakeGhRunner();
    final view = await _service(git, gh).loadDetail('/repo', 7);

    expect(view.detail.number, 7);
    expect(view.detail.changedFiles, 3);
    expect(view.detail.headRefOid, _oidB);
    expect(view.diff, contains('diff --git'));
    expect(gh.writes, isEmpty);
  });

  test(
    'createPullRequest passes explicit argv and pins the repository',
    () async {
      final git = _FakeGitRunner();
      final gh = _FakeGhRunner();
      final service = _service(git, gh);
      final snapshot = await service.load('/repo');

      final next = await service.createPullRequest(
        '/repo',
        snapshot,
        base: 'main',
        head: 'feature/x',
        title: '  Add dialog  ',
        body: 'Details',
        draft: true,
        active: () => true,
      );

      final argv = gh.lastWrite()!;
      expect(argv.sublist(0, 3), ['pr', 'create', '--repo=me/repo']);
      expect(argv, contains('--base=main'));
      expect(argv, contains('--head=feature/x'));
      expect(argv, contains('--title=Add dialog'));
      expect(argv, contains('--body=Details'));
      expect(argv, contains('--draft'));
      expect(next.pullRequests.single.number, 7);
      expect(git.mutations, isEmpty);
    },
  );

  test(
    'create verifies the live remote head even when upstream is configured',
    () async {
      final gh = _FakeGhRunner()..prHeadOid = _oidC;
      final service = _service(_FakeGitRunner(), gh);
      final snapshot = await service.load('/repo');
      await expectLater(
        service.createPullRequest(
          '/repo',
          snapshot,
          base: 'main',
          head: 'feature/x',
          title: 'Feature',
          body: '',
          draft: false,
          active: () => true,
        ),
        throwsA(
          isA<GitPrValidationException>().having(
            (e) => e.error,
            'error',
            GitPrError.notPushed,
          ),
        ),
      );
      expect(gh.writes, isEmpty);
    },
  );

  test('createPullRequest rejects unpushed branches and bad input', () async {
    final git = _FakeGitRunner();
    final gh = _FakeGhRunner();
    final service = _service(git, gh);
    final snapshot = await service.load('/repo');

    Future<GitPrError?> errorFor({
      String base = 'main',
      String head = 'feature/x',
      String title = 'Title',
    }) async {
      try {
        await service.createPullRequest(
          '/repo',
          snapshot,
          base: base,
          head: head,
          title: title,
          body: '',
          draft: false,
          active: () => true,
        );
        return null;
      } on GitPrValidationException catch (e) {
        return e.error;
      }
    }

    expect(await errorFor(head: 'local-only'), GitPrError.notPushed);
    expect(await errorFor(title: '   '), GitPrError.emptyTitle);
    expect(await errorFor(head: 'main'), GitPrError.invalidBranch);
    expect(await errorFor(base: '-x'), GitPrError.invalidBranch);
    expect(gh.writes, isEmpty);
  });

  test('createPullRequest refuses a stale snapshot without writing', () async {
    final git = _FakeGitRunner();
    final gh = _FakeGhRunner();
    final service = _service(git, gh);
    final snapshot = await service.load('/repo');

    // The confirmed branch moved after the dialog read it.
    git.pushedOid = _oidC;
    await expectLater(
      service.createPullRequest(
        '/repo',
        snapshot,
        base: 'main',
        head: 'feature/x',
        title: 'Title',
        body: '',
        draft: false,
        active: () => true,
      ),
      throwsA(isA<GitPrStaleException>()),
    );
    expect(gh.writes, isEmpty);
  });

  test(
    'createPullRequest aborts when the caller is no longer active',
    () async {
      final git = _FakeGitRunner();
      final gh = _FakeGhRunner();
      final service = _service(git, gh);
      final snapshot = await service.load('/repo');

      await expectLater(
        service.createPullRequest(
          '/repo',
          snapshot,
          base: 'main',
          head: 'feature/x',
          title: 'Title',
          body: '',
          draft: false,
          active: () => false,
        ),
        throwsA(isA<GitPrAbortedException>()),
      );
      expect(gh.writes, isEmpty);
    },
  );

  test(
    'submitReview maps events to flags and requires a comment body',
    () async {
      final git = _FakeGitRunner();
      final gh = _FakeGhRunner();
      final service = _service(git, gh);
      final snapshot = await service.load('/repo');

      await expectLater(
        service.submitReview(
          '/repo',
          snapshot,
          number: 7,
          event: GitPrReviewEvent.comment,
          body: '   ',
          expectedHeadOid: _oidB,
          active: () => true,
        ),
        throwsA(
          isA<GitPrValidationException>().having(
            (e) => e.error,
            'error',
            GitPrError.emptyReviewBody,
          ),
        ),
      );

      await service.submitReview(
        '/repo',
        snapshot,
        number: 7,
        event: GitPrReviewEvent.approve,
        body: '',
        expectedHeadOid: _oidB,
        active: () => true,
      );
      expect(gh.lastWrite(), [
        'pr',
        'review',
        '7',
        '--repo=me/repo',
        '--approve',
      ]);

      await service.submitReview(
        '/repo',
        snapshot,
        number: 7,
        event: GitPrReviewEvent.requestChanges,
        body: 'Please fix tests',
        expectedHeadOid: _oidB,
        active: () => true,
      );
      expect(gh.lastWrite(), [
        'pr',
        'review',
        '7',
        '--repo=me/repo',
        '--request-changes',
        '--body=Please fix tests',
      ]);
    },
  );

  test('submitReview rejects a moved head commit or closed PR', () async {
    final git = _FakeGitRunner();
    final gh = _FakeGhRunner();
    final service = _service(git, gh);
    final snapshot = await service.load('/repo');

    gh.prHeadOid = _oidC;
    await expectLater(
      service.submitReview(
        '/repo',
        snapshot,
        number: 7,
        event: GitPrReviewEvent.approve,
        body: '',
        expectedHeadOid: _oidB,
        active: () => true,
      ),
      throwsA(isA<GitPrStaleException>()),
    );
    gh.prHeadOid = _oidB;
    gh.prState = 'CLOSED';
    await expectLater(
      service.submitReview(
        '/repo',
        snapshot,
        number: 7,
        event: GitPrReviewEvent.approve,
        body: '',
        expectedHeadOid: _oidB,
        active: () => true,
      ),
      throwsA(
        isA<GitPrValidationException>().having(
          (e) => e.error,
          'error',
          GitPrError.prNotOpen,
        ),
      ),
    );
    expect(gh.writes, isEmpty);
  });

  test(
    'mergePullRequest pins the head commit and never uses admin flags',
    () async {
      final git = _FakeGitRunner();
      final gh = _FakeGhRunner();
      final service = _service(git, gh);
      final snapshot = await service.load('/repo');

      await service.mergePullRequest(
        '/repo',
        snapshot,
        number: 7,
        method: GitPrMergeMethod.squash,
        headOid: _oidB,
        active: () => true,
      );

      final argv = gh.lastWrite()!;
      expect(argv.sublist(0, 3), ['pr', 'merge', '7']);
      expect(argv, contains('--repo=me/repo'));
      expect(argv, contains('--squash'));
      expect(argv, contains('--match-head-commit=$_oidB'));
      expect(argv, isNot(contains('--admin')));
      expect(argv, isNot(contains('--delete-branch')));
      expect(argv, isNot(contains('--auto')));
    },
  );

  test('mergePullRequest rejects an invalid or moved head commit', () async {
    final git = _FakeGitRunner();
    final gh = _FakeGhRunner();
    final service = _service(git, gh);
    final snapshot = await service.load('/repo');

    await expectLater(
      service.mergePullRequest(
        '/repo',
        snapshot,
        number: 7,
        method: GitPrMergeMethod.merge,
        headOid: '--admin',
        active: () => true,
      ),
      throwsA(
        isA<GitPrValidationException>().having(
          (e) => e.error,
          'error',
          GitPrError.invalidHeadOid,
        ),
      ),
    );

    gh.prHeadOid = _oidC;
    await expectLater(
      service.mergePullRequest(
        '/repo',
        snapshot,
        number: 7,
        method: GitPrMergeMethod.merge,
        headOid: _oidB,
        active: () => true,
      ),
      throwsA(isA<GitPrStaleException>()),
    );
    expect(gh.writes, isEmpty);
  });

  test(
    'gh failures surface only a step and exit code, never raw output',
    () async {
      final git = _FakeGitRunner();
      final gh = _FakeGhRunner();
      final service = _service(git, gh);
      final snapshot = await service.load('/repo');

      gh.failCode = 1;
      try {
        await service.createPullRequest(
          '/repo',
          snapshot,
          base: 'main',
          head: 'feature/x',
          title: 'Title',
          body: '',
          draft: false,
          active: () => true,
        );
        fail('expected a command failure');
      } on GitPrCommandException catch (e) {
        expect(e.step, 'create');
        expect(e.exitCode, 1);
        expect(e.toString(), isNot(contains('token')));
      }
    },
  );
}
