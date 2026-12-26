import 'dart:io';

import '../git/git_command_runner.dart';
import 'agent_workspace.dart';

/// Read-only inspector for an [AgentWorkspace].
///
/// Verifies that both worktrees, their branches, the shared repository and the
/// recorded base commit still match the workspace record, then summarizes the
/// task branch commits, the task worktree's pending files and the merge state
/// of the target branch. Nothing here mutates the index, worktree, refs or
/// performs an actual merge.
class AgentWorkspaceInspector {
  AgentWorkspaceInspector({GitCommandRunner? runner})
    : _runner = runner ?? LocalGitCommandRunner();

  /// Maximum entries reported per file list (committed, pending, conflicts).
  static const int maxEntries = 100;

  final GitCommandRunner _runner;

  Future<AgentWorkspaceReport> inspect(AgentWorkspace tree) async {
    try {
      if (!await _runner.isAvailable.timeout(const Duration(seconds: 15))) {
        return _unavailable();
      }
      if (!await _matchesRecord(tree)) return _unavailable();

      final (sourceHead, head) = await (
        _revParse(tree.source, 'HEAD'),
        _revParse(tree.directory, 'HEAD'),
      ).wait;
      final base =
          await _revParse(tree.directory, tree.base) ??
          await _revParse(tree.source, tree.base);
      if (sourceHead == null || head == null || base == null) {
        return _unavailable();
      }

      final (baseToHead, baseToSource) = await (
        _isAncestor(tree.directory, base, head),
        _isAncestor(tree.directory, base, sourceHead),
      ).wait;
      if (baseToHead != true || baseToSource != true) return _unavailable();

      final diff = await _run(tree.directory, [
        'diff',
        '--name-only',
        '-z',
        '$base..$head',
      ]);
      const status = ['status', '--porcelain', '-z', '--untracked-files=all'];
      final (pending, targetStatus) = await (
        _run(tree.directory, status),
        _run(tree.source, status),
      ).wait;
      if (diff == null ||
          diff.exitCode != 0 ||
          pending == null ||
          pending.exitCode != 0 ||
          targetStatus == null ||
          targetStatus.exitCode != 0) {
        return _unavailable();
      }

      final allCommitted = _parseNulList(diff.stdout);
      final allPending = _parseStatusPaths(pending.stdout);
      final sourceDirty = targetStatus.stdout.isNotEmpty;

      var merge = AgentMergeState.unavailable;
      var allConflicts = const <String>[];

      final headInSource = await _isAncestor(tree.directory, head, sourceHead);
      if (headInSource == null) return _unavailable();
      if (headInSource) {
        merge = AgentMergeState.unchanged;
      } else {
        final sourceInHead = await _isAncestor(
          tree.directory,
          sourceHead,
          head,
        );
        if (sourceInHead == null) return _unavailable();
        if (sourceInHead) {
          merge = AgentMergeState.fastForward;
        } else {
          final mergeTree = await _run(tree.directory, [
            'merge-tree',
            '--write-tree',
            '--name-only',
            '-z',
            sourceHead,
            head,
          ]);
          if (mergeTree != null && mergeTree.exitCode == 0) {
            merge = AgentMergeState.clean;
          } else if (mergeTree != null && mergeTree.exitCode == 1) {
            merge = AgentMergeState.conflict;
            allConflicts = _parseMergeTreeConflicts(mergeTree.stdout);
          } else {
            // Old git without `merge-tree --write-tree`, or another failure.
            merge = AgentMergeState.unavailable;
          }
        }
      }

      final truncated =
          allCommitted.length > maxEntries ||
          allPending.length > maxEntries ||
          allConflicts.length > maxEntries;
      return AgentWorkspaceReport(
        sourceHead: sourceHead,
        head: head,
        committed: List.unmodifiable(allCommitted.take(maxEntries)),
        pending: List.unmodifiable(allPending.take(maxEntries)),
        truncated: truncated,
        sourceDirty: sourceDirty,
        merge: merge,
        conflicts: List.unmodifiable(allConflicts.take(maxEntries)),
      );
    } on Object {
      return _unavailable();
    }
  }

  AgentWorkspaceReport _unavailable() {
    return const AgentWorkspaceReport(
      sourceHead: '',
      head: '',
      committed: [],
      pending: [],
      truncated: false,
      sourceDirty: false,
      merge: AgentMergeState.unavailable,
    );
  }

  /// Both paths must still be the recorded worktrees of the same repository,
  /// checked out on the recorded branches.
  Future<bool> _matchesRecord(AgentWorkspace tree) async {
    if (_samePath(tree.source, tree.directory)) return false;

    final sourceTop = await _stdout(tree.source, [
      'rev-parse',
      '--show-toplevel',
    ]);
    if (sourceTop == null || !_samePath(sourceTop.trim(), tree.source)) {
      return false;
    }
    final directoryTop = await _stdout(tree.directory, [
      'rev-parse',
      '--show-toplevel',
    ]);
    if (directoryTop == null ||
        !_samePath(directoryTop.trim(), tree.directory)) {
      return false;
    }

    final sourceBranch = await _stdout(tree.source, [
      'symbolic-ref',
      '--quiet',
      '--short',
      'HEAD',
    ]);
    if (sourceBranch == null ||
        sourceBranch.trim() != tree.targetBranch.trim()) {
      return false;
    }
    final directoryBranch = await _stdout(tree.directory, [
      'symbolic-ref',
      '--quiet',
      '--short',
      'HEAD',
    ]);
    if (directoryBranch == null ||
        directoryBranch.trim() != tree.branch.trim()) {
      return false;
    }

    final sourceCommon = await _stdout(tree.source, [
      'rev-parse',
      '--path-format=absolute',
      '--git-common-dir',
    ]);
    final directoryCommon = await _stdout(tree.directory, [
      'rev-parse',
      '--path-format=absolute',
      '--git-common-dir',
    ]);
    if (sourceCommon == null || directoryCommon == null) return false;
    return _samePath(sourceCommon.trim(), directoryCommon.trim());
  }

  Future<String?> _revParse(String dir, String rev) async {
    final out = await _stdout(dir, [
      'rev-parse',
      '--verify',
      '--quiet',
      '$rev^{commit}',
    ]);
    if (out == null) return null;
    final value = out.trim();
    return value.isEmpty ? null : value;
  }

  Future<String?> _stdout(String dir, List<String> args) async {
    final result = await _run(dir, args);
    if (result == null || result.exitCode != 0) return null;
    return result.stdout;
  }

  /// `null` when git could not answer; otherwise whether [ancestor] is an
  /// ancestor of [descendant].
  Future<bool?> _isAncestor(
    String dir,
    String ancestor,
    String descendant,
  ) async {
    final result = await _run(dir, [
      'merge-base',
      '--is-ancestor',
      ancestor,
      descendant,
    ]);
    if (result == null) return null;
    if (result.exitCode == 0) return true;
    if (result.exitCode == 1) return false;
    return null;
  }

  Future<GitCommandResult?> _run(String dir, List<String> args) async {
    try {
      return await _runner
          .runInDirectory(dir, args)
          .timeout(const Duration(seconds: 45));
    } on Object {
      return null;
    }
  }

  // Do not materialize a second copy of the entire status output. The extra
  // row is a sentinel used to signal truncation in the UI.
  static Iterable<String> _tokens(String output) sync* {
    var start = 0;
    while (start < output.length) {
      final end = output.indexOf('\x00', start);
      if (end < 0) throw const FormatException('Unterminated git output');
      yield output.substring(start, end);
      start = end + 1;
    }
  }

  static List<String> _parseNulList(String output) =>
      _tokens(output).where((s) => s.isNotEmpty).take(maxEntries + 1).toList();

  /// Parse `git status --porcelain -z` into current paths, skipping the
  /// original path token emitted after rename/copy entries.
  static List<String> _parseStatusPaths(String output) {
    if (output.isEmpty) return const [];
    final tokens = _tokens(output).iterator;
    final paths = <String>[];
    while (paths.length <= maxEntries && tokens.moveNext()) {
      final entry = tokens.current;
      if (entry.length < 4 || entry[2] != ' ') {
        throw const FormatException('Invalid porcelain status');
      }
      final status = entry.substring(0, 2);
      paths.add(entry.substring(3));
      if ((status.contains('R') || status.contains('C')) &&
          !tokens.moveNext()) {
        throw const FormatException('Missing rename source');
      }
    }
    return paths;
  }

  /// Parse `git merge-tree --write-tree --name-only -z` conflict names.
  ///
  /// Output starts with the written tree OID, followed by the conflicted file
  /// names, an empty NUL token, then informational messages. Returns nothing
  /// unless at least one conflict name precedes the empty token.
  static List<String> _parseMergeTreeConflicts(String output) {
    if (output.isEmpty) return const [];
    return _tokens(output)
        .skip(1)
        .takeWhile((name) => name.isNotEmpty)
        .take(maxEntries + 1)
        .toList();
  }

  static String _normalizePath(String path) {
    var value = path.trim().replaceAll('\\', '/');
    while (value.length > 1 && value.endsWith('/')) {
      if (RegExp(r'^[A-Za-z]:/$').hasMatch(value)) break;
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  static bool _samePath(String a, String b) {
    final left = _normalizePath(a);
    final right = _normalizePath(b);
    if (left == right) return true;
    if (Platform.isWindows &&
        RegExp(r'^[A-Za-z]:/').hasMatch(left) &&
        RegExp(r'^[A-Za-z]:/').hasMatch(right)) {
      return left.toLowerCase() == right.toLowerCase();
    }
    return false;
  }
}
