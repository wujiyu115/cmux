import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/agent_graph_runner.dart';
import '../../services/chat/agent_workspace.dart';
import '../../services/diff/diff_decoration_mapper.dart';
import '../../services/diff/diff_model.dart';
import '../../services/diff/unified_diff_parser.dart';
import '../diff/side_by_side_diff_view.dart' show diffColorsFor;

/// Opens the read-only per-file worktree diff for one task.
///
/// The card only offers a file entry when [AgentTaskGraph.canReadWorkspaceDiff]
/// allows it; the patch itself is fetched on demand by the dialog through
/// [AgentTaskGraph.readWorkspaceDiff]. Nothing here writes, merges or runs a
/// command on the worktree.
Future<void> showAgentWorkspaceDiffDialog({
  required BuildContext context,
  required AgentTaskGraph graph,
  required String taskId,
  required AgentWorkspaceReport expected,
  required AgentWorkspaceDiffKind kind,
  required String path,
}) => showTpDialog<void>(
  context: context,
  builder: (_) => AgentWorkspaceDiffDialog(
    graph: graph,
    taskId: taskId,
    expected: expected,
    kind: kind,
    path: path,
  ),
);

/// Read-only diff of a single worktree file against the report it was opened
/// for. Shows the category base points, the short commit IDs, and loading,
/// failure, binary and truncation states.
class AgentWorkspaceDiffDialog extends StatefulWidget {
  const AgentWorkspaceDiffDialog({
    super.key,
    required this.graph,
    required this.taskId,
    required this.expected,
    required this.kind,
    required this.path,
  });

  final AgentTaskGraph graph;
  final String taskId;
  final AgentWorkspaceReport expected;
  final AgentWorkspaceDiffKind kind;
  final String path;

  @override
  State<AgentWorkspaceDiffDialog> createState() =>
      _AgentWorkspaceDiffDialogState();
}

class _AgentWorkspaceDiffDialogState extends State<AgentWorkspaceDiffDialog> {
  bool _requested = false;
  bool _failed = false;
  bool _stale = false;
  AgentWorkspaceDiff? _diff;
  List<DiffRow> _rows = const [];

  @override
  void initState() {
    super.initState();
    widget.graph.addListener(_onGraphChanged);
    _start();
  }

  @override
  void dispose() {
    widget.graph.removeListener(_onGraphChanged);
    super.dispose();
  }

  /// The report this dialog was opened for is only valid while the task still
  /// carries the exact same report instance.
  bool get _current =>
      identical(widget.graph.task(widget.taskId)?.report, widget.expected);

  void _onGraphChanged() {
    if (!mounted || _stale) return;
    if (!_current) setState(() => _stale = true);
  }

  void _start() {
    if (_requested) return;
    _requested = true;
    if (!widget.graph.canReadWorkspaceDiff(widget.taskId, widget.expected)) {
      _failed = true;
      return;
    }
    unawaited(_fetch());
  }

  Future<void> _fetch() async {
    try {
      final diff = await widget.graph.readWorkspaceDiff(
        widget.taskId,
        widget.expected,
        widget.kind,
        widget.path,
      );
      if (!mounted || !_current) return;
      setState(() {
        _diff = diff;
        _failed = diff == null;
        _rows = diff == null || diff.binary
            ? const []
            : parseUnifiedDiffToResult(diff.patch).rows;
      });
    } on Object {
      if (!mounted || !_current) return;
      setState(() => _failed = true);
    }
  }

  void _close() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) navigator.pop();
  }

  List<(String, String)> _ranges(AgentWorkspaceReport report) {
    final l = context.l10n;
    final base = _shortId(report.sourceHead);
    final head = _shortId(report.head);
    return switch (widget.kind) {
      AgentWorkspaceDiffKind.committed => [
        (l.agentWorkspaceDiffBase, base),
        (l.agentWorkspaceDiffTaskCommit, head),
      ],
      AgentWorkspaceDiffKind.pending => [(l.agentWorkspaceDiffTaskHead, head)],
      AgentWorkspaceDiffKind.conflict => [
        (l.agentWorkspaceDiffTargetCommit, base),
        (l.agentWorkspaceDiffTaskCommit, head),
      ],
    };
  }

  String _hint() {
    final l = context.l10n;
    return switch (widget.kind) {
      AgentWorkspaceDiffKind.committed => l.agentWorkspaceDiffCommittedHint,
      AgentWorkspaceDiffKind.pending => l.agentWorkspaceDiffPendingHint,
      AgentWorkspaceDiffKind.conflict => l.agentWorkspaceDiffConflictHint,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return TpDialog(
      maxWidth: 760,
      maxHeight: 620,
      child: TpDialogPinnedLayout(
        header: TpDialogHeader(
          title: l.agentWorkspaceDiffTitle,
          onClose: _close,
        ),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.path,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(_hint(), style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                for (final (label, value) in _ranges(widget.expected))
                  _field(context, label, value),
              ],
            ),
            const SizedBox(height: 8),
            ..._content(context),
          ],
        ),
        footer: TpDialogActions(
          children: [
            TpButton(
              variant: TpButtonVariant.outline,
              onPressed: _close,
              child: Text(l.agentWorkspaceDiffClose),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context) {
    final l = context.l10n;
    final error = Theme.of(context).colorScheme.error;
    if (_stale) {
      return [Text(l.agentWorkspaceDiffStale, style: TextStyle(color: error))];
    }
    if (_failed) {
      return [Text(l.agentWorkspaceDiffFailed, style: TextStyle(color: error))];
    }
    final diff = _diff;
    if (diff == null) {
      return [
        Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(l.agentWorkspaceDiffLoading)),
          ],
        ),
      ];
    }
    if (diff.binary) return [Text(l.agentWorkspaceDiffBinary)];
    if (_rows.isEmpty) return [Text(l.agentWorkspaceDiffEmpty)];
    return [
      if (diff.truncated)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            l.agentWorkspaceDiffTruncated,
            style: TextStyle(color: error),
          ),
        ),
      SizedBox(height: 300, child: _rowsView(context)),
    ];
  }

  Widget _rowsView(BuildContext context) {
    final colors = diffColorsFor(Theme.of(context).colorScheme);
    final style = TextStyle(
      fontSize: 12,
      height: 1.35,
      fontFamily: 'monospace',
      color: Theme.of(context).colorScheme.onSurface,
    );
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: _rows.length,
      itemBuilder: (context, index) => _row(_rows[index], colors, style),
    );
  }

  Widget _row(DiffRow row, DiffColors colors, TextStyle style) {
    Widget line(String marker, String text, Color? band) => Container(
      color: band,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 12, child: Text(marker, style: style)),
          Expanded(
            child: Text(
              text,
              style: style,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    return switch (row.kind) {
      DiffRowKind.equal => line(' ', row.leftText ?? row.rightText ?? '', null),
      DiffRowKind.delete => line('-', row.leftText ?? '', colors.removeBand),
      DiffRowKind.insert => line('+', row.rightText ?? '', colors.addBand),
      DiffRowKind.modify => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line('-', row.leftText ?? '', colors.removeBand),
          line('+', row.rightText ?? '', colors.addBand),
        ],
      ),
    };
  }

  Widget _field(BuildContext context, String label, String value) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelSmall),
      Text(value),
    ],
  );
}

String _shortId(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return '-';
  return trimmed.length <= 8 ? trimmed : trimmed.substring(0, 8);
}
