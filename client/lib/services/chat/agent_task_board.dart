import 'dart:async';

import 'package:flutter/foundation.dart';

import 'agent_graph_runner.dart';
import 'agent_graph_store.dart';
import 'agent_graph_template_store.dart';
import 'agent_workspace_ops.dart';
import 'agent_schedule_git.dart';
import 'agent_schedule_store.dart';
import 'chat_transcript_row.dart';
import 'rpc_chat.dart';

/// A task targets specific live native conversations, never a shell or a
/// replacement reader that happened to inherit a pane ID.
class AgentTaskBoard extends ChangeNotifier {
  AgentTaskBoard(this.lookup);
  final RpcChat? Function(String id) lookup;
  final _jobs = <String, AgentSchedule>{};
  final _graphs = <String, AgentTaskGraph>{};
  AgentScheduleStore? store;
  ScheduleTarget? Function(String)? destinationFor;
  bool persistenceError = false;

  void reportStorageError() {
    persistenceError = true;
    notifyListeners();
  }

  void restore(StoredSchedule saved, String id, RpcChat chat) {
    if (store == null ||
        !identical(lookup(id), chat) ||
        _jobs.containsKey(id) ||
        destinationFor?.call(id) != saved.destination ||
        _jobs.values.any((job) => job.savedId == saved.id)) {
      return;
    }
    final job =
        AgentSchedule._(
            id,
            chat,
            saved.prompt,
            Duration(minutes: saved.minutes),
          )
          ..destination = saved.destination
          ..savedId = saved.id
          ..paused = saved.paused
          ..anchor = saved.anchor
          ..precheck = saved.precheck
          ..gitBaseline = saved.gitBaseline;
    _jobs[id] = job;
    final interval = job.interval.inMilliseconds;
    final elapsed = DateTime.now().difference(saved.anchor).inMilliseconds;
    // Preserve cadence without replaying missed runs or firing at startup.
    final delay = interval - (elapsed < 0 ? 0 : elapsed % interval);
    job.timer = Timer(Duration(milliseconds: delay), () {
      job.timer = Timer.periodic(job.interval, (_) => _run(job));
      _run(job);
    });
    notifyListeners();
  }

  void _save(AgentSchedule job) {
    if (job.savedId == null) return;
    store?.save(
      StoredSchedule(
        job.savedId!,
        job.destination!,
        job.prompt,
        job.interval.inMinutes,
        job.anchor,
        job.paused,
        precheck: job.precheck,
        gitBaseline: job.gitBaseline,
      ),
    );
  }

  AgentSchedule? scheduleFor(String id) => _jobs[id];

  bool keepsAwake(String paneId) =>
      _jobs.containsKey(paneId) ||
      _graphs.values.any(
        (g) => g.tasks.any((t) => t.workerId == paneId && !t.settled),
      );

  AgentWorkspaceOps? workspaceOps;
  AgentGraphStore? _graphStore;
  AgentGraphTemplateStore? templateStore;

  void bindGraphStore(AgentGraphStore store) {
    if (_graphStore != null) return;
    _graphStore = store;
    for (final graph in _graphs.values) {
      graph.attachStore(store);
    }
  }

  Future<void> flushGraphs() async {
    await _graphStore?.flush();
  }

  /// Task dependency graph of one workspace; graphs never share workers.
  AgentTaskGraph graphFor(String workspaceId) => _graphs.putIfAbsent(
    workspaceId,
    () => AgentTaskGraph(
      workspaceId: workspaceId,
      lookup: lookup,
      store: _graphStore,
      workspaceOps: workspaceOps,
    ),
  );

  AgentTaskGraph? graphOf(String workspaceId) =>
      _graphs[workspaceId] ??
      (_graphStore?.contains(workspaceId) == true
          ? graphFor(workspaceId)
          : null);

  /// Read-only view for the paired phone. Null when the workspace has none.
  Map<String, Object?>? graphJson(String workspaceId) =>
      graphOf(workspaceId)?.toJson();

  static bool available(ChatTranscriptSnapshot snapshot) =>
      snapshot.controls?.ready == true &&
      snapshot.controls?.failed != true &&
      !snapshot.busy &&
      snapshot.controls?.dialog == null;

  Set<String> dispatch(Map<String, RpcChat> selected, String prompt) {
    final sent = <String>{};
    if (prompt.trim().isEmpty) return sent;
    for (final entry in selected.entries) {
      final chat = entry.value;
      if (!identical(lookup(entry.key), chat) ||
          !available(chat.transcript.value)) {
        continue;
      }
      if (chat.act('send', prompt.trim())) sent.add(entry.key);
    }
    return sent;
  }

  Set<String> schedule(
    Map<String, RpcChat> selected,
    String prompt,
    int minutes, {
    bool persist = false,
  }) {
    if (minutes < 1 || minutes > 10080 || prompt.trim().isEmpty) return {};
    final added = <String>{};
    for (final e in selected.entries) {
      if (_jobs.containsKey(e.key) || !identical(lookup(e.key), e.value)) {
        continue;
      }
      final job = AgentSchedule._(
        e.key,
        e.value,
        prompt,
        Duration(minutes: minutes),
      );
      if (persist) {
        final destination = destinationFor?.call(e.key);
        if (store == null || destination == null) continue;
        job.destination = destination;
        job.savedId = e.key;
        _save(job);
      }
      _jobs[e.key] = job;
      job.timer = Timer.periodic(job.interval, (_) => _run(job));
      added.add(e.key);
    }
    notifyListeners();
    return added;
  }

  void _run(AgentSchedule job) => unawaited(_runScheduled(job));

  /// Runs one scheduled tick immediately; timers still own normal cadence.
  @visibleForTesting
  Future<void> runScheduledNow(String id) async {
    final job = _jobs[id];
    if (job != null) await _runScheduled(job);
  }

  Future<void> _runScheduled(AgentSchedule job) async {
    if (job.paused) return;
    if (!identical(lookup(job.id), job.chat)) {
      remove(job.id);
      return;
    }
    if (job.cancelled) return;
    var before = job.chat.transcript.value;
    final previous = job.history
        .where((run) => run.status != AgentRunStatus.skipped)
        .firstOrNull;
    if (job.listener != null || previous?.status == AgentRunStatus.running) {
      job.record(AgentRunStatus.skipped);
      notifyListeners();
      return;
    }
    if (job.precheck == AgentPrecheck.pauseOnFailure &&
        previous?.status == AgentRunStatus.failed) {
      job.paused = true;
      _save(job);
      notifyListeners();
      return;
    }
    if (job.precheck == AgentPrecheck.skipWhenUnchanged &&
        job.lastUserMark != null &&
        _userMark(before) == job.lastUserMark) {
      job.record(AgentRunStatus.skipped);
      notifyListeners();
      return;
    }
    final guardVersion = job.guardVersion;
    String? approvedHead;
    if (job.precheck == AgentPrecheck.gitHeadChanged) {
      if (job.checkingGit) {
        job.record(AgentRunStatus.skipped);
        notifyListeners();
        return;
      }
      job.checkingGit = true;
      AgentGitGuardResult guard;
      try {
        guard = AgentScheduleGit.instance.supports(job.chat.target)
            ? await AgentScheduleGit.instance.check(
                directory: job.chat.directory,
                baseline: job.gitBaseline,
              )
            : const AgentGitGuardResult(
                AgentGitGuardVerdict.failed,
                error: 'local repositories only',
              );
      } on Object catch (error) {
        guard = AgentGitGuardResult(
          AgentGitGuardVerdict.failed,
          error: '$error',
        );
      } finally {
        job.checkingGit = false;
      }
      // The job may have been paused, cancelled, removed or rebound while the
      // repository was read.
      if (job.cancelled ||
          !identical(_jobs[job.id], job) ||
          !identical(lookup(job.id), job.chat)) {
        return;
      }
      if (job.paused || job.guardVersion != guardVersion) return;
      switch (guard.verdict) {
        case AgentGitGuardVerdict.failed:
          final run = job.record(AgentRunStatus.failed);
          run.detail = guard.error;
          notifyListeners();
          return;
        case AgentGitGuardVerdict.baseline:
          // First tick after selecting the guard records the baseline and skips.
          job.gitBaseline = guard.head;
          _save(job);
          job.record(AgentRunStatus.skipped);
          notifyListeners();
          return;
        case AgentGitGuardVerdict.unchanged:
          job.record(AgentRunStatus.skipped);
          notifyListeners();
          return;
        case AgentGitGuardVerdict.changed:
          approvedHead = guard.head;
      }
      // Reading the repository awaited IO; compare against a fresh snapshot.
      before = job.chat.transcript.value;
    }
    if (!available(before)) {
      final failed = before.controls?.failed == true;
      final run = job.record(
        failed ? AgentRunStatus.failed : AgentRunStatus.skipped,
      );
      if (failed) run.detail = before.controls?.error;
      notifyListeners();
      return;
    }
    final current = job.record(AgentRunStatus.running);
    bool accepted;
    try {
      final result = job.chat.dispatchConfirmed('send', job.prompt);
      accepted = result is Future<bool> ? await result : result;
    } on Object {
      accepted = false;
    }
    if (!identical(_jobs[job.id], job) ||
        !identical(lookup(job.id), job.chat)) {
      return;
    }
    if (!accepted) {
      current.status = AgentRunStatus.failed;
      current.detail = job.chat.transcript.value.controls?.error;
      notifyListeners();
      return;
    }
    var busySeen = false;
    void finish() {
      final state = job.chat.transcript.value;
      if (state.busy) {
        busySeen = true;
        return;
      }
      final outcome = state.controls?.turnOutcome;
      // Wait for the turn to show up instead of settling on the stale snapshot.
      if (!busySeen && state == before) return;
      job.chat.transcript.removeListener(finish);
      job.listener = null;
      final failed = switch (outcome) {
        'completed' => false,
        'failed' || 'cancelled' || 'unconfirmed' => true,
        _ => state.controls?.failed == true || state.controls?.error != null,
      };
      current.status = failed
          ? AgentRunStatus.failed
          : AgentRunStatus.completed;
      if (failed) {
        current.detail = state.controls?.error ?? outcome;
      } else {
        // Only a confirmed successful run advances the Git baseline.
        if (approvedHead != null && job.guardVersion == guardVersion) {
          job.gitBaseline = approvedHead;
          _save(job);
        }
        job.lastUserMark = _userMark(state);
        final reply = state.rows
            .where((r) => r.kind == ChatTranscriptRowKind.assistant)
            .lastOrNull;
        if (reply != null && !before.rows.contains(reply)) {
          current.detail = reply.text;
        }
      }
      notifyListeners();
    }

    job.listener = finish;
    job.chat.transcript.addListener(finish);
    finish();
    notifyListeners();
  }

  static String _userMark(ChatTranscriptSnapshot snapshot) {
    final users = snapshot.rows
        .where((r) => r.kind == ChatTranscriptRowKind.user)
        .toList();
    return users.isEmpty ? '' : '${users.length}:${users.last.id}';
  }

  /// Optional built-in precheck; persisted with a saved schedule.
  void setPrecheck(String id, AgentPrecheck precheck) {
    final job = _jobs[id];
    if (job == null) return;
    if (job.precheck != precheck) {
      // Re-selecting the guard starts from a fresh baseline at the next tick.
      job.guardVersion++;
      job.gitBaseline = null;
      job.precheck = precheck;
      _save(job);
    }
    notifyListeners();
  }

  void toggle(String id) {
    final job = _jobs[id];
    if (job == null) return;
    if (job.checkingGit) job.guardVersion++;
    job.paused = !job.paused;
    _save(job);
    notifyListeners();
  }

  void workerGone(String id) {
    for (final graph in _graphs.values) {
      graph.workerGone(id);
    }
  }

  void remove(String id, {bool preserve = false}) {
    final job = _jobs.remove(id);
    if (job == null) return;
    if (!preserve && job.savedId != null) store?.remove(job.savedId!);
    job.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final job in _jobs.values) {
      job.cancel();
    }
    _jobs.clear();
    for (final graph in _graphs.values) {
      graph.dispose();
    }
    _graphs.clear();
    unawaited(flushGraphs());
    super.dispose();
  }
}

/// Built-in scheduled run gate — never a user supplied script.
enum AgentPrecheck {
  none,
  skipWhenUnchanged,
  pauseOnFailure,

  /// Built-in Git guard: dispatch only when the local repository HEAD moved.
  gitHeadChanged,
}

enum AgentRunStatus { running, completed, skipped, failed }

class AgentRun {
  AgentRun(this.status);
  AgentRunStatus status;
  String? _detail;
  String? get detail => _detail;
  set detail(String? value) {
    _detail = value != null && value.length > 500
        ? '${value.substring(0, 500)}…'
        : value;
  }

  final at = DateTime.now();
}

class AgentSchedule {
  AgentSchedule._(this.id, this.chat, this.prompt, this.interval);
  final String id, prompt;
  final RpcChat chat;
  final Duration interval;
  final history = <AgentRun>[];
  ScheduleTarget? destination;
  String? savedId;
  DateTime anchor = DateTime.now();
  bool paused = false;
  AgentPrecheck precheck = AgentPrecheck.none;

  /// Local HEAD commit recorded by [AgentPrecheck.gitHeadChanged].
  String? gitBaseline;
  int guardVersion = 0;
  bool checkingGit = false;
  bool cancelled = false;
  String? lastUserMark;
  Timer? timer;
  VoidCallback? listener;
  AgentRun record(AgentRunStatus status) {
    history.insert(0, AgentRun(status));
    if (history.length > 20) history.removeLast();
    return history.first;
  }

  void cancel() {
    cancelled = true;
    timer?.cancel();
    if (listener case final callback?) chat.transcript.removeListener(callback);
  }
}
