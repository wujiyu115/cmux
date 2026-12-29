@Tags(['integration'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_pr_service.dart';
import 'package:teampilot/services/git/git_service.dart';

/// End-to-end check of [GitPrService] against throwaway local repositories.
///
/// The real `git` binary provides repository/branch state; the GitHub CLI is a
/// recording fake so nothing here contacts GitHub or any other service.
class _RecordingGh implements GhCommandRunner {
  bool available = true;
  String prHeadOid = '';
  String prState = 'OPEN';
  final List<List<String>> calls = [];

  List<List<String>> get writes => [
    for (final call in calls)
      if (call.length >= 2 &&
          const {'create', 'review', 'merge'}.contains(call[1]))
        call,
  ];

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
      return _ok(jsonEncode({'nameWithOwner': 'me/repo'}));
    }
    if (joined.startsWith('pr list')) {
      return _ok(
        jsonEncode([
          {
            'number': 12,
            'title': 'Feature branch',
            'headRefName': 'feature/x',
            'baseRefName': 'main',
            'state': 'OPEN',
            'isDraft': false,
            'headRefOid': prHeadOid,
            'author': {'login': 'octo'},
            'url': 'https://example.invalid/me/repo/pull/12',
            'updatedAt': '2024-01-01T00:00:00Z',
          },
        ]),
      );
    }
    if (joined.startsWith('pr view 12 --json headRefOid,state,headRefName')) {
      return _ok(
        jsonEncode({
          'headRefOid': prHeadOid,
          'state': prState,
          'headRefName': 'feature/x',
        }),
      );
    }
    if (joined.startsWith('pr diff')) return _ok('diff --git a/x b/x\n');
    return _ok('');
  }
}

void main() {
  late Directory sandbox;
  late String bare;
  late String work;
  late GitPrService service;
  late _RecordingGh gh;

  Future<String> run(List<String> args, {String? dir}) async {
    final result = await Process.run('git', ['-C', dir ?? work, ...args]);
    expect(result.exitCode, 0, reason: '${args.join(' ')}: ${result.stderr}');
    return (result.stdout as String).trim();
  }

  Future<void> configure(String path) async {
    await run(['config', 'user.name', 'PR Test'], dir: path);
    await run(['config', 'user.email', 'pr@example.invalid'], dir: path);
    await run(['config', 'commit.gpgSign', 'false'], dir: path);
    await run(['config', 'core.autocrlf', 'false'], dir: path);
    await run([
      'config',
      'core.hooksPath',
      '${sandbox.path}/no-hooks',
    ], dir: path);
  }

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('kite-pr-');
    await Directory('${sandbox.path}/no-hooks').create();

    bare = '${sandbox.path}/origin.git';
    await Directory(bare).create();
    await run(['init', '-q', '--bare', '-b', 'main'], dir: bare);
    await configure(bare);

    work = '${sandbox.path}/work';
    await run(['clone', '-q', bare, work], dir: sandbox.path);
    await configure(work);
    await File('$work/readme.txt').writeAsString('first\n');
    await run(['add', 'readme.txt']);
    await run(['commit', '-qm', 'init']);
    await run(['push', '-q', '-u', 'origin', 'main']);

    await run(['checkout', '-q', '-b', 'feature/x']);
    await File('$work/feature.txt').writeAsString('feature\n');
    await run(['add', 'feature.txt']);
    await run(['commit', '-qm', 'feature']);
    await run(['push', '-q', '-u', 'origin', 'feature/x']);

    // A local-only branch without an upstream must never be offered.
    await run(['branch', 'local-only']);

    gh = _RecordingGh();
    gh.prHeadOid = await run(['rev-parse', 'HEAD']);
    service = GitPrService(GitService(), gh: gh);
  });

  tearDown(() async {
    if (sandbox.existsSync()) {
      await sandbox.delete(recursive: true);
    }
  });

  test('load reads pushed local branches and current branch', () async {
    final snapshot = await service.load(work);
    expect(snapshot.slug, 'me/repo');
    expect(snapshot.currentBranch, 'feature/x');
    expect(snapshot.branches.map((b) => b.name), ['feature/x', 'main']);
    expect(snapshot.branchNamed('feature/x')!.oid, gh.prHeadOid);
    expect(snapshot.pullRequests.single.number, 12);
  });

  test('create writes argv only after the repo is unchanged', () async {
    final snapshot = await service.load(work);
    await service.createPullRequest(
      work,
      snapshot,
      base: 'main',
      head: 'feature/x',
      title: 'Feature branch',
      body: 'Body',
      draft: false,
      active: () => true,
    );
    final argv = gh.writes.single;
    expect(argv, contains('--repo=me/repo'));
    expect(argv, contains('--base=main'));
    expect(argv, contains('--head=feature/x'));
    expect(argv, isNot(contains('--draft')));
  });

  test('a commit after load makes the confirmed create stale', () async {
    final snapshot = await service.load(work);
    await File('$work/late.txt').writeAsString('late\n');
    await run(['add', 'late.txt']);
    await run(['commit', '-qm', 'late']);

    await expectLater(
      service.createPullRequest(
        work,
        snapshot,
        base: 'main',
        head: 'feature/x',
        title: 'Feature branch',
        body: '',
        draft: false,
        active: () => true,
      ),
      throwsA(isA<GitPrStaleException>()),
    );
    expect(gh.writes, isEmpty);
  });

  test('merge pins the resolved head commit', () async {
    final snapshot = await service.load(work);
    final headOid = snapshot.branchNamed('feature/x')!.oid;
    await service.mergePullRequest(
      work,
      snapshot,
      number: 12,
      method: GitPrMergeMethod.merge,
      headOid: headOid,
      active: () => true,
    );
    final argv = gh.writes.single;
    expect(argv, contains('--match-head-commit=$headOid'));
    expect(argv, isNot(contains('--admin')));
    expect(argv, isNot(contains('--delete-branch')));
  });

  test('merge rejects a head commit that is not the live PR head', () async {
    final snapshot = await service.load(work);
    await expectLater(
      service.mergePullRequest(
        work,
        snapshot,
        number: 12,
        method: GitPrMergeMethod.squash,
        headOid: 'ffffffffffffffffffffffffffffffffffffffff',
        active: () => true,
      ),
      throwsA(isA<GitPrStaleException>()),
    );
    expect(gh.writes, isEmpty);
  });
}
