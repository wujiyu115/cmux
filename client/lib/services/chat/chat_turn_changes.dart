import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../models/git_status.dart';
import '../git/git_service.dart';
import '../storage/runtime_context.dart';

/// Reads git state for one runtime target. Injected so tests never spawn git
/// and so a slow/offline SSH host fails inside the caller's timeout.
abstract interface class GitTurnChangesLoader {
  /// Work tree root containing [directory], or null outside a repository.
  Future<String?> repoRoot(String directory);

  /// `git status --porcelain=v2 --branch --untracked-files=all -z` output for
  /// [root]. Throws when git is unavailable or the host is unreachable.
  Future<String> statusPorcelain(String root);
}

/// Default loader on top of the existing [GitCommandRunner] implementations
/// (local process, WSL, SSH). One `status` call per refresh — the root probe
/// is cached by [ChatTurnChangesHub].
class CommandGitTurnChangesLoader implements GitTurnChangesLoader {
  CommandGitTurnChangesLoader(this.runner);

  factory CommandGitTurnChangesLoader.forContext(RuntimeContext ctx) =>
      CommandGitTurnChangesLoader(gitCommandRunnerForContext(ctx));

  final GitCommandRunner runner;

  @override
  Future<String?> repoRoot(String directory) async {
    final result = await runner.runInDirectory(directory, [
      'rev-parse',
      '--show-toplevel',
    ]);
    if (result.exitCode != 0) return null;
    final root = result.stdout.trim();
    return root.isEmpty ? null : root;
  }

  @override
  Future<String> statusPorcelain(String root) async {
    final result = await runner.runInDirectory(root, [
      'status',
      '--porcelain=v2',
      '--branch',
      '--untracked-files=all',
      // Only the superproject's view of a submodule matters here (its gitlink
      // moved). `dirty` still reports a moved commit but stops git from
      // walking every submodule work tree, which is the expensive part of
      // `status` in repos with vendored submodules.
      '--ignore-submodules=dirty',
      '-z',
    ]);
    if (result.exitCode != 0) {
      final err = result.stderr.trim();
      throw GitException(err.isEmpty ? 'git status failed' : err);
    }
    return result.stdout;
  }
}

ChatTurnWorktreeSnapshot _parseLargeStatus(
  (String, String, String, int) args,
) => parseGitPorcelainV2(args.$1, args.$2, args.$3, maxEntries: args.$4);

/// One path that git reports inside a work tree, with the index (staged) and
/// worktree (unstaged) areas merged so a partially staged file is one row.
@immutable
class ChatTurnChangeEntry {
  const ChatTurnChangeEntry({
    required this.path,
    required this.kind,
    required this.staged,
    required this.unstaged,
    this.originalPath,
    this.submodule = false,
    this.directory = false,
  });

  /// Path relative to the work tree root.
  final String path;
  final String? originalPath;

  /// Worktree kind when [unstaged], otherwise the index kind.
  final GitChangeKind kind;

  /// Present in the index (staged area).
  final bool staged;

  /// Present in the worktree (unstaged area).
  final bool unstaged;

  /// A gitlink entry. Its own work tree is not walked: the parent repo only
  /// reports that the submodule moved or is dirty.
  final bool submodule;

  /// Untracked nested repository or directory (git reports it as `dir/`).
  final bool directory;

  String get badge => switch (kind) {
    GitChangeKind.modified => 'M',
    GitChangeKind.added => 'A',
    GitChangeKind.deleted => 'D',
    GitChangeKind.renamed => 'R',
    GitChangeKind.untracked => '?',
    GitChangeKind.conflicted => 'U',
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatTurnChangeEntry &&
          other.path == path &&
          other.originalPath == originalPath &&
          other.kind == kind &&
          other.staged == staged &&
          other.unstaged == unstaged &&
          other.submodule == submodule &&
          other.directory == directory;

  @override
  int get hashCode => Object.hash(
    path,
    originalPath,
    kind,
    staged,
    unstaged,
    submodule,
    directory,
  );
}

/// What one work tree looked like when git answered.
@immutable
class ChatTurnWorktreeSnapshot {
  const ChatTurnWorktreeSnapshot({
    required this.targetId,
    required this.root,
    required this.entries,
    required this.total,
    this.branch,
  });

  final String targetId;

  /// Work tree root (a linked `git worktree` has its own root, so two
  /// worktrees of the same repo never share entries).
  final String root;
  final String? branch;

  /// Newest first is not required; sorted by path for stable diffs.
  final List<ChatTurnChangeEntry> entries;

  /// Entry count before truncation.
  final int total;

  /// True when git reported more entries than [_maxEntries] allowed, so
  /// [entries] is only a prefix of the real change list.
  bool get truncated => entries.length < total;

  int get stagedCount => _count((e) => e.staged);
  int get unstagedCount => _count((e) => e.unstaged);
  int get untrackedCount =>
      _count((e) => e.kind == GitChangeKind.untracked && !e.submodule);
  int get submoduleCount => _count((e) => e.submodule);

  int _count(bool Function(ChatTurnChangeEntry e) test) =>
      entries.where(test).length;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatTurnWorktreeSnapshot &&
          other.targetId == targetId &&
          other.root == root &&
          other.branch == branch &&
          other.total == total &&
          listEquals(other.entries, entries);

  @override
  int get hashCode =>
      Object.hash(targetId, root, branch, total, Object.hashAll(entries));
}

/// Parses `git status --porcelain=v2 --branch --untracked-files=all` output,
/// accepting both NUL-terminated (`-z`) and newline formats.
///
/// Handles: untracked files and untracked directories (nested repos),
/// submodules (kept as one gitlink row, never walked), renames (path +
/// original path) and partial staging (one entry carrying both flags).
ChatTurnWorktreeSnapshot parseGitPorcelainV2(
  String targetId,
  String root,
  String output, {
  int maxEntries = 200,
}) {
  // `-z` separates *every* field with NUL, so a path may contain a newline.
  // The newline format is the fallback (and is what older/synthetic fixtures
  // use); it quotes odd paths and puts a rename's source after a tab.
  final nulTerminated = output.contains('\u0000');
  final records = nulTerminated
      ? output.split('\u0000').where((r) => r.isNotEmpty).toList()
      : const LineSplitter().convert(output);
  String? branch;
  final byPath = <String, ChatTurnChangeEntry>{};
  void upsert(ChatTurnChangeEntry entry) {
    final previous = byPath[entry.path];
    byPath[entry.path] = previous == null
        ? entry
        : _mergeEntry(previous, entry);
  }

  String readPath(String raw) => nulTerminated ? raw : _unquotePath(raw);

  for (var i = 0; i < records.length; i++) {
    final line = records[i];
    if (line.isEmpty) continue;
    if (line.startsWith('# ')) {
      final header = line.substring(2);
      if (header.startsWith('branch.head ')) {
        final value = header.substring('branch.head '.length).trim();
        branch = value == '(detached)' ? null : value;
      }
      continue;
    }
    final type = line[0];
    if (type == '?') {
      // "? <path>" — `--untracked-files=all` lists files, except nested
      // repositories and unreadable directories which keep a trailing slash.
      final rawPath = readPath(line.substring(2));
      final isDirectory = rawPath.endsWith('/');
      upsert(
        ChatTurnChangeEntry(
          path: isDirectory
              ? rawPath.substring(0, rawPath.length - 1)
              : rawPath,
          kind: GitChangeKind.untracked,
          staged: false,
          unstaged: true,
          directory: isDirectory,
        ),
      );
    } else if (type == 'u') {
      // "u <XY> <sub> <m1> <m2> <m3> <mW> <h1> <h2> <h3> <path>"
      final parts = line.split(' ');
      if (parts.length < 11) continue;
      upsert(
        ChatTurnChangeEntry(
          path: readPath(parts.sublist(10).join(' ')),
          kind: GitChangeKind.conflicted,
          staged: false,
          unstaged: true,
          submodule: parts[2].startsWith('S'),
        ),
      );
    } else if (type == '1' || type == '2') {
      final parts = line.split(' ');
      // "1 <XY> <sub> <mH> <mI> <mW> <hH> <hI> <path>"
      // "2 <XY> <sub> <mH> <mI> <mW> <hH> <hI> <X><score> <path><sep><orig>"
      final fieldCount = type == '1' ? 8 : 9;
      if (parts.length < fieldCount + 1) continue;
      final xy = parts[1];
      final submodule = parts[2].startsWith('S');
      String path;
      String? originalPath;
      if (type == '1') {
        path = readPath(parts.sublist(fieldCount).join(' '));
      } else {
        final tail = parts.sublist(fieldCount).join(' ');
        // In `-z` output a path may contain a tab, and the rename source is
        // its own NUL-terminated record. The newline format instead separates
        // `<path>\t<orig>` with a tab and never spills into the next record.
        final tab = nulTerminated ? -1 : tail.indexOf('\t');
        if (tab >= 0) {
          path = readPath(tail.substring(0, tab));
          originalPath = readPath(tail.substring(tab + 1));
        } else {
          path = readPath(tail);
          if (nulTerminated && i + 1 < records.length) {
            originalPath = readPath(records[++i]);
          }
        }
      }
      final x = xy[0];
      final y = xy[1];
      if (x != '.') {
        upsert(
          ChatTurnChangeEntry(
            path: path,
            originalPath: originalPath,
            kind: _kindFromCode(x),
            staged: true,
            unstaged: false,
            submodule: submodule,
          ),
        );
      }
      if (y != '.') {
        upsert(
          ChatTurnChangeEntry(
            path: path,
            originalPath: originalPath,
            kind: _kindFromCode(y),
            staged: false,
            unstaged: true,
            submodule: submodule,
          ),
        );
      }
    }
  }

  final all = byPath.values.toList()..sort((a, b) => a.path.compareTo(b.path));
  final entries = all.length > maxEntries ? all.sublist(0, maxEntries) : all;
  return ChatTurnWorktreeSnapshot(
    targetId: targetId,
    root: root,
    branch: branch,
    entries: List.unmodifiable(entries),
    total: all.length,
  );
}

/// Undoes git's C-style quoting of the newline format (`"a\tb"`). `-z` output
/// is never quoted, so this only runs for the fallback format.
const Map<String, String> _cEscapes = {
  'a': '\u0007',
  'b': '\b',
  'f': '\f',
  'n': '\n',
  'r': '\r',
  't': '\t',
  'v': '\v',
  r'\': r'\',
  '"': '"',
};

bool _isOctal(int unit) => unit >= 0x30 && unit <= 0x37;

String _unquotePath(String raw) {
  if (raw.length < 2 || !raw.startsWith('"') || !raw.endsWith('"')) return raw;
  final body = raw.substring(1, raw.length - 1);
  final buffer = StringBuffer();
  for (var i = 0; i < body.length; i++) {
    final char = body[i];
    if (char != r'\' || i + 1 >= body.length) {
      buffer.write(char);
      continue;
    }
    final next = body[++i];
    final escaped = _cEscapes[next];
    if (escaped != null) {
      buffer.write(escaped);
      continue;
    }
    // Octal escape (\nnn) encodes one UTF-8 byte.
    if (_isOctal(next.codeUnitAt(0))) {
      var digits = next;
      while (digits.length < 3 &&
          i + 1 < body.length &&
          _isOctal(body.codeUnitAt(i + 1))) {
        digits += body[++i];
      }
      final byte = int.tryParse(digits, radix: 8);
      if (byte != null) {
        buffer.write(utf8.decode([byte], allowMalformed: true));
        continue;
      }
    }
    buffer.write(next);
  }
  return buffer.toString();
}

/// Merges the index row and the worktree row of the same path.
ChatTurnChangeEntry _mergeEntry(ChatTurnChangeEntry a, ChatTurnChangeEntry b) {
  final staged = a.staged || b.staged;
  final unstaged = a.unstaged || b.unstaged;
  // Prefer the worktree side for the badge (what the file looks like now).
  final primary = b.unstaged ? b : (a.unstaged ? a : b);
  return ChatTurnChangeEntry(
    path: a.path,
    originalPath: b.originalPath ?? a.originalPath,
    kind: primary.kind,
    staged: staged,
    unstaged: unstaged,
    submodule: a.submodule || b.submodule,
    directory: a.directory || b.directory,
  );
}

GitChangeKind _kindFromCode(String code) => switch (code) {
  'A' => GitChangeKind.added,
  'D' => GitChangeKind.deleted,
  'R' => GitChangeKind.renamed,
  'C' => GitChangeKind.renamed,
  'U' => GitChangeKind.conflicted,
  _ => GitChangeKind.modified,
};

/// Coalesces working-tree status requests across panes and turns.
///
/// Requests are keyed by runtime target + repository root, so a local repo, an
/// SSH host and a linked worktree never share state. At most one `git status`
/// per work tree is in flight; a duplicate request joins it, and a forced
/// refresh while one is running queues exactly one trailing run.
///
/// Everything the hub remembers is bounded: roots, snapshots and per-work-tree
/// slots are LRU-evicted, a failed/timed-out probe is never cached so the next
/// call retries, and a run that hangs past [statusTimeout] stops blocking
/// later requests instead of wedging the slot forever.
class ChatTurnChangesHub {
  ChatTurnChangesHub({
    this.maxEntries = 200,
    this.cacheTtl = const Duration(seconds: 2),
    this.rootTimeout = const Duration(seconds: 15),
    this.statusTimeout = const Duration(seconds: 60),
    this.maxCachedRoots = 64,
    this.maxCachedSnapshots = 32,
    this.maxSlots = 32,
    DateTime Function()? clock,
  }) : assert(maxCachedRoots >= 0),
       assert(maxCachedSnapshots >= 0),
       assert(maxSlots >= 0),
       _clock = clock ?? DateTime.now;

  /// Shared instance for the desktop workbench. The loader (and therefore the
  /// runtime target's transport) is supplied per call, so one hub can serve
  /// local, WSL and SSH panes.
  static final ChatTurnChangesHub shared = ChatTurnChangesHub();

  final int maxEntries;

  /// How long a completed snapshot may be reused by a non-forced [load]. Keeps
  /// several panes/turns from each spawning a `git status` for the same work
  /// tree. `Duration.zero` disables reuse.
  final Duration cacheTtl;

  /// Deadline for a root probe. On timeout the probe is forgotten and the
  /// error surfaces, so a hung host can be retried.
  final Duration rootTimeout;

  /// Deadline after which an unfinished `status` run no longer blocks the
  /// work tree: later requests start their own run instead of queueing behind
  /// it. The slow run still delivers its result when it lands.
  final Duration statusTimeout;

  final int maxCachedRoots;
  final int maxCachedSnapshots;
  final int maxSlots;
  final DateTime Function() _clock;

  final Map<String, Future<String?>> _roots = {};
  final Map<String, _Slot> _slots = {};
  final Map<String, _CachedSnapshot> _cached = {};
  final Map<String, Map<String, _TurnMark>> _slotTurns = {};
  final Map<String, _PendingTurn> _pendingTurns = {};
  int _runSeq = 0;

  /// Drops every cached root, in-flight request, snapshot and turn mark.
  void debugReset() {
    _roots.clear();
    _slots.clear();
    _cached.clear();
    _slotTurns.clear();
    _pendingTurns.clear();
  }

  /// Last successful snapshot for the work tree containing [directory].
  Future<ChatTurnWorktreeSnapshot?> lastGood({
    required String targetId,
    required String directory,
    required GitTurnChangesLoader loader,
  }) async {
    final root = await _root(targetId, directory, loader);
    if (root == null) return null;
    return _cached[_slotKey(targetId, root)]?.snapshot;
  }

  /// Current status for the work tree containing [directory].
  ///
  /// [fresh] asks for a run that starts after the current one finishes; a plain
  /// call joins whatever is already in flight, and reuses a snapshot younger
  /// than [cacheTtl].
  Future<ChatTurnWorktreeSnapshot?> load({
    required String targetId,
    required String directory,
    required GitTurnChangesLoader loader,
    bool fresh = false,
  }) async {
    final root = await _root(targetId, directory, loader);
    if (root == null) return null;
    final key = _slotKey(targetId, root);
    final slot = _slot(key);
    return _request(slot, key, targetId, root, loader, fresh: fresh);
  }

  /// Registers [turnId] as running against the work tree of [directory].
  ///
  /// A turn that shares its window with another turn on the same work tree is
  /// marked as overlapping for its whole lifetime, so neither turn can claim
  /// the delta as its own after the other one has already finished.
  void enterTurn({
    required String targetId,
    required String directory,
    required GitTurnChangesLoader loader,
    required String turnId,
  }) {
    final pending = _PendingTurn();
    _pendingTurns[turnId] = pending;
    Future<void> settling;
    try {
      settling = _root(targetId, directory, loader)
          .then((root) {
            if (pending.cancelled || root == null) return;
            _registerTurn(_slotKey(targetId, root), turnId);
          })
          .catchError((Object _) {});
    } on Object {
      settling = Future<void>.value();
    }
    pending.settled = settling;
    unawaited(
      settling.whenComplete(() {
        if (identical(_pendingTurns[turnId], pending)) {
          _pendingTurns.remove(turnId);
        }
      }),
    );
  }

  /// Unregisters [turnId] and reports whether it overlapped another turn on
  /// the same work tree at any point while it ran.
  ///
  /// Unknown turns answer `true`: without a record the hub cannot prove the
  /// window was exclusive, and claiming a turn scope needs proof.
  Future<bool> leaveTurn({
    required String targetId,
    required String directory,
    required GitTurnChangesLoader loader,
    required String turnId,
  }) async {
    final pending = _pendingTurns[turnId];
    final settling = pending?.settled;
    if (settling != null) {
      try {
        await settling.timeout(rootTimeout);
      } on Object {
        // An unresolved registration is handled by the lookup below.
      }
    }
    final root = await _root(targetId, directory, loader);
    if (root == null) return false;
    final key = _slotKey(targetId, root);
    final marks = _slotTurns[key];
    if (marks == null) return true;
    final mark = marks.remove(turnId);
    if (marks.isEmpty) _slotTurns.remove(key);
    if (mark == null) return true;
    return mark.overlapped;
  }

  /// Drops every trace of [turnId] without resolving its work tree. Used by a
  /// pane that is disposed or retargeted mid-turn, so a dead pane can not keep
  /// the work tree permanently marked as concurrent.
  void forgetTurn(String turnId) {
    final pending = _pendingTurns.remove(turnId);
    if (pending != null) pending.cancelled = true;
    if (_slotTurns.isEmpty) return;
    for (final key in _slotTurns.keys.toList()) {
      final marks = _slotTurns[key];
      if (marks == null) continue;
      marks.remove(turnId);
      if (marks.isEmpty) _slotTurns.remove(key);
    }
  }

  Future<String?> _root(
    String targetId,
    String directory,
    GitTurnChangesLoader loader,
  ) {
    final key = '$targetId\u0000$directory';
    final cached = _roots.remove(key);
    if (cached != null) {
      _roots[key] = cached; // LRU touch: this directory is still in use.
      return cached;
    }
    Future<String?>? self;
    var forgetRequested = false;
    void forget() {
      if (self == null) {
        forgetRequested = true;
        return;
      }
      // A non-repository answer and a failed/timed-out probe are never cached:
      // a later refresh may find git, or the host may be reachable again.
      if (identical(_roots[key], self)) _roots.remove(key);
    }

    final future = () async {
      try {
        final root = await loader.repoRoot(directory).timeout(rootTimeout);
        if (root == null) forget();
        return root;
      } on Object {
        forget();
        rethrow;
      }
    }();
    self = future;
    if (!forgetRequested) {
      _roots[key] = future;
      while (_roots.length > maxCachedRoots) {
        _roots.remove(_roots.keys.first);
      }
    }
    return future;
  }

  _Slot _slot(String key) {
    final existing = _slots.remove(key);
    if (existing != null) {
      _slots[key] = existing; // LRU touch.
      return existing;
    }
    final slot = _Slot();
    _slots[key] = slot;
    while (_slots.length > maxSlots) {
      String? victim;
      for (final entry in _slots.entries) {
        if (entry.value.isIdle) {
          victim = entry.key;
          break;
        }
      }
      // Busy slots are never dropped: they own in-flight bookkeeping.
      if (victim == null || victim == key) break;
      _slots.remove(victim);
    }
    return slot;
  }

  static String _slotKey(String targetId, String root) =>
      '$targetId\u0000$root';

  Future<ChatTurnWorktreeSnapshot?> _request(
    _Slot slot,
    String key,
    String targetId,
    String root,
    GitTurnChangesLoader loader, {
    required bool fresh,
  }) {
    final running = slot.running;
    if (running != null) {
      if (!fresh) return running;
      return slot.queued ??
          _queueTrailing(
            slot,
            running,
            () => _run(key, targetId, root, loader),
          );
    }
    if (!fresh) {
      final cached = _cached[key];
      if (cached != null) {
        final age = _clock().difference(cached.at);
        if (!age.isNegative && age < cacheTtl) {
          return Future<ChatTurnWorktreeSnapshot?>.value(cached.snapshot);
        }
      }
    }
    return _start(slot, key, targetId, root, loader);
  }

  Future<ChatTurnWorktreeSnapshot?> _start(
    _Slot slot,
    String key,
    String targetId,
    String root,
    GitTurnChangesLoader loader,
  ) {
    final future = _run(key, targetId, root, loader);
    slot.running = future;
    _track(slot, future);
    return future;
  }

  Future<ChatTurnWorktreeSnapshot?> _queueTrailing(
    _Slot slot,
    Future<ChatTurnWorktreeSnapshot?> previous,
    Future<ChatTurnWorktreeSnapshot?> Function() run,
  ) {
    final future = previous
        .then<void>((_) {}, onError: (Object _) {})
        // A hung predecessor must not hold the trailing run forever.
        .timeout(statusTimeout, onTimeout: () {})
        .then((_) => run());
    slot.queued = future;
    slot.running = future;
    _track(slot, future);
    return future;
  }

  /// Clears the slot pointer once [future] settles *or* once its deadline
  /// passes, and swallows the error so a caller that gave up (timeout) never
  /// produces an uncaught async error.
  void _track(_Slot slot, Future<ChatTurnWorktreeSnapshot?> future) {
    unawaited(
      future
          .then<void>((_) {}, onError: (Object _) {})
          .timeout(statusTimeout, onTimeout: () {})
          .whenComplete(() {
            if (identical(slot.running, future)) slot.running = null;
            if (identical(slot.queued, future)) slot.queued = null;
          }),
    );
  }

  Future<ChatTurnWorktreeSnapshot?> _run(
    String key,
    String targetId,
    String root,
    GitTurnChangesLoader loader,
  ) async {
    final seq = ++_runSeq;
    final raw = await loader.statusPorcelain(root);
    // Sorting and splitting a large porcelain stream can consume a whole
    // frame. Send plain values only, never the runtime context or hub.
    final snapshot = raw.length < 65536
        ? parseGitPorcelainV2(targetId, root, raw, maxEntries: maxEntries)
        : await compute(_parseLargeStatus, (
            targetId,
            root,
            raw,
            maxEntries,
          ), debugLabel: 'Chat Git status');
    // A run that finishes after a newer one (an abandoned slow host) must not
    // overwrite the fresher answer. The snapshot map is LRU-bounded, so a hub
    // that visits many work trees never grows without limit.
    final previous = _cached[key];
    if (previous == null || seq > previous.seq) {
      _cached.remove(key);
      _cached[key] = _CachedSnapshot(snapshot, _clock(), seq);
      while (_cached.length > maxCachedSnapshots) {
        _cached.remove(_cached.keys.first);
      }
    }
    return snapshot;
  }

  void _registerTurn(String key, String turnId) {
    final marks = _slotTurns.putIfAbsent(key, () => <String, _TurnMark>{});
    if (marks.containsKey(turnId)) return;
    if (marks.isNotEmpty) {
      // Two turns on one work tree: from now on neither delta is exclusive.
      for (final mark in marks.values) {
        mark.overlapped = true;
      }
      marks[turnId] = _TurnMark(overlapped: true);
    } else {
      marks[turnId] = _TurnMark(overlapped: false);
    }
  }

  /// Wall-clock time of the newest successful refresh, for tests/diagnostics.
  DateTime get now => _clock();

  @visibleForTesting
  int get debugCachedRootCount => _roots.length;

  @visibleForTesting
  int get debugCachedSnapshotCount => _cached.length;

  @visibleForTesting
  int get debugSlotCount => _slots.length;

  @visibleForTesting
  int get debugTurnCount => _slotTurns.values.fold(
    _pendingTurns.length,
    (sum, marks) => sum + marks.length,
  );
}

class _Slot {
  Future<ChatTurnWorktreeSnapshot?>? running;
  Future<ChatTurnWorktreeSnapshot?>? queued;

  bool get isIdle => running == null && queued == null;
}

class _CachedSnapshot {
  _CachedSnapshot(this.snapshot, this.at, this.seq);

  final ChatTurnWorktreeSnapshot snapshot;
  final DateTime at;
  final int seq;
}

/// Whether a turn's window overlapped another turn on the same work tree.
class _TurnMark {
  _TurnMark({required this.overlapped});

  bool overlapped;
}

class _PendingTurn {
  Future<void>? settled;
  bool cancelled = false;
}
