@Tags(['integration'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_remote_service.dart';
import 'package:teampilot/services/git/git_service.dart';

/// End-to-end check of [GitRemoteService] against throwaway local repositories:
/// a bare repo plays the remote, a clone plays the working copy. Nothing here
/// touches the network — the "remote" is a directory on disk.
void main() {
  late Directory sandbox;
  late String bare;
  late String work;
  late GitRemoteService remote;
  late GitService git;

  Future<String> run(List<String> args, {String? dir}) async {
    final result = await Process.run('git', ['-C', dir ?? work, ...args]);
    expect(result.exitCode, 0, reason: '${args.join(' ')}: ${result.stderr}');
    return (result.stdout as String).trim();
  }

  Future<void> configure(String path) async {
    await run(['config', 'user.name', 'Remote Test'], dir: path);
    await run(['config', 'user.email', 'remote@example.invalid'], dir: path);
    await run(['config', 'commit.gpgSign', 'false'], dir: path);
    await run(['config', 'core.autocrlf', 'false'], dir: path);
    await run([
      'config',
      'core.hooksPath',
      '${sandbox.path}/no-hooks',
    ], dir: path);
  }

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('kite-remote-');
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

    // A second branch that exists only on the remote.
    await run(['branch', 'feature/x']);
    await run(['push', '-q', 'origin', 'feature/x']);
    await run(['branch', '-D', 'feature/x']);

    git = GitService();
    remote = GitRemoteService(git);
  });

  tearDown(() async {
    if (sandbox.existsSync()) {
      await sandbox.delete(recursive: true);
    }
  });

  test('loads remotes, remote branches and local upstreams', () async {
    final snapshot = await remote.load(work);
    expect(snapshot.headBranch, 'main');
    expect(snapshot.remotes.map((r) => r.name), contains('origin'));
    expect(
      snapshot.remoteBranches.map((b) => b.shortName),
      containsAll(['origin/main', 'origin/feature/x']),
    );
    // origin/HEAD is a symbolic pointer, never a listed branch.
    expect(snapshot.remoteBranches.any((b) => b.name == 'HEAD'), isFalse);
    final main = snapshot.localBranches.firstWhere((b) => b.name == 'main');
    expect(main.upstreamShort, 'origin/main');
    expect(main.hasUpstream, isTrue);
    expect(
      snapshot.groups(query: 'feature').single.branches.single.name,
      'feature/x',
    );
  });

  test('creates and switches to a local tracking branch', () async {
    final snapshot = await remote.load(work);
    final next = await remote.checkoutTracking(
      work,
      snapshot,
      remote: 'origin',
      remoteBranch: 'feature/x',
      localBranch: 'local-x',
      active: () => true,
    );

    expect(await run(['branch', '--show-current']), 'local-x');
    expect(
      await run(['rev-parse', '--abbrev-ref', 'local-x@{upstream}']),
      'origin/feature/x',
    );
    expect(next.headBranch, 'local-x');
    final created = next.localBranches.firstWhere((b) => b.name == 'local-x');
    expect(created.upstreamShort, 'origin/feature/x');
  });

  test('refuses to overwrite an existing local branch', () async {
    final snapshot = await remote.load(work);
    await expectLater(
      remote.checkoutTracking(
        work,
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
    expect(await run(['branch', '--show-current']), 'main');
  });

  test('sets and removes the upstream of an existing branch', () async {
    await run(['checkout', '-q', '-b', 'scratch']);
    final snapshot = await remote.load(work);
    final scratch = snapshot.localBranches.firstWhere(
      (b) => b.name == 'scratch',
    );
    expect(scratch.hasUpstream, isFalse);

    final tracked = await remote.setUpstream(
      work,
      snapshot,
      localBranch: 'scratch',
      remote: 'origin',
      remoteBranch: 'feature/x',
      active: () => true,
    );
    expect(
      tracked.localBranches
          .firstWhere((b) => b.name == 'scratch')
          .upstreamShort,
      'origin/feature/x',
    );
    expect(
      await run(['rev-parse', '--abbrev-ref', 'scratch@{upstream}']),
      'origin/feature/x',
    );

    final cleared = await remote.unsetUpstream(
      work,
      tracked,
      localBranch: 'scratch',
      active: () => true,
    );
    expect(
      cleared.localBranches.firstWhere((b) => b.name == 'scratch').hasUpstream,
      isFalse,
    );
    final probe = await Process.run('git', [
      '-C',
      work,
      'rev-parse',
      '--abbrev-ref',
      'scratch@{upstream}',
    ]);
    expect(probe.exitCode, isNot(0));
  });

  test('fetches a chosen remote and sees a new remote branch', () async {
    // Another clone pushes a branch our clone has never seen.
    final other = '${sandbox.path}/other';
    await run(['clone', '-q', bare, other], dir: sandbox.path);
    await configure(other);
    await run(['checkout', '-q', '-b', 'from-elsewhere'], dir: other);
    await File('$other/other.txt').writeAsString('other\n');
    await run(['add', 'other.txt'], dir: other);
    await run(['commit', '-qm', 'other'], dir: other);
    await run(['push', '-q', 'origin', 'from-elsewhere'], dir: other);

    final before = await remote.load(work);
    expect(
      before.remoteBranches.any((b) => b.name == 'from-elsewhere'),
      isFalse,
    );

    final after = await remote.fetchRemote(
      work,
      before,
      remote: 'origin',
      active: () => true,
    );
    expect(after.remoteBranches.any((b) => b.name == 'from-elsewhere'), isTrue);
  });

  test(
    'publishes the current branch to a chosen remote without forcing',
    () async {
      await run(['checkout', '-q', '-b', 'publish-me']);
      final snapshot = await remote.load(work);
      final published = await remote.publishCurrentBranch(
        work,
        snapshot,
        remote: 'origin',
        active: () => true,
      );

      expect(
        await run(['ls-remote', '--heads', bare, 'publish-me']),
        contains('refs/heads/publish-me'),
      );
      expect(
        published.localBranches
            .firstWhere((b) => b.name == 'publish-me')
            .upstreamShort,
        'origin/publish-me',
      );

      // A diverged remote branch is rejected, never overwritten.
      await run(['commit', '--allow-empty', '-qm', 'local-work']);
      final other = '${sandbox.path}/other2';
      await run(['clone', '-q', bare, other], dir: sandbox.path);
      await configure(other);
      await run(['checkout', '-q', 'publish-me'], dir: other);
      await File('$other/theirs.txt').writeAsString('theirs\n');
      await run(['add', 'theirs.txt'], dir: other);
      await run(['commit', '-qm', 'theirs'], dir: other);
      await run(['push', '-q', 'origin', 'publish-me'], dir: other);

      final stale = await remote.load(work);
      await expectLater(
        remote.publishCurrentBranch(
          work,
          stale,
          remote: 'origin',
          active: () => true,
        ),
        throwsA(isA<GitException>()),
      );
      expect(
        await run(['ls-remote', '--heads', bare, 'publish-me']),
        isNot(contains(await run(['rev-parse', 'HEAD']))),
      );
    },
  );

  test('a snapshot taken before another clone pushed is stale', () async {
    final snapshot = await remote.load(work);
    // The remote moves forward behind our back.
    final other = '${sandbox.path}/other3';
    await run(['clone', '-q', bare, other], dir: sandbox.path);
    await configure(other);
    await File('$other/moved.txt').writeAsString('moved\n');
    await run(['add', 'moved.txt'], dir: other);
    await run(['commit', '-qm', 'moved'], dir: other);
    await run(['push', '-q', 'origin', 'main'], dir: other);

    // Local refs did not change, so the confirmed snapshot is still current and
    // a fetch is allowed (it is the read-modify-write of remote refs only).
    final fetched = await remote.fetchRemote(
      work,
      snapshot,
      remote: 'origin',
      active: () => true,
    );
    expect(
      fetched.remoteBranches
          .firstWhere((b) => b.shortName == 'origin/main')
          .oid,
      await run(['rev-parse', 'main'], dir: bare),
    );

    // Now the local refs moved: an older snapshot must be rejected.
    await expectLater(
      remote.fetchRemote(work, snapshot, remote: 'origin', active: () => true),
      throwsA(isA<GitRemoteStaleException>()),
    );
  });

  test(
    'an inactive caller aborts and leaves the repository untouched',
    () async {
      final snapshot = await remote.load(work);
      await expectLater(
        remote.checkoutTracking(
          work,
          snapshot,
          remote: 'origin',
          remoteBranch: 'feature/x',
          active: () => false,
        ),
        throwsA(isA<GitRemoteAbortedException>()),
      );
      expect(await run(['branch', '--show-current']), 'main');
      expect((await run(['branch', '--list', 'feature/x'])).isEmpty, isTrue);
    },
  );
}
