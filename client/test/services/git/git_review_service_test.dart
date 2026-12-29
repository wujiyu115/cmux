import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_review_parsers.dart';
import 'package:teampilot/services/git/git_review_service.dart';
import 'package:teampilot/services/git/git_service.dart' show GitException;

/// Fake [GitCommandRunner]: records every `(dir, args)` call and answers from a
/// scripted handler. No process is ever spawned.
class _FakeGitRunner implements GitCommandRunner {
  _FakeGitRunner(this.onRun, {this.available = true});

  final Future<GitCommandResult> Function(String dir, List<String> args) onRun;
  final bool available;

  final List<List<String>> calls = [];
  final List<String> dirs = [];

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) {
    calls.add(List<String>.of(args));
    dirs.add(dir);
    return onRun(dir, args);
  }
}

GitCommandResult _ok(String stdout) =>
    GitCommandResult(exitCode: 0, stdout: stdout, stderr: '');

GitCommandResult _fail(int code, String stderr) =>
    GitCommandResult(exitCode: code, stdout: '', stderr: stderr);

/// The git subcommand: first arg that is not a `-` flag (skips
/// `--literal-pathspecs`).
String _cmd(List<String> args) =>
    args.firstWhere((a) => !a.startsWith('-'), orElse: () => '');

const _root = '/repo';
const _sha1 = '1111111111111111111111111111111111111111';
const _sha2 = '2222222222222222222222222222222222222222';
const _parent = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _mergeBase = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const _baseSha = 'cccccccccccccccccccccccccccccccccccccccc';

void main() {
  group('history', () {
    test('parses commits, keeps special characters and paginates', () async {
      final logOut =
          '$_sha1\u001f Ada Lovelace \u001f2024-03-04T05:06:07+08:00\u001f'
          'fix: handle "quotes" and 中文 paths\u001e\n'
          '$_sha2\u001fBob\u001f2024-03-01T00:00:00Z\u001froot commit\u001e\n';
      final runner = _FakeGitRunner((dir, args) async => _ok(logOut));
      final service = GitReviewService(runner);

      final commits = await service.history(_root, skip: 10, limit: 5);

      expect(commits, hasLength(2));
      expect(commits[0].sha, _sha1);
      expect(commits[0].author, ' Ada Lovelace ');
      expect(commits[0].subject, 'fix: handle "quotes" and 中文 paths');
      expect(commits[0].date, DateTime.parse('2024-03-04T05:06:07+08:00'));
      expect(commits[1].sha, _sha2);
      expect(commits[1].date, DateTime.parse('2024-03-01T00:00:00Z'));
      expect(runner.dirs.single, _root);
      expect(runner.calls.single, [
        'log',
        '--no-color',
        '--skip=10',
        '--max-count=5',
        '--format=$gitReviewLogFormat',
      ]);
    });

    test('clamps skip/limit and short-circuits when limit <= 0', () async {
      final runner = _FakeGitRunner((dir, args) async => _ok(''));
      final service = GitReviewService(runner);

      await service.history(_root, skip: -7, limit: 9999);
      expect(runner.calls.single[2], '--skip=0');
      expect(runner.calls.single[3], '--max-count=$gitReviewMaxHistoryLimit');

      final empty = await service.history(_root, limit: 0);
      expect(empty, isEmpty);
      expect(runner.calls, hasLength(1));
    });

    test('unborn branch / empty repository yields no commits', () async {
      final runner = _FakeGitRunner(
        (dir, args) async => _fail(
          128,
          "fatal: your current branch 'main' does not have any commits yet",
        ),
      );
      final service = GitReviewService(runner);

      expect(await service.history(_root), isEmpty);
    });

    test('real git failures surface as GitException', () async {
      final runner = _FakeGitRunner(
        (dir, args) async => _fail(128, 'fatal: cannot change to /repo'),
      );
      final service = GitReviewService(runner);

      await expectLater(
        service.history(_root),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('cannot change to'),
          ),
        ),
      );
    });

    test('throws when git is unavailable', () async {
      final runner = _FakeGitRunner(
        (dir, args) async => _ok(''),
        available: false,
      );
      final service = GitReviewService(runner);

      await expectLater(service.history(_root), throwsA(isA<GitException>()));
      expect(runner.calls, isEmpty);
    });
  });

  group('changes', () {
    test('diffs a commit against its parent, keeping odd file names', () async {
      final diffTreeOut =
          'M\u0000docs/with space.md\u0000'
          'R100\u0000old name.txt\u0000new name.txt\u0000'
          'A\u0000dir/中文 文件.txt\u0000'
          'D\u0000gone.txt\u0000'
          'M\u0000assets/logo.png\u0000'
          'T\u0000link\u0000';
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-list') return _ok('$_sha1 $_parent\n');
        return _ok(diffTreeOut);
      });
      final service = GitReviewService(runner);

      final files = await service.changes(_root, revision: _sha1);

      expect(runner.calls, hasLength(2));
      expect(runner.calls[0], ['rev-list', '--parents', '-n', '1', _sha1]);
      final diffArgs = runner.calls[1];
      expect(
        diffArgs,
        containsAll(<String>[
          'diff-tree',
          '--name-status',
          '-z',
          '-M',
          '--no-commit-id',
          '-r',
        ]),
      );
      expect(diffArgs.contains('--root'), isFalse);
      expect(diffArgs.sublist(diffArgs.length - 2), [_parent, _sha1]);

      expect(files.map((f) => f.path).toList(), [
        'docs/with space.md',
        'new name.txt',
        'dir/中文 文件.txt',
        'gone.txt',
        'assets/logo.png',
        'link',
      ]);
      expect(files[0].kind, GitChangeKind.modified);
      expect(files[1].kind, GitChangeKind.renamed);
      expect(files[1].originalPath, 'old name.txt');
      expect(files[2].kind, GitChangeKind.added);
      expect(files[3].kind, GitChangeKind.deleted);
      expect(files[4].kind, GitChangeKind.modified, reason: 'binary is M');
      expect(files[5].kind, GitChangeKind.modified, reason: 'type change');
      // Commit entries are not index entries.
      expect(files.every((f) => !f.staged), isTrue);
    });

    test('root commit is diffed against the empty tree via --root', () async {
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-list') return _ok('$_sha1\n');
        return _ok('A\u0000first.txt\u0000');
      });
      final service = GitReviewService(runner);

      final files = await service.changes(_root, revision: _sha1);

      final diffArgs = runner.calls[1];
      expect(diffArgs.contains('--root'), isTrue);
      expect(diffArgs.sublist(diffArgs.length - 2), ['--root', _sha1]);
      expect(files.single.kind, GitChangeKind.added);
      expect(files.single.path, 'first.txt');
    });

    test('merge commit uses the first parent only', () async {
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-list') {
          return _ok(
            '$_sha1 $_parent 9999999999999999999999999999999999999999\n',
          );
        }
        return _ok('');
      });
      final service = GitReviewService(runner);

      await service.changes(_root, revision: _sha1);

      expect(runner.calls[1].sublist(runner.calls[1].length - 2), [
        _parent,
        _sha1,
      ]);
    });

    test('accepts a 64-char SHA-256 object name', () async {
      const sha256 =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      const parent256 =
          'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-list') return _ok('$sha256 $parent256\n');
        return _ok('');
      });
      final service = GitReviewService(runner);

      await service.changes(_root, revision: sha256);

      expect(runner.calls[1].sublist(runner.calls[1].length - 2), [
        parent256,
        sha256,
      ]);
    });

    test(
      'rejects abbreviated SHAs and ref names without running git',
      () async {
        final runner = _FakeGitRunner((dir, args) async => _ok(''));
        final service = GitReviewService(runner);

        for (final bad in <String>['abc1234', 'HEAD', 'main', '--all', '']) {
          await expectLater(
            service.changes(_root, revision: bad),
            throwsA(isA<GitException>()),
            reason: 'revision=$bad',
          );
        }
        expect(runner.calls, isEmpty);
      },
    );

    test('unknown commit surfaces the git error', () async {
      final runner = _FakeGitRunner(
        (dir, args) async => _fail(128, "fatal: bad object $_sha1"),
      );
      final service = GitReviewService(runner);

      await expectLater(
        service.changes(_root, revision: _sha1),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('bad object'),
          ),
        ),
      );
    });
  });

  group('commitDiff', () {
    test('quotes paths literally and truncates oversized diffs', () async {
      const longDiff =
          'diff --git a/a.txt b/a.txt\n'
          '--- a/a.txt\n'
          '+++ b/a.txt\n'
          '@@ -1 +1 @@\n'
          '-old line\n'
          '+new line\n'
          '+another line\n';
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-list') return _ok('$_sha1 $_parent\n');
        return _ok(longDiff);
      });
      final service = GitReviewService(runner);

      final full = await service.commitDiff(
        _root,
        revision: _sha1,
        path: 'docs/with space.md',
      );
      expect(full, longDiff);

      final diffArgs = runner.calls[1];
      expect(diffArgs.first, '--literal-pathspecs');
      expect(
        diffArgs,
        containsAll(<String>[
          'diff-tree',
          '-p',
          '--no-color',
          '--no-ext-diff',
          '--no-textconv',
          '-M',
          '--no-commit-id',
          '-r',
        ]),
      );
      expect(diffArgs.sublist(diffArgs.length - 4), [
        _parent,
        _sha1,
        '--',
        'docs/with space.md',
      ]);

      final cut = await service.commitDiff(
        _root,
        revision: _sha1,
        path: 'docs/with space.md',
        maxChars: 60,
      );
      expect(cut.length, lessThan(longDiff.length));
      expect(cut, contains(gitReviewTruncatedMarker));
      expect(gitReviewDiffWasTruncated(cut), isTrue);
      expect(gitReviewDiffWasTruncated(full), isFalse);
    });

    test('returns git binary notice and accepts exit code 1', () async {
      const notice =
          'diff --git a/logo.png b/logo.png\n'
          'Binary files a/logo.png and b/logo.png differ\n';
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-list') return _ok('$_sha1\n');
        return GitCommandResult(exitCode: 1, stdout: notice, stderr: '');
      });
      final service = GitReviewService(runner);

      final out = await service.commitDiff(
        _root,
        revision: _sha1,
        path: 'logo.png',
      );

      expect(out, notice);
      final diffArgs = runner.calls[1];
      expect(diffArgs.contains('--root'), isTrue);
    });

    test('rejects traversal, absolute and option-like paths', () async {
      final runner = _FakeGitRunner((dir, args) async => _ok(''));
      final service = GitReviewService(runner);

      for (final bad in <String>[
        '../outside.txt',
        'a/../../b.txt',
        '/etc/passwd',
        '-file.txt',
        'C:/Windows/win.ini',
        '',
      ]) {
        await expectLater(
          service.commitDiff(_root, revision: _sha1, path: bad),
          throwsA(isA<GitException>()),
          reason: 'path=$bad',
        );
      }
      expect(runner.calls, isEmpty);
    });

    test('throws on non-diff git failures', () async {
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-list') return _ok('$_sha1 $_parent\n');
        return _fail(128, 'fatal: bad revision');
      });
      final service = GitReviewService(runner);

      await expectLater(
        service.commitDiff(_root, revision: _sha1, path: 'a.txt'),
        throwsA(isA<GitException>()),
      );
    });
  });

  group('compare', () {
    test('uses merge-base baseline, not the base tip', () async {
      final runner = _FakeGitRunner((dir, args) async {
        switch (_cmd(args)) {
          case 'rev-parse':
            return _ok('$_baseSha\n');
          case 'merge-base':
            return _ok('$_mergeBase\n');
          case 'diff':
            if (args.contains('--name-status')) {
              return _ok(
                'M\u0000lib/a.dart\u0000'
                'R100\u0000old/b.dart\u0000new/b.dart\u0000'
                'A\u0000assets/logo.png\u0000',
              );
            }
            return _ok(
              '3\t1\tlib/a.dart\n'
              '0\t0\0old/b.dart\0new/b.dart\n'
              '-\t-\tassets/logo.png\n',
            );
        }
        return _fail(1, 'unexpected ${args.join(' ')}');
      });
      final service = GitReviewService(runner);

      final cmp = await service.compare(_root, base: 'origin/main');

      expect(cmp.mergeBase, _mergeBase);
      expect(cmp.files.map((f) => f.path).toList(), [
        'lib/a.dart',
        'new/b.dart',
        'assets/logo.png',
      ]);
      expect(cmp.files[1].kind, GitChangeKind.renamed);
      expect(cmp.files[1].originalPath, 'old/b.dart');
      expect(cmp.additions, 3);
      expect(cmp.deletions, 1, reason: 'binary and NUL line ignored');
      expect(cmp.hasChanges, isTrue);

      expect(runner.calls[0], [
        'rev-parse',
        '--verify',
        '--quiet',
        'origin/main^{commit}',
      ]);
      expect(runner.calls[1], ['merge-base', _baseSha, 'HEAD']);
      expect(runner.calls[2], [
        'diff',
        '--name-status',
        '-z',
        '-M',
        _mergeBase,
        'HEAD',
      ]);
      expect(runner.calls[3], ['diff', '--numstat', '-M', _mergeBase, 'HEAD']);
    });

    test('rejects unsafe or magical base refs without running git', () async {
      final runner = _FakeGitRunner((dir, args) async => _ok(''));
      final service = GitReviewService(runner);

      for (final bad in <String>[
        '',
        '--upload-pack=touch',
        '-p',
        'main..evil',
        'main^',
        'HEAD~1',
        'refs/heads/main:file',
        'main file',
        'main\u0000',
        'a//b',
        'branch.lock',
        'trailing/',
      ]) {
        await expectLater(
          service.compare(_root, base: bad),
          throwsA(isA<GitException>()),
          reason: 'base=$bad',
        );
      }
      expect(runner.calls, isEmpty);
    });

    test('accepts a local branch name and a full SHA base', () async {
      final runner = _FakeGitRunner((dir, args) async {
        switch (_cmd(args)) {
          case 'rev-parse':
            return _ok('$_sha2\n');
          case 'merge-base':
            return _ok('$_mergeBase\n');
          case 'diff':
            return _ok('');
        }
        return _fail(1, 'unexpected');
      });
      final service = GitReviewService(runner);

      final byLocal = await service.compare(_root, base: 'main');
      final bySha = await service.compare(_root, base: _sha2);

      expect(byLocal.hasChanges, isFalse);
      expect(bySha.mergeBase, _mergeBase);
      expect(bySha.additions, 0);
      expect(bySha.deletions, 0);
    });

    test('unknown base ref surfaces as GitException', () async {
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-parse') return _ok('');
        return _ok('');
      });
      final service = GitReviewService(runner);

      await expectLater(
        service.compare(_root, base: 'nope'),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('unknown revision nope'),
          ),
        ),
      );
      expect(runner.calls, hasLength(1));
    });

    test('unrelated histories (merge-base exit 1) throw', () async {
      final runner = _FakeGitRunner((dir, args) async {
        if (_cmd(args) == 'rev-parse') return _ok('$_sha2\n');
        if (_cmd(args) == 'merge-base') return _fail(1, '');
        return _ok('');
      });
      final service = GitReviewService(runner);

      await expectLater(
        service.compare(_root, base: 'main'),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('no common ancestor'),
          ),
        ),
      );
      expect(runner.calls, hasLength(2));
    });
  });

  group('compareDiff', () {
    test('diffs HEAD against merge-base for one path', () async {
      const diff = 'diff --git a/a.txt b/a.txt\n@@ -1 +1 @@\n-a\n+b\n';
      final runner = _FakeGitRunner((dir, args) async {
        switch (_cmd(args)) {
          case 'rev-parse':
            return _ok('$_sha2\n');
          case 'merge-base':
            return _ok('$_mergeBase\n');
          case 'diff':
            return _ok(diff);
        }
        return _fail(1, 'unexpected');
      });
      final service = GitReviewService(runner);

      final out = await service.compareDiff(
        _root,
        base: 'main',
        path: 'lib/a.dart',
      );

      expect(out, diff);
      final diffArgs = runner.calls.last;
      expect(diffArgs.first, '--literal-pathspecs');
      expect(
        diffArgs,
        containsAll(<String>[
          'diff',
          '--no-color',
          '--no-ext-diff',
          '--no-textconv',
          '-M',
          _mergeBase,
          'HEAD',
          '--',
          'lib/a.dart',
        ]),
      );
      expect(diffArgs.contains(_sha2), isFalse, reason: 'never the base tip');
    });

    test('truncates and returns empty string when nothing changed', () async {
      final big = 'x' * 500;
      final runner = _FakeGitRunner((dir, args) async {
        switch (_cmd(args)) {
          case 'rev-parse':
            return _ok('$_sha2\n');
          case 'merge-base':
            return _ok('$_mergeBase\n');
          case 'diff':
            return _ok(big);
        }
        return _fail(1, 'unexpected');
      });
      final service = GitReviewService(runner);

      final cut = await service.compareDiff(
        _root,
        base: 'main',
        path: 'a.txt',
        maxChars: 100,
      );
      expect(cut.length, lessThan(big.length));
      expect(gitReviewDiffWasTruncated(cut), isTrue);

      final emptyRunner = _FakeGitRunner((dir, args) async {
        switch (_cmd(args)) {
          case 'rev-parse':
            return _ok('$_sha2\n');
          case 'merge-base':
            return _ok('$_mergeBase\n');
          case 'diff':
            return _ok('');
        }
        return _fail(1, 'unexpected');
      });
      final empty = await GitReviewService(emptyRunner)
          .compareDiff(_root, base: 'main', path: 'a.txt');
      expect(empty, isEmpty);
    });

    test('rejects unsafe base and bad paths before running git', () async {
      final runner = _FakeGitRunner((dir, args) async => _ok(''));
      final service = GitReviewService(runner);

      await expectLater(
        service.compareDiff(_root, base: '--exec=boom', path: 'a.txt'),
        throwsA(isA<GitException>()),
      );
      await expectLater(
        service.compareDiff(_root, base: 'main', path: '../../secret'),
        throwsA(isA<GitException>()),
      );
      expect(runner.calls, isEmpty);
    });
  });

  group('parsers', () {
    test('parseNameStatusZ skips a stray commit id token', () {
      final out = '$_sha1\n\u0000M\u0000a.txt\u0000A\u0000b.txt\u0000';
      final files = parseNameStatusZ(out);
      expect(files.map((f) => f.path).toList(), ['a.txt', 'b.txt']);
    });

    test('parseNameStatusZ handles copy status and newline in name', () {
      final out = 'C75\u0000src.txt\u0000copy of\nsrc.txt\u0000';
      final files = parseNameStatusZ(out);
      expect(files.single.path, 'copy of\nsrc.txt');
      expect(files.single.originalPath, 'src.txt');
      expect(files.single.kind, GitChangeKind.renamed);
    });

    test('parseReviewLog tolerates malformed records and missing dates', () {
      final log =
          '$_sha1\u001fAuthor\u001fnot-a-date\u001fsubject\u001e\n'
          'garbage\u001e\n'
          '\u001f\u001f\u001f\u001e\n';
      final commits = parseReviewLog(log);
      expect(commits, hasLength(1));
      expect(commits.single.subject, 'subject');
      expect(
        commits.single.date,
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
    });

    test('parseReviewDate falls back to the epoch when empty', () {
      expect(
        parseReviewDate(''),
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
    });

    test('parseNumstat ignores binary rows', () {
      final counts = parseNumstat('5\t2\ta.txt\n-\t-\timg.png\n!\n');
      expect(counts.additions, 5);
      expect(counts.deletions, 2);
    });

    test('truncateReviewDiff keeps short diffs and cuts on newline', () {
      expect(truncateReviewDiff('short', maxChars: 50), 'short');
      final out = truncateReviewDiff(
        'line one\nline two\nline three\nline four\n',
        maxChars: 25,
      );
      expect(out, startsWith('line one\nline two\n'));
      expect(out, contains('diff truncated'));
      expect(out, contains('more characters]'));
    });

    test('truncateReviewDiff with non-positive cap is a no-op', () {
      expect(truncateReviewDiff('abc', maxChars: 0), 'abc');
    });

    test('isFullGitSha validates 40/64 hex only', () {
      expect(isFullGitSha(_sha1), isTrue);
      expect(isFullGitSha('abc1234'), isFalse);
      expect(isFullGitSha('z' * 40), isFalse);
    });
  });

  group('historyGraph', () {
    const parent2 = 'dddddddddddddddddddddddddddddddddddddddd';

    test('asks git for topo order, parents and full decorations', () async {
      final runner = _FakeGitRunner((dir, args) async => _ok(''));
      final service = GitReviewService(runner);

      await service.historyGraph(_root, skip: 40, limit: 20);

      expect(runner.calls.single, [
        'log',
        '--no-color',
        '--topo-order',
        '--decorate=full',
        '--skip=40',
        '--max-count=20',
        '--format=$gitReviewGraphLogFormat',
      ]);
    });

    test('parses parents, refs, merges and paginates', () async {
      final logOut =
          '$_sha1\u001f$_parent $parent2\u001fAda\u001f2024-03-04T05:06:07Z\u001f'
          'Merge pull request #7\u001f'
          'HEAD -> refs/heads/main, refs/remotes/origin/main, '
          'refs/remotes/origin/HEAD, refs/tags/v1.0\u001e\n'
          '$_sha2\u001f\u001fBob\u001f2024-03-01T00:00:00Z\u001froot commit\u001f\u001e\n';
      final runner = _FakeGitRunner((dir, args) async => _ok(logOut));
      final service = GitReviewService(runner);

      final graph = await service.historyGraph(_root, limit: 5);

      expect(graph, hasLength(2));
      expect(graph[0].sha, _sha1);
      expect(graph[0].parents, [_parent, parent2]);
      expect(graph[0].isMerge, isTrue);
      expect(graph[0].isHead, isTrue);
      expect(graph[0].commit.subject, 'Merge pull request #7');
      expect(graph[0].commit.author, 'Ada');
      expect(graph[0].refs, [
        const GitReviewRef(name: 'HEAD', kind: GitReviewRefKind.head),
        const GitReviewRef(name: 'main', kind: GitReviewRefKind.branch),
        const GitReviewRef(name: 'origin/main', kind: GitReviewRefKind.remote),
        const GitReviewRef(name: 'v1.0', kind: GitReviewRefKind.tag),
      ]);
      expect(graph[1].sha, _sha2);
      expect(graph[1].parents, isEmpty);
      expect(graph[1].isMerge, isFalse);
      expect(graph[1].isHead, isFalse);
      expect(graph[1].refs, isEmpty);
    });

    test('clamps skip/limit and short-circuits when limit <= 0', () async {
      final runner = _FakeGitRunner((dir, args) async => _ok(''));
      final service = GitReviewService(runner);

      await service.historyGraph(_root, skip: -3, limit: 9999);
      expect(runner.calls.single[4], '--skip=0');
      expect(runner.calls.single[5], '--max-count=$gitReviewMaxHistoryLimit');

      expect(await service.historyGraph(_root, limit: 0), isEmpty);
      expect(runner.calls, hasLength(1));
    });

    test('empty repository yields no graph rows', () async {
      final runner = _FakeGitRunner(
        (dir, args) async => _fail(128, 'fatal: bad default revision \'HEAD\''),
      );
      final service = GitReviewService(runner);

      expect(await service.historyGraph(_root), isEmpty);
    });

    test('git failures surface as GitException', () async {
      final runner = _FakeGitRunner(
        (dir, args) async => _fail(128, 'fatal: cannot change to /repo'),
      );
      final service = GitReviewService(runner);

      await expectLater(
        service.historyGraph(_root),
        throwsA(
          isA<GitException>().having(
            (e) => e.message,
            'message',
            contains('cannot change to'),
          ),
        ),
      );
    });

    test('parseReviewGraphLog skips malformed records', () async {
      final out =
          'nope\u001f\u001f\u001f\u001f\u001e\n'
          '$_sha1\u001f$_sha2\u001fAda\u001f2024-01-01T00:00:00Z\u001fkeeps \u001f in subject\u001f\u001e\n';
      final rows = parseReviewGraphLog(out);

      expect(rows, hasLength(1));
      expect(rows.single.sha, _sha1);
      expect(rows.single.commit.subject, 'keeps \u001f in subject');
      expect(rows.single.parents, [_sha2]);
    });

    test('parseReviewRefs ignores unknown namespaces and remote HEAD', () {
      expect(parseReviewRefs(''), isEmpty);
      expect(
        parseReviewRefs(
          'HEAD, refs/remotes/origin/HEAD, refs/stash, refs/notes/commits',
        ),
        [const GitReviewRef(name: 'HEAD', kind: GitReviewRefKind.head)],
      );
      expect(parseReviewRefs('refs/heads/feature/x, refs/tags/v2'), [
        const GitReviewRef(name: 'feature/x', kind: GitReviewRefKind.branch),
        const GitReviewRef(name: 'v2', kind: GitReviewRefKind.tag),
      ]);
    });
  });
}
