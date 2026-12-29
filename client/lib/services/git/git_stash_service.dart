import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../../models/git_status.dart';
import 'git_command_runner.dart' show GitCommandResult;
import 'git_service.dart';

enum GitStashAction { save, apply, pop, drop }

enum GitStashProblem implements Exception {
  failed,
  stale,
  conflicts,
  nothingToSave,
  invalidMessage,
  applyFailed,
  appliedWithoutDrop,
}

typedef GitStashEntry = ({int index, String oid, String subject});

class GitStashShelf {
  const GitStashShelf._(this.root, this.gitDir, this.status, this.entries);

  final String root;
  final String gitDir;
  final GitRepoStatus status;
  final List<GitStashEntry> entries;

  int get untracked => status.unstaged
      .where((change) => change.kind == GitChangeKind.untracked)
      .length;
}

/// All arguments, including the selected reflog position, are fixed before
/// showing confirmation. Only the service can construct a write request.
class GitStashPlan {
  const GitStashPlan._(
    this.shelf,
    this.action,
    this.entry,
    this.message,
    this.includeUntracked,
    this._digest,
  );

  final GitStashShelf shelf;
  final GitStashAction action;
  final GitStashEntry? entry;
  final String message;
  final bool includeUntracked;
  final Digest _digest;
}

class GitStashService {
  GitStashService(this._git);

  final GitService _git;
  static final _oid = RegExp(r'^(?:[0-9a-f]{40}|[0-9a-f]{64})$');

  static void _check(bool Function() active) {
    if (!active()) throw GitStashProblem.stale;
  }

  Future<GitCommandResult> _run(String root, List<String> args) async {
    try {
      return await _git.runner.runInDirectory(root, args);
    } catch (_) {
      throw GitStashProblem.failed;
    }
  }

  Future<String> _read(String root, List<String> args) async {
    final result = await _run(root, args);
    if (result.exitCode != 0) throw GitStashProblem.failed;
    return result.stdout;
  }

  Future<GitRepoStatus> _status(String root) async {
    try {
      final status = await _git.status(root);
      if (status.isRepository) return status;
    } catch (_) {
      throw GitStashProblem.failed;
    }
    throw GitStashProblem.stale;
  }

  Future<String> _gitDir(String root) async {
    if (root.trim().isEmpty) throw GitStashProblem.stale;
    final result = await _read(root, [
      'rev-parse',
      '--show-prefix',
      '--absolute-git-dir',
    ]);
    final lines = const LineSplitter().convert(result);
    if (lines.length != 2 || lines.first.isNotEmpty || lines.last.isEmpty) {
      throw GitStashProblem.stale;
    }
    return lines.last;
  }

  Future<List<GitStashEntry>> _entries(String root) async {
    // Reflog order defines stash@{n}. Never use the displayed subject as argv.
    final output = await _read(root, [
      'stash',
      'list',
      '--no-color',
      '--no-show-signature',
      '--format=%H%x00%gs',
      '-z',
    ]);
    if (output.isEmpty) return const [];
    final fields = output.split('\x00');
    if (fields.removeLast().isNotEmpty || fields.length.isOdd) {
      throw GitStashProblem.failed;
    }
    final entries = <GitStashEntry>[];
    for (var i = 0; i < fields.length; i += 2) {
      if (!_oid.hasMatch(fields[i])) throw GitStashProblem.failed;
      entries.add((
        index: entries.length,
        oid: fields[i],
        subject: fields[i + 1],
      ));
    }
    return List.unmodifiable(entries);
  }

  Future<GitStashShelf> load(String root) async => GitStashShelf._(
    root,
    await _gitDir(root),
    await _status(root),
    await _entries(root),
  );

  Future<String> diff(GitStashShelf shelf, GitStashEntry entry) async {
    if (!shelf.entries.contains(entry)) throw GitStashProblem.stale;
    return _read(shelf.root, [
      'stash',
      'show',
      '--patch',
      '--include-untracked',
      '--no-color',
      '--no-ext-diff',
      '--no-textconv',
      entry.oid,
    ]);
  }

  Future<GitStashPlan> prepare(
    GitStashShelf shelf,
    GitStashAction action, {
    GitStashEntry? entry,
    String message = '',
    bool includeUntracked = false,
    required bool Function() active,
  }) async {
    _check(active);
    if (shelf.status.hasConflicts) throw GitStashProblem.conflicts;
    if (action == GitStashAction.save) {
      if (message.contains(RegExp(r'[\x00-\x1f\x7f]')) ||
          message.length > 1024) {
        throw GitStashProblem.invalidMessage;
      }
      if (shelf.status.staged.isEmpty &&
          shelf.status.unstaged.length ==
              (includeUntracked ? 0 : shelf.untracked)) {
        throw GitStashProblem.nothingToSave;
      }
    } else if (entry == null || !shelf.entries.contains(entry)) {
      throw GitStashProblem.stale;
    }
    final digest = await _capture(shelf, active);
    return GitStashPlan._(
      shelf,
      action,
      entry,
      message.trim(),
      includeUntracked,
      digest,
    );
  }

  // Porcelain XY alone cannot distinguish two edits of the same file. Include
  // full staged blob IDs, tracked binary changes and raw untracked blob IDs.
  // hash-object without -w does not create objects. Batch paths for remote Git.
  Future<Digest> _capture(GitStashShelf shelf, bool Function() active) async {
    _check(active);
    final root = shelf.root;
    if (await _gitDir(root) != shelf.gitDir) throw GitStashProblem.stale;
    _check(active);
    final parts = <String>[
      await _read(root, [
        'diff',
        '--cached',
        '--raw',
        '--no-abbrev',
        '--no-renames',
        '-z',
        '--',
      ]),
      await _read(root, [
        'diff',
        '--no-color',
        '--no-ext-diff',
        '--no-textconv',
        '--binary',
        '--full-index',
        '--no-renames',
        '--',
      ]),
    ];
    final batch = <String>[];
    var length = 0;
    Future<void> flush() async {
      if (batch.isEmpty) return;
      _check(active);
      final hashes = await _read(root, [
        'hash-object',
        '--no-filters',
        '--',
        ...batch,
      ]);
      final ids = const LineSplitter().convert(hashes);
      if (ids.length != batch.length || !ids.every(_oid.hasMatch)) {
        throw GitStashProblem.failed;
      }
      parts.addAll(ids);
      batch.clear();
      length = 0;
    }

    for (final change in shelf.status.unstaged) {
      if (change.kind != GitChangeKind.untracked) continue;
      final path = change.path;
      if (path.isEmpty ||
          path.startsWith('/') ||
          path.contains('\uFFFD') ||
          path.split('/').contains('..')) {
        throw GitStashProblem.failed;
      }
      if (length + path.length > 6000) await flush();
      batch.add(path);
      length += path.length + 3;
    }
    await flush();
    final digest = sha256.convert(utf8.encode(parts.join('\x00')));
    _check(active);
    final current = await load(root);
    if (current.gitDir != shelf.gitDir ||
        current.status != shelf.status ||
        !listEquals(current.entries, shelf.entries)) {
      throw GitStashProblem.stale;
    }
    _check(active);
    return digest;
  }

  Future<void> _verifyRef(GitStashShelf shelf, GitStashEntry entry) async {
    final oid = await _read(shelf.root, [
      'rev-parse',
      '--verify',
      'refs/stash@{${entry.index}}',
    ]);
    if (oid.trim() != entry.oid) throw GitStashProblem.stale;
  }

  Future<void> execute(GitStashPlan plan, {required bool Function() active}) {
    final shelf = plan.shelf;
    final root = shelf.root;
    return _git.withWriteLock(root, () async {
      if (await _capture(shelf, active) != plan._digest) {
        throw GitStashProblem.stale;
      }
      if (plan.action == GitStashAction.save) {
        _check(active);
        await _read(root, [
          'stash',
          'push',
          if (plan.includeUntracked) '--include-untracked',
          if (plan.message.isNotEmpty) ...['-m', plan.message],
          '--',
        ]);
        if (listEquals(await _entries(root), shelf.entries)) {
          throw GitStashProblem.nothingToSave;
        }
        return;
      }
      final entry = plan.entry!;
      await _verifyRef(shelf, entry);
      _check(active);
      if (plan.action == GitStashAction.drop) {
        await _read(root, ['stash', 'drop', 'stash@{${entry.index}}']);
        return;
      }

      // Apply the immutable commit. A conflict, external push or lost owner
      // must never allow the second half of a pop to drop another entry.
      try {
        await _read(root, ['stash', 'apply', entry.oid]);
      } catch (_) {
        throw GitStashProblem.applyFailed;
      }
      if (plan.action == GitStashAction.apply) return;
      try {
        _check(active);
        final after = await load(root);
        if (after.status.hasConflicts ||
            after.gitDir != shelf.gitDir ||
            after.status.headOid != shelf.status.headOid ||
            after.status.branch != shelf.status.branch ||
            !listEquals(after.entries, shelf.entries)) {
          throw GitStashProblem.appliedWithoutDrop;
        }
        await _verifyRef(shelf, entry);
        _check(active);
        await _read(root, ['stash', 'drop', 'stash@{${entry.index}}']);
      } catch (_) {
        throw GitStashProblem.appliedWithoutDrop;
      }
    });
  }
}
