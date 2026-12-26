import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../models/pane_mode.dart';
import '../../services/chat/agent_activity.dart';
import '../../services/chat/chat_transcript_registry.dart';
import '../../services/terminal/workspace_terminal_registry.dart';

/// Cross-pane activity inbox. Pending approvals stay a one-click jump to the
/// live dialog (all answers still require the dialog id); running panes and
/// recent outcomes are listed alongside them as lightweight, body-free rows.
class PendingAgents extends StatelessWidget {
  const PendingAgents({super.key, required this.group, required this.registry});
  final WorkspaceTerminalGroup group;
  final ChatTranscriptRegistry registry;

  void _open(String id, {required bool focusChat}) {
    final pane = group.entryById(id);
    if (pane == null) return;
    // Only an RPC approval needs the chat view. A terminal-hook waiting row or
    // any other activity edge opens the pane in its current view.
    if (focusChat && pane.view != PaneMode.chat) group.togglePaneView(id);
    group.activeId = id;
  }

  String _title(String id, String fallback) {
    final label = group.entryById(id)?.titleLabel ?? '';
    if (label.isNotEmpty) return label;
    final dir = registry[id]?.rpc?.directory ?? '';
    return dir.isEmpty ? fallback : dir;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      registry.pendingPanes,
      registry.activity.entries,
    ]),
    builder: (context, _) {
      final known = {for (final e in group.entries) e.id};
      final pending = [
        for (final e in group.entries)
          if (registry.pendingPanes.value.contains(e.id)) e,
      ];
      final now = DateTime.now().millisecondsSinceEpoch;
      final activity = [
        for (final entry in registry.activity.entries.value)
          if (known.contains(entry.id) &&
              !registry.pendingPanes.value.contains(entry.id))
            if (!entry.kind.isFinished ||
                now - entry.atMs <= agentActivityTtl.inMilliseconds)
              entry,
      ];
      if (pending.isEmpty && activity.isEmpty) return const SizedBox.shrink();
      final l10n = context.l10n;
      final badge =
          pending.length + activity.where((e) => !e.kind.isFinished).length;
      if (pending.length + activity.length == 1) {
        final only = pending.isNotEmpty ? pending.first.id : activity.first.id;
        final isApproval = pending.isNotEmpty;
        return Badge.count(
          count: 1,
          child: TpIconButton(
            icon: isApproval
                ? Icons.pending_actions
                : _icon(activity.first.kind),
            tooltip: isApproval
                ? '${l10n.agentWaiting} · ${_title(only, only)}'
                : '${_label(l10n, activity.first.kind)} · ${_title(only, only)}',
            compact: true,
            size: TpIconButton.kCompactSize,
            onTap: () => _open(only, focusChat: isApproval),
          ),
        );
      }
      final rows = <({String id, bool approval, AgentActivityKind? kind})>[
        for (final pane in pending) (id: pane.id, approval: true, kind: null),
        for (final entry in activity)
          (id: entry.id, approval: false, kind: entry.kind),
      ];
      return PopupMenuButton<int>(
        tooltip: activity.isEmpty ? l10n.agentWaiting : l10n.agentActivityInbox,
        onSelected: (i) {
          final row = rows[i];
          _open(row.id, focusChat: row.approval);
        },
        itemBuilder: (_) => [
          for (var i = 0; i < rows.length; i++)
            PopupMenuItem(
              value: i,
              child: Row(
                children: [
                  Icon(
                    rows[i].approval
                        ? Icons.pending_actions
                        : _icon(rows[i].kind!),
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _title(rows[i].id, rows[i].id),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    rows[i].approval
                        ? l10n.agentWaiting
                        : _label(l10n, rows[i].kind!),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Badge.count(
            count: badge,
            child: Icon(
              activity.any((e) => !e.kind.isFinished)
                  ? Icons.pending_actions
                  : Icons.notifications_active_outlined,
              size: 18,
            ),
          ),
        ),
      );
    },
  );

  static IconData _icon(AgentActivityKind kind) => switch (kind) {
    AgentActivityKind.running => Icons.autorenew,
    AgentActivityKind.waiting => Icons.hourglass_top,
    AgentActivityKind.completed => Icons.check_circle_outline,
    AgentActivityKind.failed => Icons.error_outline,
    AgentActivityKind.cancelled => Icons.cancel_outlined,
    AgentActivityKind.unconfirmed => Icons.help_outline,
    AgentActivityKind.interrupted => Icons.pause_circle_outline,
  };

  static String _label(AppLocalizations l10n, AgentActivityKind kind) =>
      switch (kind) {
        AgentActivityKind.running => l10n.agentActivityRunning,
        AgentActivityKind.waiting => l10n.agentWaiting,
        AgentActivityKind.completed => l10n.agentActivityCompleted,
        AgentActivityKind.failed => l10n.agentActivityFailed,
        AgentActivityKind.cancelled => l10n.agentActivityCancelled,
        AgentActivityKind.unconfirmed => l10n.agentActivityUnconfirmed,
        AgentActivityKind.interrupted => l10n.inboxInterrupted,
      };
}
