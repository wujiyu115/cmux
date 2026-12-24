import 'dart:async';

import 'package:flutter/foundation.dart';

import 'chat_transcript_row.dart';
import 'rpc_chat.dart';

/// A task targets specific live native conversations, never a shell or a
/// replacement reader that happened to inherit a pane ID.
class AgentTaskBoard extends ChangeNotifier {
  AgentTaskBoard(this.lookup);
  final RpcChat? Function(String id) lookup;
  final _jobs = <String, AgentSchedule>{};
  AgentSchedule? scheduleFor(String id) => _jobs[id];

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
    int minutes,
  ) {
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
      _jobs[e.key] = job;
      job.timer = Timer.periodic(job.interval, (_) => _run(job));
      added.add(e.key);
    }
    notifyListeners();
    return added;
  }

  void _run(AgentSchedule job) {
    if (job.paused) return;
    if (!identical(lookup(job.id), job.chat)) {
      remove(job.id);
      return;
    }
    final before = job.chat.transcript.value;
    if (!available(before)) {
      final failed = before.controls?.failed == true;
      final run = job.record(
        failed ? AgentRunStatus.failed : AgentRunStatus.skipped,
      );
      if (failed) run.detail = before.controls?.error;
    } else if (dispatch({job.id: job.chat}, job.prompt).isEmpty) {
      job.record(AgentRunStatus.failed).detail =
          job.chat.transcript.value.controls?.error;
    } else {
      final current = job.record(AgentRunStatus.running);
      void finish() {
        final state = job.chat.transcript.value;
        if (state.busy) return;
        job.chat.transcript.removeListener(finish);
        job.listener = null;
        current.status =
            state.controls?.failed == true || state.controls?.error != null
            ? AgentRunStatus.failed
            : AgentRunStatus.completed;
        if (current.status == AgentRunStatus.failed) {
          current.detail = state.controls?.error;
        } else {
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
    }
    notifyListeners();
  }

  void toggle(String id) {
    final job = _jobs[id];
    if (job == null) return;
    job.paused = !job.paused;
    notifyListeners();
  }

  void remove(String id) {
    final job = _jobs.remove(id);
    if (job == null) return;
    job.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    for (final job in _jobs.values) {
      job.cancel();
    }
    _jobs.clear();
    super.dispose();
  }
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
  bool paused = false;
  Timer? timer;
  VoidCallback? listener;
  AgentRun record(AgentRunStatus status) {
    history.insert(0, AgentRun(status));
    if (history.length > 20) history.removeLast();
    return history.first;
  }

  void cancel() {
    timer?.cancel();
    if (listener case final callback?) chat.transcript.removeListener(callback);
  }
}
