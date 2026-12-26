import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/agent_graph_assignment.dart';
import '../../services/chat/agent_graph_runner.dart';
import '../../services/chat/rpc_chat.dart';

/// Desktop board section: batch assign eligible unbound tasks of a paused
/// graph onto explicitly selected ready idle panes. It only assigns; nothing
/// is retried, approved or dispatched.
class AgentGraphAssignmentSection extends StatefulWidget {
  const AgentGraphAssignmentSection({
    super.key,
    required this.graph,
    required this.chats,
    required this.label,
  });

  final AgentTaskGraph graph;
  final Map<String, RpcChat> chats;
  final String Function(String paneId) label;

  @override
  State<AgentGraphAssignmentSection> createState() =>
      _AgentGraphAssignmentSectionState();
}

class _AgentGraphAssignmentSectionState
    extends State<AgentGraphAssignmentSection> {
  final List<String> _selected = [];
  AgentGraphAssignmentPlan? _preview;
  bool _stale = false;

  @override
  void didUpdateWidget(covariant AgentGraphAssignmentSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.graph, widget.graph)) {
      _selected.clear();
      _preview = null;
      _stale = false;
    }
  }

  void _togglePane(String id, bool selected) {
    setState(() {
      if (selected) {
        if (!_selected.contains(id)) _selected.add(id);
      } else {
        _selected.remove(id);
      }
      _stale = false;
      _preview = buildAgentGraphAssignmentPlan(
        graph: widget.graph,
        chats: widget.chats,
        selectedPaneIds: _selected,
      );
    });
  }

  void _refreshPreview() {
    setState(() {
      final live = agentGraphAssignmentPanes(
        widget.graph,
        widget.chats,
      ).map((p) => p.id).toSet();
      _selected.removeWhere((id) => !live.contains(id));
      _stale = false;
      _preview = buildAgentGraphAssignmentPlan(
        graph: widget.graph,
        chats: widget.chats,
        selectedPaneIds: _selected,
      );
    });
  }

  void _confirm() {
    final plan = _preview;
    if (plan == null || _stale) return;
    final applied = applyAgentGraphAssignmentPlan(
      plan: plan,
      graph: widget.graph,
      chats: widget.chats,
      selectedPaneIds: List.of(_selected),
    );
    if (!mounted) return;
    setState(() {
      if (!applied) {
        _stale = true;
      } else {
        _preview = null;
        _selected.clear();
        _stale = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.graph,
    builder: (context, _) {
      if (!agentGraphAssignmentAvailable(widget.graph)) {
        return const SizedBox.shrink();
      }
      final l = context.l10n;
      return ExpansionTile(
        key: const ValueKey('agentGraphAssignmentSection'),
        title: Text(
          l.agentGraphAssignmentTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        childrenPadding: const EdgeInsets.symmetric(horizontal: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ExpansionTile unmounts this child while collapsed. Streaming agents
          // need not wake a hidden assignment panel on every transcript update.
          ListenableBuilder(
            listenable: Listenable.merge([
              for (final chat in widget.chats.values) chat.transcript,
            ]),
            builder: (context, _) => _body(context),
          ),
        ],
      );
    },
  );

  Widget _body(BuildContext context) {
    final l = context.l10n;
    final panes = agentGraphAssignmentPanes(widget.graph, widget.chats);
    final plan = _preview;
    final canConfirm = !_stale && plan != null && !plan.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l.agentGraphAssignmentHint,
          key: const ValueKey('agentGraphAssignmentHint'),
        ),
        const SizedBox(height: 4),
        Text(
          l.agentGraphAssignmentOnlyAssign,
          key: const ValueKey('agentGraphAssignmentOnlyAssign'),
        ),
        const SizedBox(height: 4),
        Text(
          l.agentGraphAssignmentSharedDirectory,
          key: const ValueKey('agentGraphAssignmentSharedDirectory'),
        ),
        const SizedBox(height: 8),
        if (panes.isEmpty)
          Text(
            l.agentGraphAssignmentNoPanes,
            key: const ValueKey('agentGraphAssignmentNoPanes'),
          )
        else
          for (final pane in panes)
            CheckboxListTile(
              key: ValueKey('agentGraphAssignmentPane-${pane.id}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _selected.contains(pane.id),
              onChanged: (checked) => _togglePane(pane.id, checked == true),
              title: Text(
                widget.label(pane.id),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        const SizedBox(height: 8),
        Text(l.agentGraphAssignmentPreviewTitle),
        if (plan != null && !plan.isEmpty)
          for (final entry in plan.entries)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                l.agentGraphAssignmentPreviewRow(
                  widget.label(entry.pane.id),
                  entry.task.title,
                ),
                key: ValueKey('agentGraphAssignmentPreview-${entry.task.id}'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            )
        else
          Text(
            l.agentGraphAssignmentPreviewEmpty,
            key: const ValueKey('agentGraphAssignmentPreviewEmpty'),
          ),
        if (_stale)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l.agentGraphAssignmentStale,
              key: const ValueKey('agentGraphAssignmentNotice'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TpButton(
              key: const ValueKey('agentGraphAssignmentConfirm'),
              onPressed: canConfirm ? _confirm : null,
              child: Text(l.agentGraphAssignmentConfirm),
            ),
            TpButton(
              key: const ValueKey('agentGraphAssignmentRefresh'),
              onPressed: panes.isEmpty ? null : _refreshPreview,
              child: Text(l.agentGraphAssignmentRefresh),
            ),
          ],
        ),
      ],
    );
  }
}
