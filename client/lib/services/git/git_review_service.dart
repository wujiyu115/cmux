// Local, read-only commit history and branch comparison for the review UI.
//
// Wraps [GitCommandRunner] and only ever issues read-only git commands
// (`log`, `rev-list`, `rev-parse`, `merge-base`, `diff`, `diff-tree`). Any
// caller-supplied revision is validated before use:
//   * commit revisions must be full hex SHAs (never arbitrary refs);
//   * base refs must be safe ref names and are resolved to a commit SHA first,
//     so `git merge-base` only ever sees validated object names;
//   * paths must be repo-relative and are passed after `--` with
//     `--literal-pathspecs` so glob/magic characters in real file names are
//     matched literally.
// Nothing here writes to the repository or the index.

import '../../models/git_status.dart';
import 'git_command_runner.dart';
import 'git_review_models.dart';
import 'git_review_parsers.dart';
import 'git_service.dart' show GitException;

export 'git_review_models.dart';

/// Default cap for a single file diff from [GitReviewService.commitDiff] /
/// [GitReviewService.compareDiff]. Oversized diffs are cut on a line boundary
/// and end with [gitReviewTruncatedMarker].
const int gitReviewDiffMaxChars = 400000;

/// Maximum commits returned by one [GitReviewService.history] page.
const int gitReviewMaxHistoryLimit = 200;

class GitReviewService {
  GitReviewService(this._runner);

  final GitCommandRunner _runner;

  /// One page of commits on the current branch (newest first).
  ///
  /// [skip] is clamped to >= 0 and [limit] to [gitReviewMaxHistoryLimit];
  /// `limit <= 0` returns an empty list without running git. An unborn branch
  /// / empty repository yields an empty list rather than an error.
  Future<List<GitReviewCommit>> history(
    String root, {
    int skip = 0,
    int limit = 40,
  }) async {
    final stdout = await _log(root, skip: skip, limit: limit, graph: false);
    if (stdout == null) return const [];
    return List.unmodifiable(parseReviewLog(stdout));
  }

  /// One page of commits for the history graph, in `--topo-order`.
  ///
  /// Unlike [history] each row also carries its parents (`%P`) and the refs
  /// decorating it (`%D` with `--decorate=full`). Pagination works the same
  /// way: `--skip`/`--max-count` slice the same stable topo order, so a later
  /// page continues the lanes of the previous one.
  Future<List<GitReviewGraphCommit>> historyGraph(
    String root, {
    int skip = 0,
    int limit = 40,
  }) async {
    final stdout = await _log(root, skip: skip, limit: limit, graph: true);
    if (stdout == null) return const [];
    return List.unmodifiable(parseReviewGraphLog(stdout));
  }

  /// Runs `git log`, returning null when there is nothing to list (limit <= 0
  /// or an unborn branch / empty repository).
  Future<String?> _log(
    String root, {
    required int skip,
    required int limit,
    required bool graph,
  }) async {
    await _ensureAvailable();
    final safeSkip = skip < 0 ? 0 : skip;
    final safeLimit = limit > gitReviewMaxHistoryLimit
        ? gitReviewMaxHistoryLimit
        : limit;
    if (safeLimit <= 0) return null;

    final args = <String>[
      'log',
      '--no-color',
      if (graph) '--topo-order',
      if (graph) '--decorate=full',
      '--skip=$safeSkip',
      '--max-count=$safeLimit',
      '--format=${graph ? gitReviewGraphLogFormat : gitReviewLogFormat}',
    ];
    final result = await _runner.runInDirectory(root, args);
    if (result.exitCode != 0) {
      if (_isEmptyHistory(result)) return null;
      throw GitException(_errorFrom(result, 'git log'));
    }
    return result.stdout;
  }

  /// Files changed by the single commit [revision] compared to its parent.
  ///
  /// [revision] must be a full SHA. A root (parentless) commit is diffed
  /// against the empty tree via `--root`; a merge commit is diffed against its
  /// first parent. Returned entries are commit entries, so `staged` is false.
  Future<List<GitFileChange>> changes(
    String root, {
    required String revision,
  }) async {
    await _ensureAvailable();
    final sha = _requireFullSha(revision);
    final parent = await _firstParent(root, sha);

    final args = <String>[
      'diff-tree',
      '--no-commit-id',
      '-r',
      '-M',
      '--name-status',
      '-z',
    ];
    if (parent == null) {
      args.addAll(['--root', sha]);
    } else {
      args.addAll([parent, sha]);
    }
    final out = await _run(root, args);
    return List.unmodifiable(parseNameStatusZ(out));
  }

  /// Unified diff of one file in commit [revision] (vs its parent).
  ///
  /// Binary files return git's "Binary files … differ" notice instead of raw
  /// bytes. The result is capped at [maxChars] characters.
  Future<String> commitDiff(
    String root, {
    required String revision,
    required String path,
    int maxChars = gitReviewDiffMaxChars,
  }) async {
    await _ensureAvailable();
    final sha = _requireFullSha(revision);
    final rel = _requireRepoPath(path);
    final parent = await _firstParent(root, sha);

    final args = <String>[
      '--literal-pathspecs',
      'diff-tree',
      '-p',
      '--no-color',
      '--no-ext-diff',
      '--no-textconv',
      '-r',
      '-M',
      '--no-commit-id',
    ];
    if (parent == null) {
      args.addAll(['--root', sha]);
    } else {
      args.addAll([parent, sha]);
    }
    args.addAll(['--', rel]);

    final out = await _runDiff(root, args);
    return truncateReviewDiff(out, maxChars: maxChars);
  }

  /// Compares `HEAD` against the merge-base with [base].
  ///
  /// [base] must be a safe ref name (a local branch such as `main`, a
  /// remote-tracking ref such as `origin/main`, a tag or a full SHA). It is
  /// resolved to a commit first, then `git merge-base <base> HEAD` supplies
  /// the baseline, so only commits made on this branch since it diverged are
  /// reported — not changes the base gained afterwards.
  Future<GitBranchComparison> compare(
    String root, {
    required String base,
  }) async {
    await _ensureAvailable();
    final ref = _validateRef(base);
    final baseSha = await _resolveCommit(root, ref);
    final mergeBase = await _mergeBaseSha(root, baseSha);

    final filesOut = await _run(root, [
      'diff',
      '--name-status',
      '-z',
      '-M',
      mergeBase,
      'HEAD',
    ]);
    final numstatOut = await _run(root, [
      'diff',
      '--numstat',
      '-M',
      mergeBase,
      'HEAD',
    ]);
    final counts = parseNumstat(numstatOut);
    return GitBranchComparison(
      mergeBase: mergeBase,
      files: List.unmodifiable(parseNameStatusZ(filesOut)),
      additions: counts.additions,
      deletions: counts.deletions,
    );
  }

  /// Unified diff of one file for [compare], i.e. `HEAD` against the
  /// merge-base with [base] (never the base tip).
  Future<String> compareDiff(
    String root, {
    required String base,
    required String path,
    int maxChars = gitReviewDiffMaxChars,
  }) async {
    await _ensureAvailable();
    final ref = _validateRef(base);
    final rel = _requireRepoPath(path);
    final baseSha = await _resolveCommit(root, ref);
    final mergeBase = await _mergeBaseSha(root, baseSha);

    final out = await _runDiff(root, [
      '--literal-pathspecs',
      'diff',
      '--no-color',
      '--no-ext-diff',
      '--no-textconv',
      '-M',
      mergeBase,
      'HEAD',
      '--',
      rel,
    ]);
    return truncateReviewDiff(out, maxChars: maxChars);
  }

  Future<void> _ensureAvailable() async {
    if (!await _runner.isAvailable) {
      throw GitException('git executable not found on PATH');
    }
  }

  /// Runs git and throws [GitException] on non-zero exit; returns stdout.
  Future<String> _run(String root, List<String> args) async {
    final result = await _runner.runInDirectory(root, args);
    if (result.exitCode != 0) {
      throw GitException(_errorFrom(result, 'git ${args.first}'));
    }
    return result.stdout;
  }

  /// Like [_run] but treats exit code 1 as success (`git diff` reports
  /// "differences found" that way).
  Future<String> _runDiff(String root, List<String> args) async {
    final result = await _runner.runInDirectory(root, args);
    if (result.exitCode == 0 || result.exitCode == 1) return result.stdout;
    throw GitException(_errorFrom(result, 'git diff'));
  }

  /// First parent of [sha], or null for a root commit. Throws when [sha] is
  /// not a commit in this repository.
  Future<String?> _firstParent(String root, String sha) async {
    final result = await _runner.runInDirectory(root, [
      'rev-list',
      '--parents',
      '-n',
      '1',
      sha,
    ]);
    if (result.exitCode != 0) {
      throw GitException(_errorFrom(result, 'unknown revision $sha'));
    }
    final tokens = result.stdout
        .trim()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.isEmpty || tokens.first != sha) {
      throw GitException('unknown revision $sha');
    }
    if (tokens.length < 2) return null;
    final parent = tokens[1];
    if (!isFullGitSha(parent)) {
      throw GitException('unexpected parent id for $sha');
    }
    return parent;
  }

  /// Resolves a validated ref to a full commit SHA.
  Future<String> _resolveCommit(String root, String ref) async {
    final result = await _runner.runInDirectory(root, [
      'rev-parse',
      '--verify',
      '--quiet',
      '$ref^{commit}',
    ]);
    final sha = result.stdout.trim();
    if (result.exitCode != 0 || !isFullGitSha(sha)) {
      final detail = _errorFrom(result, '');
      throw GitException(detail.isEmpty ? 'unknown revision $ref' : detail);
    }
    return sha;
  }

  /// `git merge-base <baseSha> HEAD`, rejecting unrelated histories.
  Future<String> _mergeBaseSha(String root, String baseSha) async {
    final result = await _runner.runInDirectory(root, [
      'merge-base',
      baseSha,
      'HEAD',
    ]);
    if (result.exitCode != 0) {
      if (result.exitCode == 1 && result.stderr.trim().isEmpty) {
        throw GitException('no common ancestor with base branch');
      }
      throw GitException(_errorFrom(result, 'git merge-base'));
    }
    final sha = result.stdout.trim();
    if (!isFullGitSha(sha)) {
      throw GitException('git merge-base returned no commit');
    }
    return sha;
  }

  static bool _isEmptyHistory(GitCommandResult result) {
    final text = '${result.stderr}\n${result.stdout}'.toLowerCase();
    return text.contains('does not have any commits') ||
        text.contains('bad default revision') ||
        text.contains('unknown revision') ||
        text.contains('ambiguous argument') ||
        text.contains('not a git repository');
  }

  static String _errorFrom(GitCommandResult result, String fallback) {
    final err = result.stderr.trim();
    if (err.isNotEmpty) return err;
    final out = result.stdout.trim();
    if (out.isNotEmpty) return out;
    return fallback;
  }

  static String _requireFullSha(String revision) {
    final value = revision.trim();
    if (!isFullGitSha(value)) {
      throw GitException('invalid commit revision: $revision');
    }
    return value;
  }

  /// Validates a branch/tag ref before handing it to git.
  static String _validateRef(String base) {
    final value = base.trim();
    if (value.isEmpty) {
      throw GitException('invalid base ref');
    }
    if (value.length > 255) {
      throw GitException('invalid base ref');
    }
    if (value.startsWith('-') ||
        value.startsWith('/') ||
        value.endsWith('/') ||
        value.endsWith('.') ||
        value.endsWith('.lock') ||
        value.contains('..') ||
        value.contains('//') ||
        value.contains('@{') ||
        value == '@') {
      throw GitException('invalid base ref: $base');
    }
    // Reject whitespace, control characters and git revision/pathspec magic.
    if (RegExp(r'[\x00-\x20\x7f~^:?*\[\\]').hasMatch(value)) {
      throw GitException('invalid base ref: $base');
    }
    return value;
  }

  /// Validates a repo-relative path from [changes] output. The path is still
  /// passed after `--` with literal pathspecs, this only rejects nonsense.
  static String _requireRepoPath(String path) {
    if (path.isEmpty || path.length > 4096) {
      throw GitException('invalid path');
    }
    if (path.contains('\u0000')) {
      throw GitException('invalid path');
    }
    if (path.startsWith('-') || path.startsWith('/')) {
      throw GitException('invalid path: $path');
    }
    if (RegExp(r'^[A-Za-z]:').hasMatch(path)) {
      throw GitException('invalid path: $path');
    }
    for (final segment in path.split('/')) {
      if (segment == '..') {
        throw GitException('invalid path: $path');
      }
    }
    return path;
  }
}
