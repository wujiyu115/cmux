import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/agent_graph.dart';
import '../../services/chat/agent_graph_runner.dart';
import '../../services/chat/agent_workspace.dart';

/// Per-task worktree entry for the desktop task graph: creates an isolated
/// worktree and replaces the task's pane binding, refreshes the read-only
/// report, and only offers an explicit fast-forward confirmation when the
/// graph allows it. No Git command ever runs during build.
class AgentWorkspaceCard extends StatefulWidget {
  const AgentWorkspaceCard({
    super.key,
    required this.graph,
    required this.task,
  });

  final AgentTaskGraph graph;
  final AgentGraphTask task;

  @override
  State<AgentWorkspaceCard> createState() => _AgentWorkspaceCardState();
}

class _AgentWorkspaceCardState extends State<AgentWorkspaceCard> {
  bool _confirming = false;
  AgentWorkspaceReport? _expected;

  AgentTaskGraph get _graph => widget.graph;
  AgentGraphTask get _task => widget.task;

  void _openConfirm(AgentWorkspaceReport report) {
    setState(() {
      _confirming = true;
      _expected = report;
    });
  }

  void _closeConfirm() {
    if (!_confirming && _expected == null) return;
    setState(() {
      _confirming = false;
      _expected = null;
    });
  }

  Future<void> _merge(AgentWorkspaceReport expected) async {
    setState(() {
      _confirming = false;
      _expected = null;
    });
    await _graph.mergeWorkspace(_task.id, expected);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _graph,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final l = context.l10n;
    final task = _task;
    final workspace = task.workspace;
    final busy = task.workspaceBusy;
    final canIsolate = _graph.canIsolate(task.id);
    // Nothing to show until this task can be isolated or already owns a tree.
    if (workspace == null && !canIsolate && !busy && !task.workspaceError) {
      return const SizedBox.shrink();
    }
    final report = task.report;
    final canMerge = workspace != null && _graph.canMerge(task.id);
    final expected = _expected;
    final confirming =
        _confirming &&
        canMerge &&
        report != null &&
        expected != null &&
        _sameReport(expected, report);
    final scheme = Theme.of(context).colorScheme;
    final errorColor = scheme.error;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.agentWorkspaceTitle,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (workspace == null) ..._create(context, busy, errorColor),
          if (workspace != null)
            ..._workspace(
              context,
              workspace,
              report,
              busy,
              canMerge,
              confirming,
              errorColor,
            ),
        ],
      ),
    );
  }

  List<Widget> _create(BuildContext context, bool busy, Color errorColor) {
    final l = context.l10n;
    final error = _task.workspaceError;
    return [
      const SizedBox(height: 4),
      Text(l.agentWorkspaceCreateHint),
      if (busy) Text(l.agentWorkspaceBusy),
      if (error)
        Text(l.agentWorkspaceFailed, style: TextStyle(color: errorColor)),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          TpButton(
            onPressed: busy ? null : () => _graph.isolate(_task.id),
            child: Text(error ? l.agentWorkspaceRetry : l.agentWorkspaceCreate),
          ),
        ],
      ),
    ];
  }

  List<Widget> _workspace(
    BuildContext context,
    AgentWorkspace workspace,
    AgentWorkspaceReport? report,
    bool busy,
    bool canMerge,
    bool confirming,
    Color errorColor,
  ) {
    final l = context.l10n;
    final error = _task.workspaceError;
    final draftDirty =
        report != null && (report.sourceDirty || report.pending.isNotEmpty);
    return [
      const SizedBox(height: 4),
      _field(context, l.agentWorkspaceBranch, workspace.branch),
      _field(context, l.agentWorkspacePath, workspace.directory),
      _field(context, l.agentWorkspaceTargetBranch, workspace.targetBranch),
      if (busy) Text(l.agentWorkspaceBusy),
      if (error)
        Text(l.agentWorkspaceFailed, style: TextStyle(color: errorColor)),
      if (report != null) ...[
        Text(switch (report.merge) {
          AgentMergeState.unchanged => l.mobileWorkspaceMergeUnchanged,
          AgentMergeState.fastForward => l.mobileWorkspaceMergeFastForward,
          AgentMergeState.clean => l.mobileWorkspaceMergeClean,
          AgentMergeState.conflict => l.mobileWorkspaceMergeConflict,
          AgentMergeState.unavailable => l.mobileWorkspaceMergeUnavailable,
        }),
        if (draftDirty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l.agentWorkspaceDirtyReminder,
              style: TextStyle(color: errorColor),
            ),
          ),
        _files(context, l.agentWorkspaceCommitted, report.committed),
        _files(context, l.agentWorkspacePending, report.pending),
        _files(
          context,
          l.agentWorkspaceConflicts,
          report.conflicts,
          color: errorColor,
        ),
        if (report.truncated)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l.agentWorkspaceTruncated),
          ),
      ],
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          TpButton(
            variant: TpButtonVariant.secondary,
            onPressed: busy || _task.running
                ? null
                : _task.isolationSource != null
                ? (_graph.canIsolate(_task.id)
                      ? () => _graph.isolate(_task.id)
                      : null)
                : () => _graph.inspectWorkspace(_task.id),
            child: Text(
              error ? l.agentWorkspaceRetry : l.agentWorkspaceRefresh,
            ),
          ),
          TpButton(
            onPressed: busy || !canMerge || report == null
                ? null
                : () => _openConfirm(report),
            child: Text(l.agentWorkspaceMerge),
          ),
        ],
      ),
      if (!canMerge)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(l.agentWorkspaceMergeBlocked),
        ),
      if (confirming && report != null) _confirm(context, workspace, report),
    ];
  }

  Widget _confirm(
    BuildContext context,
    AgentWorkspace workspace,
    AgentWorkspaceReport report,
  ) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.agentWorkspaceMergeConfirmTitle,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          _field(context, l.agentWorkspaceTargetBranch, workspace.targetBranch),
          _field(context, l.agentWorkspaceTarget, _shortId(report.sourceHead)),
          _field(context, l.agentWorkspaceSource, _shortId(report.head)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              TpButton(
                variant: TpButtonVariant.outline,
                onPressed: _closeConfirm,
                child: Text(l.agentWorkspaceCancel),
              ),
              TpButton(
                onPressed: () => _merge(report),
                child: Text(l.agentWorkspaceMergeConfirm),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(value),
      ],
    ),
  );

  Widget _files(
    BuildContext context,
    String label,
    List<String> files, {
    Color? color,
  }) {
    if (files.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          for (final file in files)
            Text(file, style: color == null ? null : TextStyle(color: color)),
        ],
      ),
    );
  }
}

bool _sameReport(AgentWorkspaceReport a, AgentWorkspaceReport b) =>
    a.sourceHead == b.sourceHead &&
    a.head == b.head &&
    a.truncated == b.truncated &&
    a.sourceDirty == b.sourceDirty &&
    a.merge == b.merge &&
    _sameList(a.committed, b.committed) &&
    _sameList(a.pending, b.pending) &&
    _sameList(a.conflicts, b.conflicts);

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String _shortId(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '-';
  return trimmed.length <= 8 ? trimmed : trimmed.substring(0, 8);
}
