import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'git_command_runner.dart' show GitCommandResult;
import 'git_revision_history.dart';
import 'git_service.dart';

export 'git_revision_history.dart' show GitRevisionCommit, GitRevisionError;

enum GitRevisionAction { pick, revert, resume, abort }

class GitRevisionState {
  const GitRevisionState._({
    required this.root,
    required this.head,
    required this.branch,
    required this.clean,
    required this.blocked,
    required this.conflictPaths,
    required this.unstaged,
    required this.staged,
    required this.pending,
    required this.pendingSha,
    required String fingerprint,
  }) : _fingerprint = fingerprint;

  final String root;
  final String head;
  final String branch;
  final bool clean;
  final bool blocked;
  final List<String> conflictPaths;
  bool get conflicts => conflictPaths.isNotEmpty;
  final bool unstaged;
  final bool staged;
  final GitRevisionAction? pending;
  final String? pendingSha;
  final String _fingerprint;

  bool get canStart => !blocked && clean && pending == null;
  bool get canResume =>
      !blocked && pending != null && !conflicts && !unstaged && staged;
  bool get canAbort => !blocked && pending != null;
}

class GitRevisionPreview {
  const GitRevisionPreview._(this.state, this.action, this.commit, this.stat);

  final GitRevisionState state;
  final GitRevisionAction action;
  final GitRevisionCommit commit;
  final String stat;
}

/// Single-commit operations only. Never run --continue on a multi-commit
/// sequencer: that would also apply commits outside the reviewed change.
class GitRevisionService {
  GitRevisionService(this.git, this.root, this.active)
    : history = GitRevisionHistory(git, root, active);

  final GitService git;
  final String root;
  final bool Function() active;
  final GitRevisionHistory history;

  void _check() {
    if (root.trim().isEmpty || !active()) throw GitRevisionError.stale;
  }

  Future<GitCommandResult> _run(List<String> args) async {
    _check();
    final result = await git.runner.runInDirectory(root, [
      '--no-replace-objects',
      ...args,
    ]);
    _check();
    return result;
  }

  Future<String> _read(List<String> args) async {
    final result = await _run(args);
    if (result.exitCode != 0) throw GitRevisionError.failed;
    return result.stdout;
  }

  Future<String?> _marker(String name) async {
    final result = await _run(['rev-parse', '--verify', '--quiet', name]);
    if (result.exitCode == 1 && result.stdout.isEmpty) return null;
    if (result.exitCode != 0) throw GitRevisionError.failed;
    return revisionSha(result.stdout.trim());
  }

  // The worktree-specific Git directory can be elsewhere for linked worktrees.
  // hash-object without -w reads a file without creating anything in the ODB.
  Future<String?> _fileId(String dir, String name) async {
    final result = await _run([
      'hash-object',
      '--no-filters',
      '--',
      '$dir/$name',
    ]);
    if (result.exitCode == 128 && result.stdout.isEmpty) return null;
    if (result.exitCode != 0) throw GitRevisionError.failed;
    return revisionSha(result.stdout.trim());
  }

  static const _diffFlags = [
    '--no-ext-diff',
    '--no-textconv',
    '--no-color',
    '--no-renames',
    '--ignore-submodules=none',
  ];

  Future<GitRevisionState> inspect() async {
    final dir = (await _read(['rev-parse', '--absolute-git-dir'])).trimRight();
    if (dir.isEmpty || dir.contains('\n')) throw GitRevisionError.failed;
    final markers = await Future.wait([
      _marker('CHERRY_PICK_HEAD'),
      _marker('REVERT_HEAD'),
      _marker('MERGE_HEAD'),
      _marker('REBASE_HEAD'),
    ]);
    final pick = markers[0];
    final revert = markers[1];
    final pending = pick != null
        ? GitRevisionAction.pick
        : revert != null
        ? GitRevisionAction.revert
        : null;
    final files = await Future.wait([
      _fileId(dir, 'sequencer/todo'),
      _fileId(dir, 'rebase-merge/head-name'),
      _fileId(dir, 'rebase-apply/next'),
      if (pending != null) _fileId(dir, 'MERGE_MSG'),
    ]);
    final blocked =
        markers.skip(2).any((id) => id != null) ||
        files.take(3).any((id) => id != null) ||
        (pick != null && revert != null);
    final index = await _read(['ls-files', '--stage', '-z', '--', ':/']);
    final worktree = pending == null
        ? ''
        : await _read([
            'diff',
            ..._diffFlags,
            '--binary',
            '--full-index',
            'HEAD',
            '--',
          ]);
    final status = await _read([
      'status',
      '--porcelain=v2',
      '--branch',
      '-z',
      '--no-renames',
      '--untracked-files=all',
      '--ignore-submodules=none',
    ]);
    final lines = status.split('\x00').where((s) => s.isNotEmpty);
    String field(String key) => lines
        .firstWhere(
          (line) => line.startsWith(key),
          orElse: () => throw GitRevisionError.failed,
        )
        .substring(key.length);
    final head = revisionSha(field('# branch.oid '));
    final branch = field('# branch.head ');
    final changes = lines.where((line) => !line.startsWith('# ')).toList();
    final fingerprint = sha256
        .convert(
          utf8.encode(
            jsonEncode([root, dir, markers, files, index, worktree, status]),
          ),
        )
        .toString();
    return GitRevisionState._(
      root: root,
      head: head,
      branch: branch,
      clean: changes.isEmpty,
      blocked: blocked,
      // Unmerged porcelain v2 records have ten fields before the raw path.
      conflictPaths: List.unmodifiable([
        for (final line in changes)
          if (line.startsWith('u ')) line.split(' ').skip(10).join(' '),
      ]),
      staged: changes.any((line) => line.startsWith('1 ') && line[2] != '.'),
      unstaged: changes.any((line) => !line.startsWith('1 ') || line[3] != '.'),
      pending: pending,
      pendingSha: pick ?? revert,
      fingerprint: fingerprint,
    );
  }

  String _target(
    GitRevisionState state,
    GitRevisionAction action,
    String? sha,
  ) {
    if (root != state.root) throw GitRevisionError.stale;
    switch (action) {
      case GitRevisionAction.pick:
      case GitRevisionAction.revert:
        if (!state.canStart) throw GitRevisionError.blocked;
        return revisionSha(sha ?? '');
      case GitRevisionAction.resume:
      case GitRevisionAction.abort:
        if (sha != null ||
            !(action == GitRevisionAction.resume
                ? state.canResume
                : state.canAbort)) {
          throw GitRevisionError.blocked;
        }
        return revisionSha(state.pendingSha!);
    }
  }

  Future<GitRevisionPreview> preview(
    GitRevisionState state,
    GitRevisionAction action, {
    String? sha,
  }) async {
    final target = _target(state, action, sha);
    final commit = await history.lookup(target);
    if (commit.merge) throw GitRevisionError.merge;
    await history.verifySingleParent(target);
    final stat = state.pending == null
        ? await _read([
            'diff-tree',
            '-r',
            '--root',
            '--no-commit-id',
            ..._diffFlags,
            '--stat',
            '--stat-width=100',
            if (action == GitRevisionAction.revert) '-R',
            target,
            '--',
          ])
        : await _read([
            'diff',
            ..._diffFlags,
            '--stat',
            '--stat-width=100',
            if (action == GitRevisionAction.resume) '--cached',
            'HEAD',
            '--',
          ]);
    return GitRevisionPreview._(state, action, commit, stat.trimRight());
  }

  /// The caller presents this exact preview and explicitly confirms once.
  Future<void> execute(GitRevisionPreview confirmed) async {
    _check();
    if (confirmed.state.root != root) throw GitRevisionError.stale;
    await git.withWriteLock(root, () async {
      _check();
      final action = confirmed.action;
      final state = confirmed.state;
      final sha = state.pending == null ? confirmed.commit.sha : null;
      final current = await preview(state, action, sha: sha);
      if (current.stat != confirmed.stat ||
          current.commit.sha != confirmed.commit.sha ||
          (await inspect())._fingerprint != state._fingerprint) {
        throw GitRevisionError.stale;
      }
      final operation = state.pending ?? action;
      final result = await _run([
        '-c',
        'core.editor=true',
        '-c',
        'sequence.editor=true',
        operation == GitRevisionAction.pick ? 'cherry-pick' : 'revert',
        if (action == GitRevisionAction.resume)
          '--continue'
        else if (action == GitRevisionAction.abort)
          '--abort'
        else ...[
          '--no-edit',
          revisionSha(confirmed.commit.sha),
        ],
      ]);
      if (result.exitCode != 0) throw GitRevisionError.failed;
    });
  }
}
