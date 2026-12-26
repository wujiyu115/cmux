import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/git_status.dart';
import 'chat_transcript_row.dart';
import 'chat_turn_changes.dart';

/// What the shown entries can prove.
enum ChatTurnChangesScope {
  /// Nothing to show (no repo, or no change).
  none,

  /// Compared against a baseline captured when this turn started, with no
  /// other tracked turn on the same work tree: the delta is this turn's.
  turn,

  /// Only "these files differ in the work tree" — another parallel task may
  /// have changed them, so the UI must not call them this turn's changes.
  worktree,
}

enum ChatTurnChangesPhase { idle, checking, ready, failed }

/// Immutable UI state of one pane's turn-changes strip.
@immutable
class ChatTurnChangesState {
  const ChatTurnChangesState({
    this.phase = ChatTurnChangesPhase.idle,
    this.scope = ChatTurnChangesScope.none,
    this.entries = const [],
    this.total = 0,
    this.branch,
    this.slow = false,
    this.error,
    this.revision = 0,
  });

  final ChatTurnChangesPhase phase;
  final ChatTurnChangesScope scope;
  final List<ChatTurnChangeEntry> entries;

  /// Entry count before truncation.
  final int total;
  final String? branch;

  /// A refresh passed its timeout; [entries] are the last good ones and the
  /// slow request is still running.
  final bool slow;
  final String? error;

  /// Bumped on every applied refresh so the UI does not rebuild for equal data.
  final int revision;

  bool get truncated => entries.length < total;
  int get stagedCount => entries.where((e) => e.staged).length;
  int get unstagedCount => entries.where((e) => e.unstaged).length;
  int get untrackedCount => entries
      .where((e) => e.kind == GitChangeKind.untracked && !e.submodule)
      .length;
  int get submoduleCount => entries.where((e) => e.submodule).length;

  bool get hasChanges =>
      scope != ChatTurnChangesScope.none && entries.isNotEmpty;

  ChatTurnChangesState copyWith({
    ChatTurnChangesPhase? phase,
    ChatTurnChangesScope? scope,
    List<ChatTurnChangeEntry>? entries,
    int? total,
    String? branch,
    bool clearBranch = false,
    bool? slow,
    String? error,
    bool clearError = false,
    int? revision,
  }) => ChatTurnChangesState(
    phase: phase ?? this.phase,
    scope: scope ?? this.scope,
    entries: entries ?? this.entries,
    total: total ?? this.total,
    branch: clearBranch ? null : branch ?? this.branch,
    slow: slow ?? this.slow,
    error: clearError ? null : error ?? this.error,
    revision: revision ?? this.revision,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatTurnChangesState &&
          other.phase == phase &&
          other.scope == scope &&
          other.total == total &&
          other.branch == branch &&
          other.slow == slow &&
          other.error == error &&
          other.revision == revision &&
          listEquals(other.entries, entries);

  @override
  int get hashCode => Object.hash(
    phase,
    scope,
    total,
    branch,
    slow,
    error,
    revision,
    Object.hashAll(entries),
  );
}

/// Tracks the working tree of one pane across turns.
///
/// Every method returns immediately: git runs on the [ChatTurnChangesHub],
/// never on the terminal path. A turn start captures a baseline in the
/// background; a turn end compares against it. Without a usable baseline, or
/// when another turn shared the work tree with this one, the result is only
/// [ChatTurnChangesScope.worktree].
class ChatTurnChangesController {
  ChatTurnChangesController({
    ChatTurnChangesHub? hub,
    required String targetId,
    required String directory,
    GitTurnChangesLoader? loader,
    this.timeout = const Duration(seconds: 20),
  }) : _hub = hub ?? ChatTurnChangesHub.shared,
       _targetId = targetId,
       _directory = directory,
       _loader = loader {
    _state = ValueNotifier(const ChatTurnChangesState());
  }

  final ChatTurnChangesHub _hub;
  final Duration timeout;
  String _targetId;
  String _directory;

  /// Null until the pane's runtime context resolved (see [retarget]). Without
  /// a loader the controller stays idle instead of guessing a transport.
  GitTurnChangesLoader? _loader;
  late final ValueNotifier<ChatTurnChangesState> _state;

  ValueListenable<ChatTurnChangesState> get state => _state;

  String? _sessionId;
  bool _turnActive = false;
  String? _turnId;
  int _turnSeq = 0;
  int _epoch = 0;

  /// Bumped whenever the captured baseline stops being trustworthy (a new
  /// turn, a session switch, a retarget, a turn end). An in-flight baseline
  /// read whose generation is stale is dropped instead of being applied.
  int _baselineGen = 0;
  ChatTurnWorktreeSnapshot? _baseline;
  bool _baselineResolved = false;
  bool _disposed = false;

  String get targetId => _targetId;
  String get directory => _directory;
  bool get turnActive => _turnActive;
  bool get isReady => _loader != null;

  /// Points the controller at another work tree (pane cwd or runtime changed)
  /// and drops the baseline taken from the previous one.
  void retarget({
    String? targetId,
    String? directory,
    GitTurnChangesLoader? loader,
  }) {
    final nextTarget = targetId ?? _targetId;
    final nextDirectory = directory ?? _directory;
    final nextLoader = loader ?? _loader;
    if (nextTarget == _targetId &&
        nextDirectory == _directory &&
        identical(nextLoader, _loader)) {
      return;
    }
    _releaseTurn();
    _targetId = nextTarget;
    _directory = nextDirectory;
    _loader = nextLoader;
    _dropBaseline();
    _turnActive = false;
    _epoch++;
    _emit(const ChatTurnChangesState());
  }

  /// Turn boundary driver for a transcript. Idempotent: repeated idle/busy
  /// notifications never schedule extra git work.
  void handleTranscript(ChatTranscriptSnapshot snapshot) {
    if (_disposed) return;
    if (snapshot.sessionId != _sessionId) {
      _sessionId = snapshot.sessionId;
      // A different CLI session may be a different conversation; its baseline
      // belongs to someone else's work tree state.
      _dropBaseline();
    }
    if (snapshot.busy) {
      beginTurn();
    } else if (_turnActive) {
      unawaited(endTurn());
    }
  }

  /// A prompt was handed to the agent. Safe to call repeatedly.
  void beginTurn() {
    if (_disposed || _turnActive) return;
    _turnActive = true;
    _dropBaseline();
    _turnId = null;
    _epoch++;
    final state = _state.value;
    if (state.phase != ChatTurnChangesPhase.idle ||
        state.hasChanges ||
        state.slow) {
      // A new turn invalidates the previous summary: showing it while the
      // agent works would attribute last turn's files to this one.
      _emit(
        state.copyWith(
          phase: ChatTurnChangesPhase.idle,
          scope: ChatTurnChangesScope.none,
          entries: const [],
          total: 0,
          clearBranch: true,
          slow: false,
          clearError: true,
        ),
      );
    }
    final loader = _loader;
    if (loader == null) return; // No runtime context yet: stay idle.
    final turnId = '${identityHashCode(this)}#${++_turnSeq}';
    _turnId = turnId;
    _hub.enterTurn(
      targetId: _targetId,
      directory: _directory,
      loader: loader,
      turnId: turnId,
    );
    unawaited(_captureBaseline(turnId, loader));
  }

  Future<void> _captureBaseline(
    String turnId,
    GitTurnChangesLoader loader,
  ) async {
    final generation = _baselineGen;
    final targetId = _targetId;
    final directory = _directory;
    bool stale() =>
        _disposed || _turnId != turnId || _baselineGen != generation;
    try {
      final snapshot = await _hub
          .load(targetId: targetId, directory: directory, loader: loader)
          .timeout(timeout);
      if (stale()) return;
      _baseline = snapshot;
      _baselineResolved = true;
    } on Object {
      // No usable baseline (timeout, offline host, not a repository): the turn
      // end can only report a work-tree change. Resolved so the end does not
      // wait for a read that will never be applied.
      if (stale()) return;
      _baseline = null;
      _baselineResolved = true;
    }
  }

  /// The turn finished. Compares the work tree against the turn baseline.
  Future<void> endTurn() async {
    if (_disposed || !_turnActive) return;
    _turnActive = false;
    final turnId = _turnId;
    _turnId = null;
    final epoch = ++_epoch;
    final targetId = _targetId;
    final directory = _directory;
    final loader = _loader;
    final baselineUsable = _baselineResolved && _baseline != null;
    final baseline = baselineUsable ? _baseline : null;
    _dropBaseline();
    if (loader == null || turnId == null) return;
    _emit(
      _state.value.copyWith(
        phase: _state.value.entries.isEmpty
            ? ChatTurnChangesPhase.checking
            : _state.value.phase,
        slow: false,
        clearError: true,
      ),
    );
    var overlapped = true; // Unknown concurrency: never claim the turn scope.
    try {
      overlapped = await _hub
          .leaveTurn(
            targetId: targetId,
            directory: directory,
            loader: loader,
            turnId: turnId,
          )
          .timeout(timeout);
    } on TimeoutException {
      // The slow host never confirmed the turn boundary: give up the claim
      // instead of leaving the work tree marked as concurrent forever.
      _hub.forgetTurn(turnId);
      overlapped = true;
    } on Object {
      overlapped = true;
    }
    if (_disposed || epoch != _epoch) return;
    final turnScoped = !overlapped && baselineUsable;
    final Future<ChatTurnWorktreeSnapshot?> request;
    try {
      request = _hub.load(
        targetId: targetId,
        directory: directory,
        loader: loader,
        fresh: true,
      );
    } on Object catch (error) {
      _fail(epoch, error);
      return;
    }
    try {
      final snapshot = await request.timeout(timeout);
      _apply(epoch, snapshot, baseline, turnScoped);
    } on TimeoutException {
      _markSlow(epoch);
      unawaited(
        request.then(
          (snapshot) => _apply(epoch, snapshot, baseline, turnScoped),
          onError: (Object error) => _fail(epoch, error),
        ),
      );
    } on Object catch (error) {
      _fail(epoch, error);
    }
  }

  /// Manual refresh outside a turn: reports work-tree scope, never a turn.
  Future<void> refresh() async {
    if (_disposed) return;
    final epoch = ++_epoch;
    final targetId = _targetId;
    final directory = _directory;
    final loader = _loader;
    if (loader == null) return;
    if (_state.value.entries.isEmpty) {
      _emit(
        _state.value.copyWith(
          phase: ChatTurnChangesPhase.checking,
          slow: false,
          clearError: true,
        ),
      );
    }
    final Future<ChatTurnWorktreeSnapshot?> request;
    try {
      request = _hub.load(
        targetId: targetId,
        directory: directory,
        loader: loader,
        fresh: true,
      );
    } on Object catch (error) {
      _fail(epoch, error);
      return;
    }
    try {
      final snapshot = await request.timeout(timeout);
      _apply(epoch, snapshot, null, false);
    } on TimeoutException {
      _markSlow(epoch);
      unawaited(
        request.then(
          (snapshot) => _apply(epoch, snapshot, null, false),
          onError: (Object error) => _fail(epoch, error),
        ),
      );
    } on Object catch (error) {
      _fail(epoch, error);
    }
  }

  void _apply(
    int epoch,
    ChatTurnWorktreeSnapshot? snapshot,
    ChatTurnWorktreeSnapshot? baseline,
    bool turnScoped,
  ) {
    if (_disposed || epoch != _epoch) return;
    if (snapshot == null) {
      // Outside a repository (or the host answered "not a repo").
      _emit(
        _state.value.copyWith(
          phase: ChatTurnChangesPhase.ready,
          scope: ChatTurnChangesScope.none,
          entries: const [],
          total: 0,
          clearBranch: true,
          slow: false,
          clearError: true,
          revision: _state.value.revision + 1,
        ),
      );
      return;
    }
    final List<ChatTurnChangeEntry> entries;
    final ChatTurnChangesScope scope;
    // The delta is only meaningful when both reads describe the same work tree
    // and neither was truncated by the entry cap.
    var comparable = false;
    final base = baseline;
    if (turnScoped &&
        base != null &&
        base.root == snapshot.root &&
        !base.truncated &&
        !snapshot.truncated) {
      comparable = true;
      entries = _delta(base, snapshot);
      scope = entries.isEmpty
          ? ChatTurnChangesScope.none
          : ChatTurnChangesScope.turn;
    } else {
      entries = snapshot.entries;
      scope = entries.isEmpty
          ? ChatTurnChangesScope.none
          : ChatTurnChangesScope.worktree;
    }
    _emit(
      _state.value.copyWith(
        phase: ChatTurnChangesPhase.ready,
        scope: scope,
        entries: entries,
        total: comparable ? entries.length : snapshot.total,
        branch: snapshot.branch,
        slow: false,
        clearError: true,
        revision: _state.value.revision + 1,
      ),
    );
  }

  /// Entries that appeared or changed since [baseline].
  static List<ChatTurnChangeEntry> _delta(
    ChatTurnWorktreeSnapshot baseline,
    ChatTurnWorktreeSnapshot current,
  ) {
    final before = {for (final entry in baseline.entries) entry.path: entry};
    return [
      for (final entry in current.entries)
        if (before[entry.path] != entry) entry,
    ];
  }

  void _markSlow(int epoch) {
    if (_disposed || epoch != _epoch) return;
    // Keep the last good entries: they are still true, just not fresh.
    _emit(
      _state.value.copyWith(
        phase: ChatTurnChangesPhase.ready,
        slow: true,
        clearError: true,
      ),
    );
  }

  void _fail(int epoch, Object error) {
    if (_disposed || epoch != _epoch) return;
    final state = _state.value;
    // The entries we still hold came from an earlier read, so they can not be
    // attributed to the turn that just failed.
    _emit(
      state.copyWith(
        phase: ChatTurnChangesPhase.failed,
        scope: state.entries.isEmpty
            ? ChatTurnChangesScope.none
            : ChatTurnChangesScope.worktree,
        slow: false,
        error: error.toString(),
      ),
    );
  }

  void _dropBaseline() {
    _baseline = null;
    _baselineResolved = false;
    _baselineGen++;
  }

  /// Releases this pane's hub registration for the current turn, if any.
  void _releaseTurn() {
    final turnId = _turnId;
    _turnId = null;
    if (turnId != null) _hub.forgetTurn(turnId);
  }

  void _emit(ChatTurnChangesState next) {
    if (_disposed) return;
    if (next == _state.value) return;
    _state.value = next;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _turnActive = false;
    // A disposed pane must not keep its work tree marked as concurrent.
    _releaseTurn();
    _state.dispose();
  }
}
