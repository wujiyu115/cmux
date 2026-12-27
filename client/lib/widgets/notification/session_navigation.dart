import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/session_inbox_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/session_inbox_item.dart';
import 'session_inbox_panel.dart';
import 'session_signal_badge.dart';

enum SessionSection { workspaces, sessions, notifications }

/// Navigation inside the workspace rail and paired list. The terminal or
/// editor remains mounted independently of the selected section.
class SessionNavigation extends StatefulWidget {
  const SessionNavigation({
    super.key,
    required this.inbox,
    required this.workspaces,
    required this.panes,
    required this.items,
    required this.onOpen,
    this.mobile = false,
    this.enabled = true,
    this.selectedId,
  });
  final SessionInboxCubit inbox;
  final Widget workspaces;
  final List<InboxPane> panes;
  final List<SessionInboxItem> items;
  final bool mobile;
  final bool enabled;
  final String? selectedId;
  final Future<bool> Function(InboxPane pane) onOpen;

  @override
  State<SessionNavigation> createState() => _SessionNavigationState();
}

class _SessionNavigationState extends State<SessionNavigation> {
  SessionSection _section = SessionSection.workspaces;
  final _visited = {SessionSection.workspaces};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final saved = PageStorage.maybeOf(context)
        ?.readState(context, identifier: widget.inbox);
    if (saved is SessionSection) {
      _section = saved;
      _visited.add(saved);
    }
  }

  void _select(SessionSection section) {
    if (section == _section) return;
    FocusScope.of(context).unfocus();
    PageStorage.maybeOf(context)
        ?.writeState(context, section, identifier: widget.inbox);
    setState(() {
      _section = section;
      _visited.add(section);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final panes = {for (final pane in widget.panes) pane.id: pane};
    final signals = {for (final item in widget.items) item.id: item};
    final cubit = widget.inbox;
    Future<void> open(String id) async {
      final pane = panes[id];
      if (!widget.enabled || pane == null) return;
      final item = signals[id];
      if (await widget.onOpen(pane) && item != null && !cubit.isClosed) {
        cubit.markRead(item);
      }
    }

    return BlocBuilder<SessionInboxCubit, SessionInboxState>(
      bloc: cubit,
      builder: (context, state) {
        final visible = state.visible(widget.items);
        final count = state.unreadCount(visible);
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                widget.mobile ? 16 : 8,
                widget.mobile ? 0 : 8,
                widget.mobile ? 16 : 8,
                6,
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final narrow =
                      box.maxWidth <
                      MediaQuery.textScalerOf(context)
                          .scale(l.localeName.startsWith('zh') ? 178 : 290);
                  return Row(
                    children: [
                      for (final s in SessionSection.values)
                        Expanded(
                          child: _tab(
                            s,
                            switch (s) {
                              SessionSection.workspaces => l.inboxWorkspaces,
                              SessionSection.sessions => l.inboxSessions,
                              SessionSection.notifications =>
                                l.inboxNotifications,
                            },
                            narrow,
                            s == SessionSection.notifications ? count : 0,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _section.index,
                sizing: StackFit.expand,
                children: [
                  widget.workspaces,
                  if (_visited.contains(SessionSection.sessions))
                    _LiveSessions(
                      panes: widget.panes,
                      signals: signals,
                      selectedId: widget.selectedId,
                      enabled: widget.enabled,
                      mobile: widget.mobile,
                      onOpen: open,
                    )
                  else
                    const SizedBox.shrink(),
                  if (_visited.contains(SessionSection.notifications))
                    SessionInboxPanel(
                      items: visible,
                      mobile: widget.mobile,
                      enabled: widget.enabled,
                      readKeys: state.readKeys,
                      selectedId: widget.selectedId,
                      onOpen: (item) => open(item.id),
                      onToggleRead: cubit.toggleRead,
                      onMarkAllRead: () => cubit.markAllRead(visible),
                      onClearRead: () => cubit.clearRead(visible),
                    )
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tab(SessionSection section, String label, bool narrow, int count) {
    final cs = Theme.of(context).colorScheme;
    final active = section == _section;
    final icon = switch (section) {
      SessionSection.workspaces => Icons.folder_open_rounded,
      SessionSection.sessions => Icons.forum_outlined,
      SessionSection.notifications => Icons.notifications_none_rounded,
    };
    final color = active ? cs.primary : cs.onSurfaceVariant;
    final text = Text(
      label,
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
      style: TextStyle(
        color: color,
        fontSize: widget.mobile ? 14 : 12,
        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
      ),
    );
    return Semantics(
      selected: active,
      button: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: active
              ? cs.primary.withValues(alpha: .12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            key: ValueKey('session-nav-${section.name}'),
            borderRadius: BorderRadius.circular(9),
            onTap: () => _select(section),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: widget.mobile ? kMinInteractiveDimension : 36,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (narrow)
                      Badge.count(
                        count: count,
                        isLabelVisible: count > 0,
                        child: Icon(icon, size: 19, color: color),
                      )
                    else ...[
                      if (count == 0) ...[
                        Icon(icon, size: widget.mobile ? 20 : 16, color: color),
                        const SizedBox(width: 4),
                      ],
                      Flexible(child: text),
                      if (count > 0) ...[
                        const SizedBox(width: 4),
                        Badge.count(count: count),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveSessions extends StatefulWidget {
  const _LiveSessions({
    required this.panes,
    required this.signals,
    required this.selectedId,
    required this.enabled,
    required this.mobile,
    required this.onOpen,
  });
  final List<InboxPane> panes;
  final Map<String, SessionInboxItem> signals;
  final String? selectedId;
  final bool enabled;
  final bool mobile;
  final ValueChanged<String> onOpen;
  @override
  State<_LiveSessions> createState() => _LiveSessionsState();
}

class _LiveSessionsState extends State<_LiveSessions> {
  String _search = '';
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final filtered = [
      for (final pane in widget.panes)
        if (_search.isEmpty ||
            '${pane.title} ${pane.workspace}'.toLowerCase().contains(_search))
          pane,
    ];
    final ranks = {for (final (i, id) in widget.signals.keys.indexed) id: i};
    filtered.sort((a, b) {
      final rank = (ranks[a.id] ?? ranks.length).compareTo(
        ranks[b.id] ?? ranks.length,
      );
      if (rank != 0) return rank;
      final byWorkspace = a.workspace.compareTo(b.workspace);
      return byWorkspace == 0 ? a.title.compareTo(b.title) : byWorkspace;
    });
    final inset = widget.mobile ? 16.0 : 8.0;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(inset, widget.mobile ? 8 : 4, inset, 8),
          child: TpInput(
            key: const ValueKey('session-list-search'),
            decoration: InputDecoration(
              hintText: l.inboxSearch,
              prefixIcon: Icon(
                Icons.search_rounded,
                size: widget.mobile ? 20 : 17,
              ),
            ),
            onChanged: (value) =>
                setState(() => _search = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    widget.panes.isEmpty ? l.inboxNoSessions : l.inboxNoMatches,
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final pane = filtered[index];
                    final item = widget.signals[pane.id];
                    return Material(
                      color: widget.selectedId == pane.id
                          ? cs.primary.withValues(alpha: .12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        key: ValueKey('session-list-${pane.id}'),
                        onTap: widget.enabled
                            ? () => widget.onOpen(pane.id)
                            : null,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: widget.mobile ? 12 : 7,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                pane.chat
                                    ? Icons.forum_outlined
                                    : Icons.terminal,
                                size: 18,
                                color: cs.onSurfaceVariant,
                                semanticLabel: pane.chat
                                    ? l.newPaneModeChat
                                    : l.newPaneModeTerminal,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      pane.title,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: widget.mobile ? 15 : 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      pane.workspace,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (item != null) ...[
                                const SizedBox(width: 4),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: widget.mobile ? 100 : 16,
                                  ),
                                  child: SessionSignalBadge(
                                    item.signal,
                                    compact: !widget.mobile,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
