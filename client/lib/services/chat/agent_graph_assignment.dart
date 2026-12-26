import 'package:flutter/foundation.dart';

import 'agent_graph.dart';
import 'agent_graph_runner.dart';
import 'agent_task_board.dart';
import 'chat_transcript_row.dart';
import 'rpc_chat.dart';

/// One idle native pane that can receive an assignment in this workspace.
@immutable
class AgentGraphAssignmentPane {
  const AgentGraphAssignmentPane({
    required this.id,
    required this.chat,
    required this.state,
  });

  final String id;
  final RpcChat chat;
  final ChatTranscriptSnapshot state;
}

/// One frozen task to pane pair of a preview.
@immutable
class AgentGraphAssignmentEntry {
  const AgentGraphAssignmentEntry({
    required this.task,
    required this.pane,
    required this.status,
    required this.dependsOn,
  });

  final AgentGraphTask task;
  final AgentGraphAssignmentPane pane;
  final AgentNodeStatus status;
  final List<String> dependsOn;
}

/// A frozen preview. Confirmation revalidates this exact plan instead of
/// producing a new one from changed state.
@immutable
class AgentGraphAssignmentPlan {
  const AgentGraphAssignmentPlan({
    required this.entries,
    required this.selectedPanes,
  });

  final List<AgentGraphAssignmentEntry> entries;
  final List<AgentGraphAssignmentPane> selectedPanes;

  bool get isEmpty => entries.isEmpty;
}

/// Batch assignment is only offered while the graph is paused, idle and not
/// mutating workspaces.
bool canAgentGraphAssign(AgentTaskGraph graph) =>
    graph.stopped && !graph.running && !graph.workspaceMutation;

bool isAgentGraphAssignmentTaskEligible(AgentGraphTask task) {
  if (task.workerId != null || task.attempts.isNotEmpty) return false;
  if (task.settled || task.running) return false;
  if (task.status != AgentNodeStatus.blocked &&
      task.status != AgentNodeStatus.ready) {
    return false;
  }
  if (task.isolationSource != null ||
      task.workspace != null ||
      task.creatingWorkspace ||
      task.workspaceBusy ||
      task.workspaceError) {
    return false;
  }
  return true;
}

bool isAgentGraphAssignmentPaneIdle(ChatTranscriptSnapshot state) {
  final controls = state.controls;
  if (controls == null || !state.isAvailable) return false;
  if (!AgentTaskBoard.available(state)) return false;
  if (controls.outbox.isNotEmpty ||
      controls.outboxSending ||
      controls.outboxPaused ||
      controls.pendingSteers != 0 ||
      controls.pendingFollowUps != 0 ||
      controls.sideTicket != null) {
    return false;
  }
  return true;
}

/// Native panes that are open in this workspace and currently ready and idle.
List<AgentGraphAssignmentPane> agentGraphAssignmentPanes(
  AgentTaskGraph graph,
  Map<String, RpcChat> chats,
) {
  final panes = <AgentGraphAssignmentPane>[];
  for (final entry in chats.entries) {
    final chat = entry.value;
    if (!identical(graph.lookup(entry.key), chat)) continue;
    final state = chat.transcript.value;
    if (!isAgentGraphAssignmentPaneIdle(state)) continue;
    panes.add(
      AgentGraphAssignmentPane(id: entry.key, chat: chat, state: state),
    );
  }
  return panes;
}

/// Dependency depth of every task, so assignment can work layer by layer.
Map<String, int> agentGraphAssignmentLayers(List<AgentGraphTask> tasks) {
  final byId = {for (final task in tasks) task.id: task};
  final layers = <String, int>{};
  final visiting = <String>{};
  int layerOf(AgentGraphTask task) {
    final cached = layers[task.id];
    if (cached != null) return cached;
    if (!visiting.add(task.id)) return 0;
    var layer = 0;
    for (final depId in task.dependsOn) {
      final dep = byId[depId];
      if (dep == null) continue;
      final candidate = layerOf(dep) + 1;
      if (candidate > layer) layer = candidate;
    }
    visiting.remove(task.id);
    layers[task.id] = layer;
    return layer;
  }

  for (final task in tasks) {
    layerOf(task);
  }
  return layers;
}

/// Eligible unbound, unattempted, non-worktree tasks ordered by dependency
/// layer and then by creation order.
List<AgentGraphTask> agentGraphAssignmentTasks(AgentTaskGraph graph) {
  final all = graph.tasks;
  final layers = agentGraphAssignmentLayers(all);
  final ordered = <(int, int, AgentGraphTask)>[];
  for (var index = 0; index < all.length; index++) {
    final task = all[index];
    if (!isAgentGraphAssignmentTaskEligible(task)) continue;
    ordered.add((layers[task.id] ?? 0, index, task));
  }
  ordered.sort((a, b) {
    final layer = a.$1.compareTo(b.$1);
    return layer != 0 ? layer : a.$2.compareTo(b.$2);
  });
  return [for (final item in ordered) item.$3];
}

/// Whether the collapsible batch assignment entry should be offered.
bool agentGraphAssignmentAvailable(AgentTaskGraph graph) =>
    canAgentGraphAssign(graph) &&
    graph.tasks.any(isAgentGraphAssignmentTaskEligible);

/// Builds a preview: selected panes keep their selection order, tasks are
/// visited layer by layer and round-robin across the selected panes so a
/// layer spreads out first and later tasks may reuse earlier panes.
AgentGraphAssignmentPlan buildAgentGraphAssignmentPlan({
  required AgentTaskGraph graph,
  required Map<String, RpcChat> chats,
  required List<String> selectedPaneIds,
}) {
  final panes = agentGraphAssignmentPanes(graph, chats);
  final byId = {for (final pane in panes) pane.id: pane};
  final selected = <AgentGraphAssignmentPane>[];
  final seen = <String>{};
  for (final id in selectedPaneIds) {
    final pane = byId[id];
    if (pane != null && seen.add(id)) selected.add(pane);
  }
  if (!canAgentGraphAssign(graph) || selected.isEmpty) {
    return AgentGraphAssignmentPlan(entries: const [], selectedPanes: selected);
  }
  final entries = <AgentGraphAssignmentEntry>[];
  var cursor = 0;
  for (final task in agentGraphAssignmentTasks(graph)) {
    AgentGraphAssignmentPane? target;
    for (var step = 0; step < selected.length; step++) {
      final candidate = selected[(cursor + step) % selected.length];
      if (!graph.canAssignWorkspace(task, candidate.id)) continue;
      target = candidate;
      cursor = (cursor + step + 1) % selected.length;
      break;
    }
    if (target == null) continue;
    entries.add(
      AgentGraphAssignmentEntry(
        task: task,
        pane: target,
        status: task.status,
        dependsOn: List.unmodifiable(task.dependsOn),
      ),
    );
  }
  return AgentGraphAssignmentPlan(entries: entries, selectedPanes: selected);
}

/// Revalidates every task, pane instance, pane state, selection and workspace
/// constraint of a frozen preview. A false result means the preview is stale.
bool isAgentGraphAssignmentPlanCurrent({
  required AgentGraphAssignmentPlan plan,
  required AgentTaskGraph graph,
  required Map<String, RpcChat> chats,
  required List<String> selectedPaneIds,
}) {
  if (!canAgentGraphAssign(graph)) return false;
  if (!listEquals([
    for (final pane in plan.selectedPanes) pane.id,
  ], selectedPaneIds)) {
    return false;
  }
  final fresh = buildAgentGraphAssignmentPlan(
    graph: graph,
    chats: chats,
    selectedPaneIds: selectedPaneIds,
  );
  if (fresh.selectedPanes.length != plan.selectedPanes.length) return false;
  for (var index = 0; index < plan.selectedPanes.length; index++) {
    final saved = plan.selectedPanes[index];
    final current = fresh.selectedPanes[index];
    if (saved.id != current.id ||
        !identical(saved.chat, current.chat) ||
        saved.state != current.state) {
      return false;
    }
  }
  if (fresh.entries.length != plan.entries.length) return false;
  for (var index = 0; index < plan.entries.length; index++) {
    final saved = plan.entries[index];
    final current = fresh.entries[index];
    if (saved.task.id != current.task.id ||
        !identical(saved.task, current.task) ||
        saved.pane.id != current.pane.id ||
        saved.status != current.status ||
        !listEquals(saved.dependsOn, current.dependsOn)) {
      return false;
    }
  }
  return true;
}

/// Applies a frozen preview through [AgentTaskGraph.assignNewTasks] after revalidating
/// it. Never starts, retries, approves or dispatches anything.
bool applyAgentGraphAssignmentPlan({
  required AgentGraphAssignmentPlan plan,
  required AgentTaskGraph graph,
  required Map<String, RpcChat> chats,
  required List<String> selectedPaneIds,
}) {
  if (plan.entries.isEmpty) return false;
  if (!isAgentGraphAssignmentPlanCurrent(
    plan: plan,
    graph: graph,
    chats: chats,
    selectedPaneIds: selectedPaneIds,
  )) {
    return false;
  }
  return graph.assignNewTasks({
    for (final entry in plan.entries) entry.task.id: entry.pane.id,
  });
}
