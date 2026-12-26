import 'dart:async';

import 'package:flutter/foundation.dart';

import 'agent_graph.dart';
import 'agent_graph_store.dart';
import 'agent_graph_summary.dart';
import 'agent_graph_workspaces.dart';
import 'agent_workspace_ops.dart';
import 'agent_task_board.dart';
import 'chat_transcript_row.dart';
import 'rpc_chat.dart';

/// Tasks only dispatch to live native panes. Allocating a new worktree and
/// pane requires a separate explicit action on the paused desktop graph.
class AgentTaskGraph extends ChangeNotifier with AgentGraphWorkspaces {
  AgentTaskGraph({
    required this.workspaceId,
    required this.lookup,
    this.workspaceOps,
    AgentGraphStore? store,
  }) {
    if (store != null) attachStore(store);
  }

  AgentGraphStore? _store;
  bool _persistent = false,
      _restored = false,
      _saveFailed = false,
      _disposed = false;
  int _saveVersion = 0;
  bool get persistent => _persistent;
  bool get persistenceAvailable => _store != null;
  bool get restored => _restored;
  bool get saveFailed => _saveFailed;

  void attachStore(AgentGraphStore store) {
    if (_store != null || _disposed) return;
    _store = store;
    if (_tasks.isEmpty && _stopped) {
      try {
        final saved = store.read(workspaceId);
        if (saved != null) {
          _seq = saved.sequence;
          _maxConcurrency = saved.concurrency;
          for (final task in saved.tasks) {
            _tasks[task.id] = task;
          }
          _persistent = _restored = true;
          _revision++;
          _refresh();
        }
      } on Object {
        // Leave malformed data untouched until the user explicitly opts in.
        _saveFailed = true;
      }
    }
    super.notifyListeners();
  }

  void setPersistent(bool value) {
    if (_store == null || _disposed || (value == _persistent && !_saveFailed)) {
      return;
    }
    _persistent = value;
    if (!value) _queueSave();
    notifyListeners();
  }

  void _queueSave() {
    final ticket = ++_saveVersion;
    _store?.queue(
      workspaceId,
      _persistent
          ? () => (concurrency: _maxConcurrency, sequence: _seq, tasks: tasks)
          : null,
      (ok) {
        if (_disposed || ticket != _saveVersion || _saveFailed == !ok) return;
        _saveFailed = !ok;
        super.notifyListeners();
      },
    );
  }

  // Used to reject a confirmation from an older graph snapshot.
  int _revision = 0;
  int get revision => _revision;

  @override
  void notifyListeners() {
    _revision++;
    if (_persistent) _queueSave();
    super.notifyListeners();
  }

  @override
  final AgentWorkspaceOps? workspaceOps;
  @override
  final String workspaceId;
  final RpcChat? Function(String paneId) lookup;

  int _maxConcurrency = 2;
  int get maxConcurrency => _maxConcurrency;
  set maxConcurrency(int value) => setConcurrency(value);

  final _tasks = <String, AgentGraphTask>{};
  final _running = <String, _AttemptHandle>{};
  final _waiting = <String, VoidCallback>{};
  int _seq = 0;
  bool _stopped = true;

  @override
  List<AgentGraphTask> get tasks => List.unmodifiable(_tasks.values);
  @override
  AgentGraphTask? task(String id) => _tasks[id];
  @override
  bool get running => _running.isNotEmpty;
  @override
  bool get stopped => _stopped;
  @override
  void resumeReadyTasks() {
    if (!_stopped) scheduleMicrotask(_pump);
  }

  int get runningCount => _running.length;

  void setConcurrency(int value) {
    final clamped = value.clamp(1, 8);
    if (clamped == _maxConcurrency) return;
    _maxConcurrency = clamped;
    notifyListeners();
    unawaited(_pump());
  }

  /// Adds a node. Returns the id, or null when the definition is unusable or
  /// would introduce a cycle.
  String? add({
    required String title,
    required String prompt,
    List<String> dependsOn = const [],
    String? workerId,
    bool includeSummaries = false,
    bool requireApproval = false,
  }) {
    if (title.trim().isEmpty ||
        prompt.trim().isEmpty ||
        _tasks.length >= 50 ||
        title.length > 120 ||
        prompt.length > 8000) {
      return null;
    }
    if (dependsOn.any((id) => !_tasks.containsKey(id))) return null;
    if (dependsOn.toSet().length != dependsOn.length) return null;
    final id = 't${++_seq}';
    _tasks[id] = AgentGraphTask(
      id: id,
      title: title.trim(),
      prompt: prompt.trim(),
      dependsOn: dependsOn,
      workerId: workerId,
      includeSummaries: includeSummaries,
      requireApproval: requireApproval,
    );
    _refresh();
    notifyListeners();
    if (!_stopped) unawaited(_pump());
    return id;
  }

  bool remove(String id) {
    final entry = _tasks[id];
    if (entry == null || _running.containsKey(id)) return false;
    if (entry.workspaceBusy ||
        _tasks.values.any((t) => t.dependsOn.contains(id))) {
      return false;
    }
    _tasks.remove(id);
    notifyListeners();
    return true;
  }

  bool setDependencies(String id, List<String> dependsOn) {
    final entry = _tasks[id];
    if (entry == null || _running.containsKey(id)) return false;
    if (dependsOn.any((dep) => dep == id || !_tasks.containsKey(dep))) {
      return false;
    }
    if (dependsOn.toSet().length != dependsOn.length || entry.settled) {
      return false;
    }
    final pending = [...dependsOn];
    final visited = <String>{};
    while (pending.isNotEmpty) {
      final key = pending.removeLast();
      if (key == id) return false;
      if (visited.add(key)) pending.addAll(_tasks[key]!.dependsOn);
    }
    entry.resetApproval();
    entry.dependsOn
      ..clear()
      ..addAll(dependsOn);
    _refresh();
    notifyListeners();
    unawaited(_pump());
    return true;
  }

  void assign(String id, String? workerId) {
    final entry = _tasks[id];
    if (entry == null || _running.containsKey(id)) return;
    if (!canAssignWorkspace(entry, workerId)) return;
    if (entry.workerId == workerId ||
        entry.status == AgentNodeStatus.completed) {
      return;
    }
    entry.resetApproval();
    entry.workerId = workerId;
    if (workerId != null) entry.isolationSource = null;
    _refresh();
    notifyListeners();
    unawaited(_pump());
  }

  /// Commit a reviewed set of new bindings in one synchronous update. No
  /// listener may start the graph between the first and the last assignment.
  bool assignNewTasks(Map<String, String> byTask) {
    if (_disposed ||
        !stopped ||
        running ||
        workspaceMutation ||
        byTask.isEmpty) {
      return false;
    }
    for (final entry in byTask.entries) {
      final task = _tasks[entry.key];
      final worker = lookup(entry.value);
      if (task == null ||
          worker == null ||
          task.workerId != null ||
          task.attempts.isNotEmpty ||
          task.settled ||
          task.running ||
          task.isolationSource != null ||
          task.workspace != null ||
          task.workspaceBusy ||
          task.creatingWorkspace ||
          task.workspaceError ||
          !canAssignWorkspace(task, entry.value) ||
          !AgentTaskBoard.available(worker.transcript.value)) {
        return false;
      }
    }
    for (final entry in byTask.entries) {
      final task = _tasks[entry.key]!;
      task.resetApproval();
      task.workerId = entry.value;
    }
    _refresh();
    notifyListeners();
    return true;
  }

  /// Grants one dispatch on an explicitly selected live worker. Changing
  /// dependencies or workers and retrying all require a fresh approval.
  bool approve(String id) {
    final entry = _tasks[id];
    if (entry == null ||
        !entry.awaitingApproval ||
        entry.workerId == null ||
        lookup(entry.workerId!) == null) {
      return false;
    }
    entry.approved = true;
    notifyListeners();
    unawaited(_pump());
    return true;
  }

  /// Starts releasing ready nodes; already running attempts keep their slot.
  Future<void> start() async {
    if (!_stopped || workspaceMutation) return;
    _stopped = false;
    _restored = false;
    _refresh();
    notifyListeners();
    await _pump();
  }

  /// Stops scheduling new work. Listeners of in-flight attempts stay attached
  /// so their recorded outcome is still trustworthy.
  void pause() {
    if (_stopped) return;
    _stopped = true;
    notifyListeners();
  }

  /// Retries a failed / cancelled node without touching its successors.
  bool retry(String id) {
    final entry = _tasks[id];
    if (entry == null || _running.containsKey(id)) return false;
    if (entry.workspaceBusy) return false;
    if (entry.status != AgentNodeStatus.failed &&
        entry.status != AgentNodeStatus.cancelled) {
      return false;
    }
    entry.resetApproval();
    entry.resultSummary = null;
    entry.status = AgentNodeStatus.blocked;
    _refresh();
    notifyListeners();
    unawaited(_pump());
    return true;
  }

  /// Cancels a running or pending node. A cancelled node blocks successors.
  void cancel(String id) {
    final entry = _tasks[id];
    if (entry == null || entry.workspaceBusy) return;
    final handle = _running[id];
    if (handle != null) {
      final chat = handle.chat;
      final ownsTurn =
          identical(lookup(handle.attempt.workerId), chat) &&
          chat.transcript.value.busy;
      _settle(handle, AgentAttemptOutcome.cancelled, null, pump: false);
      if (ownsTurn) chat.dispatch('stop', '');
      unawaited(_pump());
      return;
    }
    if (entry.settled) return;
    entry.status = AgentNodeStatus.cancelled;
    notifyListeners();
  }

  /// Detaches every transcript listener. Attempts that were still in flight
  /// are marked unconfirmed, so nothing downstream is released on a guess.
  void release() {
    _stopped = true;
    _dropWaiting();
    for (final handle in [..._running.values]) {
      _settle(handle, AgentAttemptOutcome.unconfirmed, 'released', pump: false);
    }
    notifyListeners();
  }

  Map<String, Object?> toJson() => {
    'workspaceId': workspaceId,
    'maxConcurrency': _maxConcurrency,
    'running': _stopped ? 0 : runningCount,
    'tasks': [for (final t in _tasks.values) t.toJson()],
  };

  void _dropWaiting() {
    for (final detach in _waiting.values) {
      detach();
    }
    _waiting.clear();
  }

  void workerGone(String workerId) {
    if (!_tasks.values.any((t) => t.workerId == workerId) &&
        !_waiting.containsKey(workerId)) {
      return;
    }
    _waiting.remove(workerId)?.call();
    for (final h in [..._running.values]) {
      if (h.attempt.workerId == workerId) {
        _settle(h, AgentAttemptOutcome.unconfirmed, null, pump: false);
      }
    }
    for (final task in _tasks.values) {
      if (task.workerId == workerId) {
        task.workerId = null;
        task.resetApproval();
      }
    }
    notifyListeners();
    unawaited(_pump());
  }

  Future<void> _pump() async {
    _dropWaiting();
    if (_stopped) return;
    for (final entry in [..._tasks.values]) {
      if (_stopped || _running.length >= _maxConcurrency) break;
      if (entry.workspaceBusy ||
          entry.isolationSource != null ||
          entry.status != AgentNodeStatus.ready ||
          entry.awaitingApproval) {
        continue;
      }
      final workerId = entry.workerId;
      if (workerId == null ||
          _workerBusy(workerId) ||
          !canAssignWorkspace(entry, workerId)) {
        continue;
      }
      final chat = lookup(workerId);
      if (chat == null) continue;
      if (!AgentTaskBoard.available(chat.transcript.value)) {
        _waiting.putIfAbsent(workerId, () {
          void ready() {
            if (AgentTaskBoard.available(chat.transcript.value)) {
              scheduleMicrotask(_pump);
            }
          }

          chat.transcript.addListener(ready);
          return () => chat.transcript.removeListener(ready);
        });
        continue;
      }
      unawaited(_launch(entry, workerId, chat));
    }
  }

  bool _workerBusy(String workerId) =>
      _running.values.any((h) => h.attempt.workerId == workerId);

  Future<void> _launch(
    AgentGraphTask entry,
    String workerId,
    RpcChat chat,
  ) async {
    final attempt = AgentAttempt(
      number: (entry.lastAttempt?.number ?? 0) + 1,
      workerId: workerId,
      worktree: chat.directory,
    );
    entry.resetApproval();
    entry.report = null;
    entry.workspaceError = false;
    entry.attempts.add(attempt);
    entry.status = AgentNodeStatus.running;
    final handle = _AttemptHandle(
      entry,
      chat,
      attempt,
      chat.transcript.value,
      _settle,
    );
    _running[entry.id] = handle;
    chat.transcript.addListener(handle.check);
    notifyListeners();
    bool accepted;
    try {
      final result = chat.dispatchConfirmed(
        'send',
        graphDispatchPrompt(entry, _tasks),
      );
      accepted = result is Future<bool> ? await result : result;
    } on Object {
      accepted = false;
    }
    if (!identical(_running[entry.id], handle)) return;
    if (!accepted) {
      _settle(handle, AgentAttemptOutcome.failed, _errorOf(chat));
      return;
    }
    handle.accepted = true;
    handle.check();
  }

  String? _errorOf(RpcChat chat) => chat.transcript.value.controls?.error;

  void _settle(
    _AttemptHandle handle,
    AgentAttemptOutcome outcome,
    String? detail, {
    bool pump = true,
  }) {
    final id = handle.task.id;
    if (!identical(_running[id], handle)) return;
    _running.remove(id);
    handle.detach();
    handle.attempt
      ..outcome = outcome
      ..finishedAt = DateTime.now()
      ..detail = detail ?? handle.attempt.detail;
    handle.task.resultSummary = outcome == AgentAttemptOutcome.completed
        ? graphResultSummary(handle.baseline, handle.chat.transcript.value)
        : null;
    handle.task.status = switch (outcome) {
      AgentAttemptOutcome.completed => AgentNodeStatus.completed,
      AgentAttemptOutcome.cancelled => AgentNodeStatus.cancelled,
      AgentAttemptOutcome.failed ||
      AgentAttemptOutcome.unconfirmed => AgentNodeStatus.failed,
      AgentAttemptOutcome.running => AgentNodeStatus.running,
    };
    _refresh();
    notifyListeners();
    if (pump &&
        handle.task.workspace != null &&
        outcome != AgentAttemptOutcome.unconfirmed) {
      unawaited(inspectWorkspace(id));
    }
    if (pump) scheduleMicrotask(_pump);
  }

  /// Recomputes the non-terminal statuses from the dependency set.
  void _refresh() {
    for (final entry in _tasks.values) {
      if (_running.containsKey(entry.id) || entry.settled) continue;
      entry.status =
          entry.dependsOn.any(
            (dep) => _tasks[dep]?.status != AgentNodeStatus.completed,
          )
          ? AgentNodeStatus.blocked
          : AgentNodeStatus.ready;
    }
  }

  @override
  void dispose() {
    closeWorkspaceActions();
    release();
    _disposed = true;
    super.dispose();
  }
}

class _AttemptHandle {
  _AttemptHandle(
    this.task,
    this.chat,
    this.attempt,
    this.baseline,
    this._onSettled,
  );

  final AgentGraphTask task;
  final RpcChat chat;
  final AgentAttempt attempt;
  final ChatTranscriptSnapshot baseline;
  final void Function(_AttemptHandle, AgentAttemptOutcome, String?) _onSettled;
  bool accepted = false;
  bool _busySeen = false;
  bool _done = false;

  /// Called by the transcript listener and once right after acceptance.
  void check() {
    if (_done) return;
    final state = chat.transcript.value;
    if (state.busy) {
      _busySeen = true;
      return;
    }
    if (!accepted || (!_busySeen && state == baseline)) return;
    final outcome = state.controls?.turnOutcome;
    final resolved = _outcome(state);
    _done = true;
    chat.transcript.removeListener(check);
    final detail =
        state.controls?.error ??
        (resolved == AgentAttemptOutcome.failed ||
                resolved == AgentAttemptOutcome.unconfirmed
            ? outcome
            : null);
    _onSettled(this, resolved, detail);
  }

  AgentAttemptOutcome _outcome(ChatTranscriptSnapshot state) {
    switch (state.controls?.turnOutcome) {
      case 'completed':
        return AgentAttemptOutcome.completed;
      case 'failed':
        return AgentAttemptOutcome.failed;
      case 'cancelled':
        return AgentAttemptOutcome.cancelled;
      case 'unconfirmed':
        return AgentAttemptOutcome.unconfirmed;
    }
    // Older agents only expose transport level signals.
    final controls = state.controls;
    if (controls?.failed == true || controls?.error != null) {
      return AgentAttemptOutcome.failed;
    }
    return AgentAttemptOutcome.completed;
  }

  void detach() {
    _done = true;
    chat.transcript.removeListener(check);
  }
}
