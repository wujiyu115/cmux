import 'package:flutter/material.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/agent_graph.dart';

/// Width below which the timeline switches to a stacked, single-line layout.
const double _compactWidth = 380;

/// Caps that keep the timeline a readable picture instead of an endless page.
@immutable
class AgentGraphTimelineLimits {
  const AgentGraphTimelineLimits({
    this.maxLayers = 8,
    this.maxTasksPerLayer = 8,
    this.maxAttemptsPerTask = 4,
  });

  final int maxLayers;
  final int maxTasksPerLayer;
  final int maxAttemptsPerTask;
}

/// One recorded dispatch of a task, reduced to what the timeline may show.
/// Prompts, raw errors and worktree paths are deliberately not carried here.
@immutable
class AgentGraphTimelineAttempt {
  const AgentGraphTimelineAttempt({
    required this.number,
    required this.outcome,
    required this.startedAt,
    required this.finishedAt,
    required this.duration,
    required this.timeAnomaly,
  });

  final int number;
  final AgentAttemptOutcome outcome;
  final DateTime startedAt;
  final DateTime? finishedAt;

  /// Wall-clock duration, or null while the attempt is still running.
  final Duration? duration;

  /// True when a settled attempt has no usable end time, so no duration can be
  /// shown instead of a negative or invented one.
  final bool timeAnomaly;
}

/// One task inside a topological layer.
@immutable
class AgentGraphTimelineTask {
  const AgentGraphTimelineTask({
    required this.id,
    required this.title,
    required this.status,
    required this.awaitingApproval,
    required this.dependencies,
    required this.waitingOn,
    required this.attempts,
    required this.hiddenAttempts,
  });

  final String id;
  final String title;
  final AgentNodeStatus status;
  final bool awaitingApproval;

  /// Every declared dependency as a display label (task title when known, the
  /// raw id otherwise so an unresolvable reference stays visible).
  final List<String> dependencies;

  /// Dependencies that have not completed yet, i.e. what blocks this task.
  final List<String> waitingOn;

  /// Attempts ordered by their real start time, newest first.
  final List<AgentGraphTimelineAttempt> attempts;
  final int hiddenAttempts;
}

/// Tasks sharing a dependency depth. Everything in one layer runs in parallel.
@immutable
class AgentGraphTimelineLayer {
  const AgentGraphTimelineLayer({
    required this.number,
    required this.tasks,
    required this.taskCount,
    required this.hiddenTasks,
    required this.unresolved,
  });

  /// 1-based layer number shown to the user.
  final int number;
  final List<AgentGraphTimelineTask> tasks;

  /// Size of the whole layer, including the tasks cut by the limits.
  final int taskCount;
  final int hiddenTasks;

  /// True for the trailing layer that holds tasks whose dependencies can never
  /// resolve (cycles or self references) instead of a real topological depth.
  final bool unresolved;

  bool get parallel => taskCount > 1;
}

/// Everything the timeline renders, computed once per expand.
@immutable
class AgentGraphTimelineSnapshot {
  const AgentGraphTimelineSnapshot({
    required this.layers,
    required this.taskCount,
    required this.hiddenLayerCount,
  });

  final List<AgentGraphTimelineLayer> layers;
  final int taskCount;
  final int hiddenLayerCount;

  bool get empty => layers.isEmpty;
  bool get truncated =>
      hiddenLayerCount > 0 || layers.any((layer) => layer.hiddenTasks > 0);
}

/// Groups [tasks] into dependency layers and orders every attempt newest first.
///
/// The input may be stale, duplicated, cyclic, self referencing or refer to
/// tasks that no longer exist; all of those degrade into visible but harmless
/// output instead of throwing.
AgentGraphTimelineSnapshot buildAgentGraphTimeline(
  Iterable<AgentGraphTask> tasks, {
  AgentGraphTimelineLimits limits = const AgentGraphTimelineLimits(),
}) {
  final ordered = <AgentGraphTask>[];
  final byId = <String, AgentGraphTask>{};
  for (final task in tasks) {
    if (byId.containsKey(task.id)) continue;
    byId[task.id] = task;
    ordered.add(task);
  }
  if (ordered.isEmpty) {
    return const AgentGraphTimelineSnapshot(
      layers: [],
      taskCount: 0,
      hiddenLayerCount: 0,
    );
  }

  final layerOf = <String, int>{};
  final groups = <List<AgentGraphTask>>[];
  var pending = ordered;
  while (pending.isNotEmpty) {
    final ready = <AgentGraphTask>[];
    for (final task in pending) {
      final satisfied = task.dependsOn.every(
        (dep) =>
            dep != task.id &&
            (!byId.containsKey(dep) || layerOf.containsKey(dep)),
      );
      if (satisfied) ready.add(task);
    }
    // No progress means every remaining task sits on a dependency cycle.
    if (ready.isEmpty) break;
    for (final task in ready) {
      layerOf[task.id] = groups.length;
    }
    groups.add(ready);
    pending = [
      for (final task in pending)
        if (!layerOf.containsKey(task.id)) task,
    ];
  }

  final unresolvedLayer = pending.isEmpty ? -1 : groups.length;
  if (pending.isNotEmpty) groups.add(pending);

  final maxLayers = limits.maxLayers.clamp(1, 64);
  final shown = groups.length > maxLayers ? maxLayers : groups.length;
  final layers = <AgentGraphTimelineLayer>[
    for (var index = 0; index < shown; index++)
      _layer(
        groups[index],
        number: index + 1,
        unresolved: index == unresolvedLayer,
        byId: byId,
        limits: limits,
      ),
  ];
  return AgentGraphTimelineSnapshot(
    layers: layers,
    taskCount: ordered.length,
    hiddenLayerCount: groups.length - layers.length,
  );
}

AgentGraphTimelineLayer _layer(
  List<AgentGraphTask> group, {
  required int number,
  required bool unresolved,
  required Map<String, AgentGraphTask> byId,
  required AgentGraphTimelineLimits limits,
}) {
  final maxTasks = limits.maxTasksPerLayer.clamp(1, 64);
  final shown = group.length > maxTasks ? group.sublist(0, maxTasks) : group;
  return AgentGraphTimelineLayer(
    number: number,
    taskCount: group.length,
    hiddenTasks: group.length - shown.length,
    unresolved: unresolved,
    tasks: [for (final task in shown) _task(task, byId: byId, limits: limits)],
  );
}

AgentGraphTimelineTask _task(
  AgentGraphTask task, {
  required Map<String, AgentGraphTask> byId,
  required AgentGraphTimelineLimits limits,
}) {
  String label(String id) {
    final title = byId[id]?.title.trim() ?? '';
    return title.isEmpty ? id : title;
  }

  final title = task.title.trim();
  final sorted = [...task.attempts]
    ..sort((a, b) {
      final byTime = b.startedAt.compareTo(a.startedAt);
      return byTime != 0 ? byTime : b.number.compareTo(a.number);
    });
  final maxAttempts = limits.maxAttemptsPerTask.clamp(1, 64);
  final shown = sorted.length > maxAttempts
      ? sorted.sublist(0, maxAttempts)
      : sorted;
  return AgentGraphTimelineTask(
    id: task.id,
    title: title.isEmpty ? task.id : title,
    status: task.status,
    awaitingApproval: task.awaitingApproval,
    dependencies: [for (final dep in task.dependsOn) label(dep)],
    waitingOn: [
      for (final dep in task.dependsOn)
        if (byId[dep]?.status != AgentNodeStatus.completed) label(dep),
    ],
    attempts: [for (final attempt in shown) _attempt(attempt)],
    hiddenAttempts: sorted.length - shown.length,
  );
}

AgentGraphTimelineAttempt _attempt(AgentAttempt attempt) {
  final finished = attempt.finishedAt;
  final settled = attempt.outcome != AgentAttemptOutcome.running;
  Duration? duration;
  var anomaly = false;
  if (finished == null) {
    anomaly = settled;
  } else if (!finished.isBefore(attempt.startedAt)) {
    duration = finished.difference(attempt.startedAt);
  } else {
    anomaly = true;
  }
  return AgentGraphTimelineAttempt(
    number: attempt.number,
    outcome: attempt.outcome,
    startedAt: attempt.startedAt,
    finishedAt: finished,
    duration: duration,
    timeAnomaly: anomaly,
  );
}

/// Compact, locale neutral duration text (`12s`, `1m 5s`, `2h 3m`).
String formatAgentGraphDuration(Duration duration) {
  if (duration.isNegative) return '—';
  if (duration.inSeconds < 1) return '${duration.inMilliseconds}ms';
  if (duration.inSeconds < 60) return '${duration.inSeconds}s';
  if (duration.inMinutes < 60) {
    return '${duration.inMinutes}m ${duration.inSeconds % 60}s';
  }
  return '${duration.inHours}h ${duration.inMinutes % 60}m';
}

/// Compact local timestamp (`MM-DD HH:mm:ss`).
String formatAgentGraphTime(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  final local = time.toLocal();
  return '${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

/// Collapsible desktop timeline for the running task graph.
///
/// While collapsed only the header is mounted: no layering, sorting or task
/// rows are built. Expanding recomputes the snapshot from [tasks] on every
/// build, so the section follows live graph changes without timers or IO.
class AgentGraphTimelineSection extends StatefulWidget {
  const AgentGraphTimelineSection({
    super.key,
    required this.tasks,
    this.limits = const AgentGraphTimelineLimits(),
    this.initiallyExpanded = false,
  }) : snapshotBuilder = null;

  /// Builds the snapshot lazily, so while collapsed the caller does no parsing
  /// or dependency work at all.
  const AgentGraphTimelineSection.lazy({
    super.key,
    required AgentGraphTimelineSnapshot Function() buildSnapshot,
    this.limits = const AgentGraphTimelineLimits(),
    this.initiallyExpanded = false,
  }) : tasks = const [],
       snapshotBuilder = buildSnapshot;

  final List<AgentGraphTask> tasks;
  final AgentGraphTimelineSnapshot Function()? snapshotBuilder;
  final AgentGraphTimelineLimits limits;
  final bool initiallyExpanded;

  @override
  State<AgentGraphTimelineSection> createState() =>
      _AgentGraphTimelineSectionState();
}

class _AgentGraphTimelineSectionState extends State<AgentGraphTimelineSection> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Row(
            children: [
              Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: 18),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  l.agentGraphTimelineTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
        ),
        if (_expanded) _timeline(context),
      ],
    );
  }

  Widget _timeline(BuildContext context) {
    final l = context.l10n;
    final snapshot =
        widget.snapshotBuilder?.call() ??
        buildAgentGraphTimeline(widget.tasks, limits: widget.limits);
    if (snapshot.empty) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          l.agentGraphEmpty,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.hasBoundedWidth && constraints.maxWidth < _compactWidth;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final layer in snapshot.layers)
              _layerTile(context, layer, compact),
            if (snapshot.hiddenLayerCount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  l.agentGraphTimelineHiddenLayers(snapshot.hiddenLayerCount),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _layerTile(
    BuildContext context,
    AgentGraphTimelineLayer layer,
    bool compact,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final heading = [
      l.agentGraphTimelineLayer(layer.number),
      if (layer.unresolved) l.agentGraphTimelineUnresolvedLayer,
    ].join(' · ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Text(
            heading,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge,
          ),
        ),
        if (layer.parallel)
          Text(
            l.agentGraphTimelineParallelHint(layer.taskCount),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall,
          ),
        for (final task in layer.tasks) _taskTile(context, task, compact),
        if (layer.hiddenTasks > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l.agentGraphTimelineHiddenTasks(layer.hiddenTasks),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }

  Widget _taskTile(
    BuildContext context,
    AgentGraphTimelineTask task,
    bool compact,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = task.awaitingApproval
        ? l.agentGraphAwaitingApproval
        : _statusLabel(l, task.status);
    final statusColor = switch (task.status) {
      AgentNodeStatus.failed => scheme.error,
      AgentNodeStatus.completed || AgentNodeStatus.running => scheme.primary,
      AgentNodeStatus.ready => scheme.secondary,
      AgentNodeStatus.blocked ||
      AgentNodeStatus.cancelled => scheme.onSurfaceVariant,
    };
    final deps =
        task.status == AgentNodeStatus.blocked && task.waitingOn.isNotEmpty
        ? task.waitingOn
        : task.dependencies;
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            task.title,
            maxLines: compact ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
          Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: statusColor),
          ),
          if (deps.isNotEmpty)
            Text(
              '${l.agentGraphDependsOn}: ${deps.join(', ')}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          if (task.attempts.isEmpty)
            Text(
              l.agentGraphTimelineNoAttempts,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            for (final attempt in task.attempts)
              _attemptRow(context, attempt, compact),
          if (task.hiddenAttempts > 0)
            Text(
              l.agentGraphTimelineHiddenAttempts(task.hiddenAttempts),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _attemptRow(
    BuildContext context,
    AgentGraphTimelineAttempt attempt,
    bool compact,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final head =
        '${l.agentGraphAttempt(attempt.number)} · '
        '${_outcomeLabel(l, attempt.outcome)}';
    final finished = attempt.finishedAt;
    final span = finished == null
        ? formatAgentGraphTime(attempt.startedAt)
        : '${formatAgentGraphTime(attempt.startedAt)} – '
              '${formatAgentGraphTime(finished)}';
    final duration = attempt.duration != null
        ? formatAgentGraphDuration(attempt.duration!)
        : (attempt.timeAnomaly ? '—' : null);
    final detail = [span, if (duration != null) duration].join(' · ');
    if (!compact) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '$head · $detail',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            head,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
          Text(
            detail,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ],
      ),
    );
  }

  String _statusLabel(AppLocalizations l, AgentNodeStatus status) =>
      switch (status) {
        AgentNodeStatus.blocked => l.agentGraphBlocked,
        AgentNodeStatus.ready => l.agentGraphReady,
        AgentNodeStatus.running => l.agentGraphRunning,
        AgentNodeStatus.completed => l.agentGraphCompleted,
        AgentNodeStatus.failed => l.agentGraphFailed,
        AgentNodeStatus.cancelled => l.agentGraphCancelled,
      };

  String _outcomeLabel(AppLocalizations l, AgentAttemptOutcome outcome) =>
      switch (outcome) {
        AgentAttemptOutcome.running => l.agentGraphRunning,
        AgentAttemptOutcome.completed => l.agentGraphCompleted,
        AgentAttemptOutcome.failed => l.agentGraphFailed,
        AgentAttemptOutcome.cancelled => l.agentGraphCancelled,
        AgentAttemptOutcome.unconfirmed => l.agentGraphUnconfirmed,
      };
}
