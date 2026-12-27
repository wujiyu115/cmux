import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../models/session_inbox_item.dart';
import 'session_signal_badge.dart';

/// Filters offered by the inbox chip strip.
enum InboxFilter { all, needsYou, unread, running }

/// Unread = needs you, or settled and not acknowledged yet. Running rows are
/// never unread unless they also need input.
bool sessionInboxIsUnread(SessionInboxItem item, Set<String> readKeys) =>
    item.needsInput || (!item.running && !readKeys.contains(item.eventKey));

/// Only settled rows may flip their read flag; pending/running never can.
bool sessionInboxCanToggleRead(SessionInboxItem item) =>
    !item.needsInput &&
    !item.running &&
    item.signal != SessionSignal.pending &&
    item.signal != SessionSignal.running;

bool _matchesFilter(
  InboxFilter filter,
  SessionInboxItem item,
  Set<String> reads,
) => switch (filter) {
  InboxFilter.all => true,
  InboxFilter.needsYou => item.needsInput,
  InboxFilter.unread => sessionInboxIsUnread(item, reads),
  InboxFilter.running => item.running,
};

String _inboxTimeLabel(String localeName, int atMs) {
  final time = DateTime.fromMillisecondsSinceEpoch(atMs);
  final now = DateTime.now();
  final sameDay =
      time.year == now.year && time.month == now.month && time.day == now.day;
  return DateFormat(sameDay ? 'Hm' : 'MMMd', localeName).format(time);
}

/// Compact Orca-style searchable session inbox for narrow desktop sidebars
/// (190–280px) and phone sheets (320–430px).
class SessionInboxPanel extends StatefulWidget {
  const SessionInboxPanel({
    super.key,
    required this.items,
    required this.mobile,
    required this.enabled,
    required this.readKeys,
    required this.onOpen,
    required this.onToggleRead,
    required this.onMarkAllRead,
    required this.onClearRead,
    this.selectedId,
  });

  final List<SessionInboxItem> items;
  final bool mobile;
  final bool enabled;
  final Set<String> readKeys;
  final ValueChanged<SessionInboxItem> onOpen;
  final ValueChanged<SessionInboxItem> onToggleRead;
  final VoidCallback onMarkAllRead;
  final VoidCallback onClearRead;
  final String? selectedId;

  @override
  State<SessionInboxPanel> createState() => _SessionInboxPanelState();
}

class _SessionInboxPanelState extends State<SessionInboxPanel> {
  final _searchController = TextEditingController();
  InboxFilter _filter = InboxFilter.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<SessionInboxItem> _visibleItems() {
    final query = _query.trim().toLowerCase();
    return widget.items
        .where((item) {
          if (!_matchesFilter(_filter, item, widget.readKeys)) return false;
          if (query.isEmpty) return true;
          return item.title.toLowerCase().contains(query) ||
              item.workspace.toLowerCase().contains(query);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleItems();
    final gap = widget.mobile ? 16.0 : 6.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildToolbar(context),
        _buildFilters(context),
        const Divider(height: 1),
        Expanded(
          child: visible.isEmpty
              ? _buildEmpty(context)
              : ListView.builder(
                  padding: EdgeInsets.symmetric(horizontal: gap, vertical: 6),
                  itemCount: visible.length,
                  itemBuilder: (c, i) => _buildRow(c, visible[i]),
                ),
        ),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final l = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final pad = widget.mobile ? 16.0 : 8.0;
    final buttonSize = widget.mobile ? kMinInteractiveDimension : 28.0;
    final iconSize = widget.mobile ? 22.0 : 16.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 8, widget.mobile ? 4 : pad, 4),
      child: Row(
        children: [
          Expanded(
            child: TpInput(
              controller: _searchController,
              enabled: widget.enabled,
              style: styles.sm,
              decoration: InputDecoration(
                hintText: l.inboxSearch,
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: widget.mobile ? 20 : 16,
                ),
                prefixIconConstraints: widget.mobile
                    ? null
                    : const BoxConstraints(minWidth: 30, minHeight: 30),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          const SizedBox(width: 2),
          TpIconButton(
            icon: Icons.done_all,
            tooltip: l.notificationMarkAllRead,
            size: buttonSize,
            iconSize: iconSize,
            color: cs.onSurfaceVariant,
            enabled: widget.enabled,
            onTap: widget.enabled ? widget.onMarkAllRead : null,
          ),
          TpIconButton(
            icon: Icons.delete_sweep_outlined,
            tooltip: l.inboxClearRead,
            size: buttonSize,
            iconSize: iconSize,
            color: cs.onSurfaceVariant,
            enabled: widget.enabled,
            onTap: widget.enabled ? widget.onClearRead : null,
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(BuildContext context) {
    final l = context.l10n;
    final entries = <(InboxFilter, String)>[
      (InboxFilter.all, l.inboxAll),
      (InboxFilter.needsYou, l.inboxNeedsYou),
      (InboxFilter.unread, l.inboxUnread),
      (InboxFilter.running, l.inboxRunning),
    ];
    // Keep every filter reachable with a mouse in the narrow desktop rail.
    if (!widget.mobile) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
        child: Wrap(
          spacing: 5,
          runSpacing: 4,
          children: [
            for (final (filter, label) in entries)
              _buildChip(context, filter, label),
          ],
        ),
      );
    }
    const pad = 16.0;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(pad, 2, pad, 6),
      child: Row(
        children: [
          for (final (filter, label) in entries)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _buildChip(context, filter, label),
            ),
        ],
      ),
    );
  }

  Widget _buildChip(BuildContext context, InboxFilter filter, String label) {
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final selected = _filter == filter;
    final count = widget.items
        .where((i) => _matchesFilter(filter, i, widget.readKeys))
        .length;
    final fg = selected ? cs.onSecondaryContainer : cs.onSurfaceVariant;
    return FilterChip(
      selected: selected,
      showCheckmark: false,
      visualDensity: widget.mobile
          ? VisualDensity.standard
          : VisualDensity.compact,
      materialTapTargetSize: widget.mobile
          ? MaterialTapTargetSize.padded
          : MaterialTapTargetSize.shrinkWrap,
      padding: widget.mobile
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      backgroundColor: cs.surfaceContainerHighest.withValues(alpha: 0.5),
      selectedColor: cs.secondaryContainer,
      side: BorderSide(
        color: selected
            ? cs.secondaryContainer
            : cs.outlineVariant.withValues(alpha: 0.6),
      ),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: widget.mobile
                ? TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: fg,
                  )
                : styles.xsMediumColored(fg),
          ),
          if (count > 0) ...[
            const SizedBox(width: 4),
            Text('$count', style: styles.xsColored(fg.withValues(alpha: 0.7))),
          ],
        ],
      ),
      onSelected: (_) => setState(() => _filter = filter),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final l = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final filtering = widget.items.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              filtering ? Icons.search_off : Icons.inbox_outlined,
              size: 28,
              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 8),
            Text(
              filtering ? l.inboxNoMatches : l.inboxEmpty,
              textAlign: TextAlign.center,
              style: TpTextStyles.of(context).smColored(cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, SessionInboxItem item) {
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final l = context.l10n;
    final unread = sessionInboxIsUnread(item, widget.readKeys);
    final selected = widget.selectedId == item.id;
    final canToggle = sessionInboxCanToggleRead(item);
    final isRead = widget.readKeys.contains(item.eventKey);
    final radius = BorderRadius.circular(8);
    final dotColor = item.needsInput ? cs.error : cs.primary;
    final time = item.atMs > 0 && item.atMs <= 8640000000000000
        ? _inboxTimeLabel(l.localeName, item.atMs)
        : null;
    final toggleSize = widget.mobile ? kMinInteractiveDimension : 26.0;
    final rowPad = widget.mobile ? 12.0 : 7.0;
    final titleStyle = unread
        ? styles.smSemiboldColored(cs.onSurface)
        : styles.smColored(cs.onSurface);
    final metaStyle = styles
        .xsColored(cs.onSurfaceVariant)
        .copyWith(fontSize: widget.mobile ? 13 : 11);

    return Padding(
      key: ValueKey('session-inbox-row-${item.id}'),
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected
            ? cs.primaryContainer.withValues(alpha: 0.55)
            : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.enabled ? () => widget.onOpen(item) : null,
          child: Padding(
            padding: EdgeInsets.fromLTRB(rowPad, rowPad, 2, rowPad),
            child: Row(
              children: [
                SizedBox(
                  width: 8,
                  child: unread
                      ? Container(
                          key: ValueKey('session-inbox-unread-${item.id}'),
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Tooltip(
                            message: item.chat
                                ? l.newPaneModeChat
                                : l.newPaneModeTerminal,
                            child: Icon(
                              item.chat ? Icons.forum_outlined : Icons.terminal,
                              size: widget.mobile ? 17 : 14,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: widget.mobile
                                  ? titleStyle.copyWith(fontSize: 15)
                                  : titleStyle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      LayoutBuilder(
                        builder: (context, box) => Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.workspace,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: metaStyle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: widget.mobile ? 95 : 16,
                              ),
                              child: Semantics(
                                label: sessionSignalLabel(l, item.signal),
                                child: SessionSignalBadge(
                                  item.signal,
                                  compact: !widget.mobile || box.maxWidth < 190,
                                ),
                              ),
                            ),
                            if (time != null) ...[
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 42),
                                child: Text(
                                  time,
                                  style: metaStyle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (canToggle)
                  TpIconButton(
                    icon: isRead
                        ? Icons.mark_email_unread_outlined
                        : Icons.mark_email_read_outlined,
                    tooltip: isRead ? l.inboxMarkUnread : l.inboxMarkRead,
                    size: toggleSize,
                    iconSize: 15,
                    color: cs.onSurfaceVariant,
                    enabled: widget.enabled,
                    onTap: widget.enabled
                        ? () => widget.onToggleRead(item)
                        : null,
                  )
                else
                  SizedBox(width: toggleSize),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
