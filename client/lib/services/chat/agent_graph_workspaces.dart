import 'package:flutter/foundation.dart';

import 'agent_graph.dart';
import 'agent_workspace.dart';
import 'agent_workspace_ops.dart';

/// Local operations are initiated by the desktop. The pairing protocol only
/// receives a redacted projection of the latest report, never a path to use.
mixin AgentGraphWorkspaces on ChangeNotifier {
  String get workspaceId;
  bool get stopped;
  bool get running;
  AgentGraphTask? task(String id);
  List<AgentGraphTask> get tasks;
  AgentWorkspaceOps? get workspaceOps;
  void resumeReadyTasks();
  bool _closed = false;
  bool _merging = false;

  bool get workspaceMutation =>
      _merging || tasks.any((t) => t.creatingWorkspace);

  bool canIsolate(String id) {
    final entry = task(id);
    final pane = entry?.isolationSource ?? entry?.workerId;
    if (_closed ||
        _merging ||
        !stopped ||
        running ||
        entry == null ||
        pane == null ||
        entry.settled ||
        entry.attempts.isNotEmpty ||
        entry.workspaceBusy ||
        (entry.workspace != null && entry.isolationSource == null)) {
      return false;
    }
    return workspaceOps?.canCreate(workspaceId, pane) == true;
  }

  /// A successful checkout survives launcher failures. Retrying only opens the
  /// pane in the existing checkout. Never dispatch back into the source pane.
  Future<bool> isolate(String id) async {
    if (!canIsolate(id)) return false;
    final ops = workspaceOps!;
    final entry = task(id)!;
    final source = entry.isolationSource ?? entry.workerId!;
    entry
      ..isolationSource = source
      ..workerId = null
      ..creatingWorkspace = true
      ..workspaceBusy = true
      ..workspaceError = false
      ..resetApproval();
    bool live() =>
        !_closed &&
        identical(task(id), entry) &&
        entry.isolationSource == source &&
        stopped &&
        !entry.settled;
    notifyListeners();
    try {
      final existing = entry.workspace;
      final tree = existing ?? await ops.create(workspaceId, source);
      if (existing != null && (await ops.inspect(tree)).head.isEmpty) {
        throw StateError('Worktree no longer matches');
      }
      if (!live()) return false;
      entry.workspace = tree;
      if (!ops.canCreate(workspaceId, source)) {
        throw StateError('Worker closed');
      }
      final pane = await ops.open(workspaceId, source, tree);
      if (!live()) return false;
      if (pane == null ||
          pane == source ||
          !ops.matches(workspaceId, pane, tree)) {
        throw StateError('Worker mismatched');
      }
      entry
        ..workerId = pane
        ..isolationSource = null;
      return true;
    } on Object {
      entry.workspaceError = true;
      return false;
    } finally {
      entry
        ..creatingWorkspace = false
        ..workspaceBusy = false;
      if (!_closed) notifyListeners();
    }
  }

  bool canAssignWorkspace(AgentGraphTask entry, String? pane) {
    if (entry.workspaceBusy || _merging) return false;
    final tree = entry.workspace;
    return pane == null ||
        tree == null ||
        workspaceOps?.matches(workspaceId, pane, tree) == true;
  }

  bool canReadWorkspaceDiff(String id, AgentWorkspaceReport expected) {
    if (_closed || _merging || workspaceOps is! AgentWorkspaceDiffOps) {
      return false;
    }
    final entry = task(id);
    return entry != null &&
        entry.workspace != null &&
        identical(entry.report, expected) &&
        !entry.workspaceBusy &&
        !entry.workspaceError &&
        !entry.running &&
        entry.isolationSource == null &&
        expected.merge != AgentMergeState.unavailable;
  }

  Future<AgentWorkspaceDiff?> readWorkspaceDiff(
    String id,
    AgentWorkspaceReport expected,
    AgentWorkspaceDiffKind kind,
    String path,
  ) async {
    if (!canReadWorkspaceDiff(id, expected)) return null;
    final paths = switch (kind) {
      AgentWorkspaceDiffKind.committed => expected.committed,
      AgentWorkspaceDiffKind.pending => expected.pending,
      AgentWorkspaceDiffKind.conflict => expected.conflicts,
    };
    if (path.isEmpty || !paths.contains(path)) return null;
    final entry = task(id)!;
    final tree = entry.workspace!;
    final reader = workspaceOps as AgentWorkspaceDiffOps;
    bool active() =>
        canReadWorkspaceDiff(id, expected) &&
        identical(workspaceOps, reader) &&
        identical(task(id), entry) &&
        identical(entry.workspace, tree);
    try {
      final result = await reader.readDiff(
        tree,
        expected,
        kind,
        path,
        active: active,
      );
      return active() ? result : null;
    } on Object {
      return null;
    }
  }

  bool canMerge(String id) {
    final entry = task(id);
    final tree = entry?.workspace;
    final report = entry?.report;
    if (_closed ||
        !stopped ||
        running ||
        workspaceMutation ||
        tasks.any(
          (t) => t.workspaceBusy && t.workspace?.source == tree?.source,
        ) ||
        entry == null ||
        entry.workspaceBusy ||
        entry.workspaceError ||
        entry.status != AgentNodeStatus.completed ||
        tree == null ||
        report == null ||
        !AgentFastForward.eligible(report)) {
      return false;
    }
    return workspaceOps?.idle(workspaceId, tree) == true;
  }

  Future<bool> inspectWorkspace(String id) async {
    final entry = task(id);
    final tree = entry?.workspace;
    if (_closed ||
        _merging ||
        entry == null ||
        tree == null ||
        entry.workspaceBusy ||
        entry.running ||
        workspaceOps == null ||
        entry.isolationSource != null) {
      return false;
    }
    entry
      ..workspaceBusy = true
      ..workspaceError = false;
    notifyListeners();
    try {
      final result = await workspaceOps!.inspect(tree);
      if (_closed || !identical(task(id), entry)) return false;
      entry.report = result;
      return true;
    } on Object {
      entry
        ..workspaceError = true
        ..report = null;
      return false;
    } finally {
      entry.workspaceBusy = false;
      if (!_closed) {
        notifyListeners();
        resumeReadyTasks();
      }
    }
  }

  Future<bool> mergeWorkspace(String id, AgentWorkspaceReport expected) async {
    if (!canMerge(id)) return false;
    final entry = task(id)!;
    if (!identical(entry.report, expected)) return false;
    final tree = entry.workspace!;
    final ops = workspaceOps!;
    _merging = true;
    entry.workspaceBusy = true;
    notifyListeners();
    var merged = false;
    try {
      await ops.merge(
        tree,
        expected,
        () =>
            !_closed &&
            stopped &&
            !running &&
            identical(task(id), entry) &&
            identical(entry.report, expected) &&
            ops.idle(workspaceId, tree),
      );
      merged = true;
    } on Object {
      entry.workspaceError = true;
    } finally {
      entry
        ..workspaceBusy = false
        ..report = null;
      _merging = false;
    }
    if (_closed) return merged;
    // Changing the base makes every old review of that target stale.
    for (final other in tasks) {
      if (other.workspace?.source == tree.source) other.report = null;
    }
    await inspectWorkspace(id);
    if (!merged && !_closed) {
      entry.workspaceError = true;
      notifyListeners();
    }
    return merged;
  }

  void closeWorkspaceActions() {
    _closed = true;
  }
}
