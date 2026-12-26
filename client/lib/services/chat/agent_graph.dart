import 'package:flutter/foundation.dart';

import 'agent_workspace.dart';

/// How a single attempt of a graph node ended. [unconfirmed] means the prompt
/// may not have reached the CLI at all, so successors are never released.
enum AgentAttemptOutcome { running, completed, failed, cancelled, unconfirmed }

enum AgentNodeStatus { blocked, ready, running, completed, failed, cancelled }

/// One dispatch of a node into an already open native pane.
class AgentAttempt {
  AgentAttempt({
    required this.number,
    required this.workerId,
    required this.worktree,
    DateTime? startedAt,
  }) : startedAt = startedAt ?? DateTime.now();

  final int number;
  final String workerId;

  /// Working directory (worktree) the worker pane was opened on.
  final String? worktree;
  final DateTime startedAt;
  DateTime? finishedAt;
  AgentAttemptOutcome outcome = AgentAttemptOutcome.running;
  String? detail;

  bool get settled => outcome != AgentAttemptOutcome.running;

  Map<String, Object?> toJson() => {
    'number': number,
    'workerId': workerId,
    if (worktree != null) 'worktree': worktree,
    'outcome': outcome.name,
    'startedAt': startedAt.toUtc().toIso8601String(),
    if (finishedAt != null) 'finishedAt': finishedAt!.toUtc().toIso8601String(),
    if (detail != null) 'detail': detail,
  };
}

class AgentGraphTask {
  AgentGraphTask({
    required this.id,
    required this.title,
    required this.prompt,
    List<String>? dependsOn,
    this.workerId,
    this.includeSummaries = false,
    this.requireApproval = false,
  }) : dependsOn = [...?dependsOn];

  final String id;
  String title, prompt;
  final List<String> dependsOn;
  final bool includeSummaries, requireApproval;
  bool approved = false;
  // Distinguish stale mobile confirmations even when two workspaces reuse t1.
  static int _nextTicket = 0;
  int _ticket = ++_nextTicket;
  int get approvalTicket => _ticket;
  void resetApproval() {
    approved = false;
    _ticket = ++_nextTicket;
  }

  bool get awaitingApproval =>
      requireApproval && !approved && status == AgentNodeStatus.ready;

  // The graph owns this result. Neither the full transcript nor this field
  // belongs in the mobile state feed.
  String? resultSummary;

  // Local capabilities never come from a persisted or paired task snapshot.
  AgentWorkspace? workspace;
  AgentWorkspaceReport? report;
  bool workspaceBusy = false, workspaceError = false, creatingWorkspace = false;
  String? isolationSource;
  String? workerId;
  AgentNodeStatus status = AgentNodeStatus.blocked;
  final List<AgentAttempt> attempts = [];

  AgentAttempt? get lastAttempt => attempts.lastOrNull;
  bool get running => status == AgentNodeStatus.running;
  bool get settled =>
      status == AgentNodeStatus.completed ||
      status == AgentNodeStatus.failed ||
      status == AgentNodeStatus.cancelled;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'prompt': prompt,
    'dependsOn': [...dependsOn],
    if (includeSummaries) 'includeSummaries': true,
    if (requireApproval) 'requireApproval': true,
    if (awaitingApproval) 'awaitingApproval': true,
    if (workerId != null) 'workerId': workerId,
    'status': status.name,
    'attempts': [for (final a in attempts) a.toJson()],
  };
}

@immutable
class AgentGraphWorker {
  const AgentGraphWorker(this.paneId, this.worktree);
  final String paneId;
  final String? worktree;
}
