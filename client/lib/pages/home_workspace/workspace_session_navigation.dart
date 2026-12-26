import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/workbench/workbench_cubit.dart';
import '../../cubits/workbench/workbench_tab.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/pane_mode.dart';
import '../../models/session_inbox_item.dart';
import '../../services/terminal/workspace_terminal_registry.dart';
import '../../widgets/notification/session_signal_badge.dart';
import 'home_workspace_tab_scope.dart';

/// Snapshot only. Building the sidebar must never create a group, open a PTY
/// or subscribe to the contents of any terminal.
class WorkspacePaneIndex {
  WorkspacePaneIndex(
    WorkspaceTerminalRegistry? registry,
    Map<String, String> names,
  ) {
    if (registry == null) return;
    for (final group in registry.groups) {
      final label = names[group.workspaceId];
      if (label == null) continue;
      for (final entry in group.entries) {
        final pane = (
          id: entry.id,
          workspaceId: group.workspaceId,
          workspace: label,
          title: group.sessionTitle(entry),
          chat: entry.view == PaneMode.chat,
        );
        panes.add(pane);
        (byWorkspace[group.workspaceId] ??= []).add(pane);
      }
    }
    final chats = registry.chatTranscripts;
    items.addAll(
      SessionInboxItem.collect(
        panes: panes,
        pending: chats.pendingPanes.value,
        activities: chats.activity.entries.value,
      ),
    );
    for (final item in items) {
      signals[item.id] = item;
    }
  }
  final panes = <InboxPane>[];
  final byWorkspace = <String, List<InboxPane>>{};
  final items = <SessionInboxItem>[];
  final signals = <String, SessionInboxItem>{};
}

/// Re-resolve against the live group before touching focus. A recently closed
/// pane must never select the active pane of a different workspace.
bool revealWorkspaceSession(BuildContext context, InboxPane pane) {
  final registry = context.read<WorkspaceTerminalRegistry>();
  final group = registry.groupOf(pane.workspaceId);
  final surface = group?.surfaceForPane(pane.id);
  if (group == null || surface == null || group.entryById(pane.id) == null) {
    return false;
  }
  final workbench = context.read<WorkbenchCubit>();
  HomeTabScope.openInTab(context, pane.workspaceId);
  final tab = WorkbenchTabId.shell(surface.id);
  workbench.ensureTab(pane.workspaceId, tab);
  workbench.select(pane.workspaceId, tab);
  group.activeId = pane.id;
  if (registry.chatTranscripts.pendingPanes.value.contains(pane.id)) {
    group.setPaneView(pane.id, PaneMode.chat);
  }
  return true;
}

class WorkspaceSessionBranch extends StatefulWidget {
  const WorkspaceSessionBranch({
    super.key,
    required this.child,
    required this.panes,
    required this.signals,
    required this.selectedId,
    required this.onOpen,
  });
  final Widget child;
  final List<InboxPane> panes;
  final Map<String, SessionInboxItem> signals;
  final String? selectedId;
  final ValueChanged<InboxPane> onOpen;
  @override
  State<WorkspaceSessionBranch> createState() => _WorkspaceSessionBranchState();
}

class _WorkspaceSessionBranchState extends State<WorkspaceSessionBranch> {
  late bool _expanded = widget.selectedId != null;
  @override
  void didUpdateWidget(WorkspaceSessionBranch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedId != null &&
        widget.selectedId != oldWidget.selectedId) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = context.l10n;
    final paneSignals = widget.panes.map((p) => widget.signals[p.id]).nonNulls;
    final waiting = paneSignals.where((s) => s.needsInput).length;
    final running = paneSignals.any((s) => s.running);
    return Column(
      children: [
        Row(
          children: [
            SizedBox(
              width: 22,
              child: widget.panes.isEmpty
                  ? null
                  : Tooltip(
                      message: _expanded ? l.inboxCollapse : l.inboxExpand,
                      child: InkWell(
                        onTap: () => setState(() => _expanded = !_expanded),
                        borderRadius: BorderRadius.circular(5),
                        child: SizedBox(
                          height: 32,
                          child: Icon(
                            _expanded
                                ? Icons.keyboard_arrow_down
                                : Icons.keyboard_arrow_right,
                            size: 17,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
            ),
            Expanded(child: widget.child),
            if (waiting > 0)
              Tooltip(
                message: l.inboxNeedsYou,
                child: Badge.count(count: waiting),
              )
            else if (running && !_expanded)
              const SessionSignalBadge(SessionSignal.running, compact: true),
          ],
        ),
        if (_expanded)
          for (final pane in widget.panes)
            Padding(
              padding: const EdgeInsets.only(left: 24, bottom: 2),
              child: Material(
                borderRadius: BorderRadius.circular(6),
                color: pane.id == widget.selectedId
                    ? cs.primary.withValues(alpha: .1)
                    : Colors.transparent,
                child: InkWell(
                  key: ValueKey('workspace-session-${pane.id}'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => widget.onOpen(pane),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          pane.chat ? Icons.forum_outlined : Icons.terminal,
                          size: 15,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            pane.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TpTextStyles.of(context).smColored(
                              pane.id == widget.selectedId
                                  ? cs.primary
                                  : cs.onSurface,
                            ),
                          ),
                        ),
                        if (widget.signals[pane.id] case final item?)
                          SessionSignalBadge(item.signal, compact: true),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
