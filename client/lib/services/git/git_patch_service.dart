import '../../models/git_status.dart';
import 'git_command_runner.dart';
import 'git_patch.dart';
import 'git_service.dart';

class GitPatchStaleException implements Exception {
  const GitPatchStaleException();
}

class GitPatchSnapshot {
  GitPatchSnapshot._(this._root, this._change, this._status, this._raw)
    : patch = GitPatch.parse(_raw);

  final GitPatch patch;
  final String _root;
  final GitFileChange _change;
  final GitRepoStatus _status;
  final String _raw;

  /// Exact lossless diff displayed to a paired client. Line IDs depend on it.
  String get diff => _raw;
  GitRepoStatus get status => _status;
}

/// Partial staging only ever writes the index. Always regenerate the patch
/// from the Git output, never accept patch text from the caller.
class GitPatchService {
  GitPatchService(this._service);
  final GitService _service;

  static bool available(GitService service, GitFileChange change) =>
      service.runner is LocalGitCommandRunner &&
      change.kind == GitChangeKind.modified &&
      change.originalPath == null;

  LocalGitCommandRunner get _runner => _service.runner as LocalGitCommandRunner;

  Future<String> _diff(String root, GitFileChange change) =>
      _runner.runPatchCommand(root, [
        '--literal-pathspecs',
        'diff',
        if (change.staged) '--cached',
        '--no-color',
        '--no-ext-diff',
        '--no-textconv',
        '--no-renames',
        '--full-index',
        '--src-prefix=a/',
        '--dst-prefix=b/',
        '--unified=3',
        '--',
        change.path,
      ]);

  Future<GitPatchSnapshot> load(String root, GitFileChange change) async {
    if (root.isEmpty || !available(_service, change)) {
      throw const FormatException('Unsupported patch');
    }
    final status = await _service.status(root);
    if (status.hasConflicts ||
        !(change.staged ? status.staged : status.unstaged).contains(change)) {
      throw const GitPatchStaleException();
    }
    final raw = await _diff(root, change);
    // Exclude gitlinks, symlinks, mode changes and binary replacements.
    if (!RegExp(
          r'^index [0-9a-f]+\.\.[0-9a-f]+ 100(?:644|755)$',
          multiLine: true,
        ).hasMatch(raw) ||
        raw.contains('\x00') ||
        !raw.contains('\n@@ ') ||
        raw.contains('\ndiff --git ')) {
      throw const FormatException('Not a single text modification');
    }
    return GitPatchSnapshot._(root, change, status, raw);
  }

  Future<void> apply(
    GitPatchSnapshot snapshot,
    Set<int> selected, {
    required bool Function() active,
    void Function()? beforeWrite,
  }) {
    final root = snapshot._root;
    final change = snapshot._change;
    final selection = Set<int>.of(selected);
    Future<void> validateSelection() async {
      if (!active() ||
          _service.runner is! LocalGitCommandRunner ||
          await _service.status(root) != snapshot._status ||
          await _diff(root, change) != snapshot._raw ||
          !active()) {
        throw const GitPatchStaleException();
      }
    }

    return _service.withWriteLock(root, () async {
      await validateSelection();
      final patch = snapshot.patch.build(selection, unstage: change.staged);
      final args = [
        'apply',
        '--cached',
        '--whitespace=nowarn',
        if (change.staged) '--reverse',
      ];
      // Let Git verify context and the selected ranges before taking the index lock.
      await _runner.runPatchCommand(root, [
        ...args,
        '--check',
        '-',
      ], input: patch);
      await validateSelection();
      if (!active()) throw const GitPatchStaleException();
      beforeWrite?.call();
      await _runner.runPatchCommand(root, [...args, '-'], input: patch);
    });
  }
}
