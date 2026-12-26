import 'package:flutter/material.dart';

import '../../services/chat/agent_graph.dart';
import '../../widgets/workspace_terminal/agent_graph_timeline.dart';

/// Read-only mobile view of the host's task graph snapshot.
///
/// The raw task maps come from `pairing_graph.dart`'s `_task`. Only display
/// fields are read (title, dependencies, status, approval notice and attempts);
/// prompts, worker ids, attempt details, workspace data and any permission
/// flags are ignored, and nothing here can approve or retry a task.
///
/// Parsing and layering are deferred until the section is expanded, and the
/// section renders whatever [tasks] currently hold, so updates follow the host
/// feed without timers or IO.
class MobileGraphTimeline extends StatelessWidget {
  const MobileGraphTimeline({super.key, required this.tasks});

  final List<Map<String, Object?>> tasks;

  static const _limits = AgentGraphTimelineLimits(
    maxLayers: 64,
    maxTasksPerLayer: _maxTasks,
    maxAttemptsPerTask: _maxAttempts,
  );

  @override
  Widget build(BuildContext context) {
    return AgentGraphTimelineSection.lazy(
      buildSnapshot: () =>
          buildAgentGraphTimeline(_parseTasks(tasks), limits: _limits),
    );
  }
}

const int _maxTasks = 50;
const int _maxDependencies = 49;
const int _maxAttempts = 5;
const int _maxTitle = 120;
const int _maxId = 200;
const int _maxTime = 64;

List<AgentGraphTask> _parseTasks(List<Map<String, Object?>> raw) {
  final tasks = <AgentGraphTask>[];
  for (final map in raw) {
    if (tasks.length >= _maxTasks) break;
    final task = _parseTask(map);
    if (task != null) tasks.add(task);
  }
  return tasks;
}

AgentGraphTask? _parseTask(Map<String, Object?> raw) {
  final id = _text(raw['id'], _maxId);
  if (id == null) return null;
  final title = _text(raw['title'], _maxTitle) ?? id;

  final dependsOn = <String>[];
  final rawDeps = raw['dependsOn'];
  if (rawDeps is List) {
    for (final dep in rawDeps.take(_maxDependencies)) {
      final depId = _text(dep, _maxId);
      if (depId == null || depId == id || dependsOn.contains(depId)) continue;
      dependsOn.add(depId);
    }
  }

  // Only the host's display flag is mirrored so the row can show the pending
  // approval notice; requireApproval/approved/ticket in the payload are never
  // read, and this local task object grants no approval capability.
  final awaiting = raw['awaitingApproval'] == true;
  final status = _status(raw['status']);
  final task = AgentGraphTask(
    id: id,
    title: title,
    prompt: '',
    dependsOn: dependsOn,
    requireApproval: awaiting,
  )..status = status;

  final rawAttempts = raw['attempts'];
  if (rawAttempts is List && rawAttempts.isNotEmpty) {
    final start = rawAttempts.length > _maxAttempts
        ? rawAttempts.length - _maxAttempts
        : 0;
    for (var index = start; index < rawAttempts.length; index++) {
      final attempt = _parseAttempt(rawAttempts[index], index + 1);
      if (attempt != null) task.attempts.add(attempt);
    }
  }
  return task;
}

AgentAttempt? _parseAttempt(Object? raw, int fallbackNumber) {
  if (raw is! Map) return null;
  final startedAt = _time(raw['startedAt']);
  if (startedAt == null) return null;
  final rawNumber = raw['number'];
  final number = rawNumber is num && rawNumber.isFinite && rawNumber >= 1
      ? rawNumber.toInt()
      : fallbackNumber;
  final attempt = AgentAttempt(
    number: number,
    workerId: '',
    worktree: null,
    startedAt: startedAt,
  )..outcome = _outcome(raw['outcome']);
  final finishedAt = _time(raw['finishedAt']);
  if (finishedAt != null) attempt.finishedAt = finishedAt;
  return attempt;
}

AgentNodeStatus _status(Object? value) => switch (value) {
  'ready' => AgentNodeStatus.ready,
  'running' => AgentNodeStatus.running,
  'completed' => AgentNodeStatus.completed,
  'failed' => AgentNodeStatus.failed,
  'cancelled' => AgentNodeStatus.cancelled,
  _ => AgentNodeStatus.blocked,
};

AgentAttemptOutcome _outcome(Object? value) => switch (value) {
  'running' => AgentAttemptOutcome.running,
  'completed' => AgentAttemptOutcome.completed,
  'failed' => AgentAttemptOutcome.failed,
  'cancelled' => AgentAttemptOutcome.cancelled,
  _ => AgentAttemptOutcome.unconfirmed,
};

String? _text(Object? value, int max) {
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final cleaned = String.fromCharCodes(trimmed.runes.take(max)).trim();
  return cleaned.isEmpty ? null : cleaned;
}

DateTime? _time(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty || text.length > _maxTime) return null;
  final parsed = DateTime.tryParse(text);
  if (parsed == null) return null;
  return parsed.isUtc ? parsed : parsed.toUtc();
}
