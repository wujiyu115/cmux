import '../../models/git_status.dart';
import '../git/git_command_runner.dart' show LocalGitCommandRunner;
import '../git/git_patch_service.dart';
import '../git/git_review_service.dart';
import '../git/git_service.dart';

/// Narrow seam over [GitService] / [GitReviewService] used by the paired
/// phone's source-control actions.
///
/// The phone never runs git itself: every read and write below is executed on
/// the host, inside the pane's own runtime context, and every write goes
/// through [withWriteLock] so it serializes with the desktop panel.
abstract interface class PairingGitBackend {
  Future<GitRepoStatus> status(String root);

  /// Full SHA of HEAD, or an empty string while the branch has no commit yet.
  Future<String> headRevision(String root);

  /// Digest of the staged index content (`git diff --cached --raw --no-abbrev`).
  Future<String> stagedDigest(String root);

  /// Marker of an in-progress merge / rebase / cherry-pick / revert, or null.
  Future<String?> operationState(String root);

  /// Unified diff of one path in one area: the index when [staged], otherwise
  /// the working tree (untracked paths are shown as a full addition).
  Future<String> diffFile(
    String root, {
    required String path,
    required bool staged,
    required bool untracked,
  });

  Future<List<GitReviewCommit>> history(
    String root, {
    required int skip,
    required int limit,
  });

  Future<List<GitFileChange>> commitFiles(
    String root, {
    required String revision,
  });

  Future<String> commitDiff(
    String root, {
    required String revision,
    required String path,
  });

  /// Runs [action] while holding the host-wide write lock for [root].
  Future<T> withWriteLock<T>(String root, Future<T> Function() action);

  Future<void> stage(String root, List<String> paths);
  Future<void> unstage(String root, List<String> paths);
  Future<void> commit(String root, String message);

  /// Push to the branch's existing upstream, never forced.
  Future<void> push(String root);

  /// Fast-forward-only pull from the branch's existing upstream.
  Future<void> pull(String root);
}

/// Optional capabilities. Hosts without them still serve the original protocol.
abstract interface class PairingGitReviewBackend implements PairingGitBackend {
  GitPatchService? get patches;
  Future<List<GitReviewGraphCommit>> historyGraph(
    String root, {
    required int skip,
    required int limit,
  });
}

class GitServicePairingGitBackend implements PairingGitReviewBackend {
  GitServicePairingGitBackend(GitService git, {GitReviewService? review})
    : _git = git,
      _review = review ?? GitReviewService(git.runner);

  final GitService _git;
  final GitReviewService _review;

  /// Git "pseudoref" files that mean an operation is mid-flight. `commit`,
  /// `push` and `pull` refuse to run while any of them resolves.
  static const List<String> _stateMarkers = [
    'MERGE_HEAD',
    'REBASE_HEAD',
    'CHERRY_PICK_HEAD',
    'REVERT_HEAD',
    'rebase-merge/onto',
    'rebase-apply/onto',
  ];

  GitCommandRunner get _runner => _git.runner;

  @override
  GitPatchService? get patches =>
      _runner is LocalGitCommandRunner ? GitPatchService(_git) : null;

  @override
  Future<List<GitReviewGraphCommit>> historyGraph(
    String root, {
    required int skip,
    required int limit,
  }) => _review.historyGraph(root, skip: skip, limit: limit);

  @override
  Future<GitRepoStatus> status(String root) => _git.status(root);

  @override
  Future<String> headRevision(String root) async {
    final result = await _runner.runInDirectory(root, [
      'rev-parse',
      '--verify',
      '-q',
      'HEAD',
    ]);
    if (result.exitCode != 0) return '';
    return result.stdout.trim();
  }

  @override
  Future<String> stagedDigest(String root) async {
    final result = await _runner.runInDirectory(root, [
      'diff',
      '--cached',
      '--raw',
      '--no-abbrev',
    ]);
    if (result.exitCode != 0) {
      throw GitException(
        result.stderr.trim().isEmpty
            ? 'git diff --cached failed'
            : result.stderr.trim(),
      );
    }
    return result.stdout;
  }

  @override
  Future<String?> operationState(String root) async {
    for (final marker in _stateMarkers) {
      final result = await _runner.runInDirectory(root, [
        'rev-parse',
        '--verify',
        '-q',
        marker,
      ]);
      if (result.exitCode == 0) return marker;
    }
    return null;
  }

  @override
  Future<String> diffFile(
    String root, {
    required String path,
    required bool staged,
    required bool untracked,
  }) {
    return _git.diff(
      root,
      GitFileChange(
        path: path,
        staged: staged,
        kind: untracked ? GitChangeKind.untracked : GitChangeKind.modified,
      ),
    );
  }

  @override
  Future<List<GitReviewCommit>> history(
    String root, {
    required int skip,
    required int limit,
  }) => _review.history(root, skip: skip, limit: limit);

  @override
  Future<List<GitFileChange>> commitFiles(
    String root, {
    required String revision,
  }) => _review.changes(root, revision: revision);

  @override
  Future<String> commitDiff(
    String root, {
    required String revision,
    required String path,
  }) => _review.commitDiff(root, revision: revision, path: path);

  @override
  Future<T> withWriteLock<T>(String root, Future<T> Function() action) =>
      _git.withWriteLock<T>(root, action);

  @override
  Future<void> stage(String root, List<String> paths) =>
      _git.stage(root, paths);

  @override
  Future<void> unstage(String root, List<String> paths) =>
      _git.unstage(root, paths);

  @override
  Future<void> commit(String root, String message) =>
      _git.commit(root, message);

  @override
  Future<void> push(String root) => _git.pushUpstream(root);

  @override
  Future<void> pull(String root) => _git.pullFastForward(root);
}
