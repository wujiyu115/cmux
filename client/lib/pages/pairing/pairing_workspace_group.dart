import 'package:flutter/material.dart';

import '../../l10n/l10n_extensions.dart';
import '../../models/session_inbox_item.dart';
import '../../services/pairing/pairing_client.dart';
import '../../theme/app_fonts.dart';
import '../../utils/ui/app_keys.dart';
import '../../widgets/notification/session_signal_badge.dart';
import 'mobile_chrome.dart';
import 'mobile_layout.dart';
import 'pairing_node_row.dart';

/// One workspace and its terminals, as a collapsible row in the desktop detail
/// list: chevron, folder, name, activity counters at the trailing edge and the
/// nested pane rows underneath — a compact, Orca-like tree.
///
/// Hand-rolled rather than [TpDisclosure] / [ExpansionTile]: the children must
/// stay unmounted while collapsed so a busy desktop does not build every pane on
/// each expand toggle.
class PairingWorkspaceGroup extends StatefulWidget {
  const PairingWorkspaceGroup({
    super.key,
    required this.workspace,
    required this.activatingKey,
    required this.onOpenNode,
    required this.onDeleteWorkspace,
    this.onNewChat,
    required this.onDeleteNode,
    this.selectedCatalogId,
    this.search = '',
    this.offline = false,
    this.pinned = false,
    this.onPin,
    this.signals = const {},
  });

  final PairingWorkspaceNode workspace;
  final String search;
  final bool offline;
  final bool pinned;
  final VoidCallback? onPin;

  /// Node key of the pane (or `launch:<workspaceId>`) the host is waking.
  final String? activatingKey;

  /// Latest inbox signal per pane, keyed by `catalogId`. Absent entries mean
  /// "nothing to report" for that pane; the workspace header aggregates them so
  /// a collapsed workspace still advertises a pane waiting for the reader.
  final Map<String, SessionInboxItem> signals;

  /// Catalog id of the terminal the tablet sidebar's right pane is mirroring, if
  /// it belongs to this workspace. Only ever set in the two-pane layout.
  final String? selectedCatalogId;
  final ValueChanged<PairingSessionNode> onOpenNode;

  /// Long-press on the workspace header — opens the delete-workspace sheet.
  final ValueChanged<PairingWorkspaceNode> onDeleteWorkspace;
  final VoidCallback? onNewChat;

  /// Long-press on a terminal row — opens the close-pane sheet.
  final ValueChanged<PairingSessionNode> onDeleteNode;

  @override
  State<PairingWorkspaceGroup> createState() => _PairingWorkspaceGroupState();
}

class _PairingWorkspaceGroupState extends State<PairingWorkspaceGroup>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => _expanded;

  @override
  void initState() {
    super.initState();
    final selected = widget.selectedCatalogId;
    _expanded =
        selected != null &&
        widget.workspace.panes.any((p) => p.catalogId == selected);
  }

  /// Collapsed on open, regardless of how many panes the workspace has.
  ///
  /// Auto-expanding every workspace with a live pane made the list unusable on a
  /// phone: a desktop with a handful of busy workspaces opened to screens of
  /// terminal rows, and the workspace the reader came for was scrolled off.
  bool _expanded = false;

  /// A mirror opened from *outside* the tree — a forwarded agent notice, a
  /// reconnect that resumed a pane — must not leave its row hidden in a
  /// collapsed workspace: the sidebar is the only place that says what the right
  /// pane is showing. Expanding on a selection change (rather than deriving
  /// `expanded` from the selection) keeps a manual collapse while mirroring.
  @override
  void didUpdateWidget(PairingWorkspaceGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = widget.selectedCatalogId;
    if (selected == null || selected == oldWidget.selectedCatalogId) return;
    if (widget.workspace.panes.any((pane) => pane.catalogId == selected)) {
      _expanded = true;
      updateKeepAlive();
    }
  }

  /// Signal for a pane row, or null when the pane is gone / not live / quiet.
  SessionSignal? _signalFor(PairingSessionNode pane) {
    if (!pane.live) return null;
    final catalogId = pane.catalogId;
    if (catalogId == null) return null;
    return widget.signals[catalogId]?.signal;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final workspace = widget.workspace;

    var liveCount = 0;
    var needsInput = 0;
    var running = 0;
    for (final pane in workspace.panes) {
      if (!pane.live) continue;
      liveCount++;
      final catalogId = pane.catalogId;
      if (catalogId == null) continue;
      final item = widget.signals[catalogId];
      if (item == null) continue;
      if (item.needsInput) needsInput++;
      if (item.running) running++;
    }

    final matched =
        widget.search.isNotEmpty &&
        !workspace.title.toLowerCase().contains(widget.search);
    final open = _expanded || matched;
    return Padding(
      padding: const EdgeInsets.only(bottom: MobileLayout.gap),
      child: Material(
        color: mobileCardColor(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MobileLayout.radius),
          side: BorderSide(color: mobileHairlineColor(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Summary(
              workspace: workspace,
              expanded: open,
              liveCount: liveCount,
              needsInput: needsInput,
              running: running,
              pinned: widget.pinned,
              onPin: widget.onPin,
              onTap: () {
                setState(() => _expanded = !_expanded);
                updateKeepAlive();
              },
              onLongPress: () {
                if (!widget.offline) widget.onDeleteWorkspace(workspace);
              },
            ),
            if (open)
              AbsorbPointer(
                absorbing: widget.offline,
                child: _Body(
                  search: matched ? widget.search : '',
                  workspace: workspace,
                  activatingKey: widget.activatingKey,
                  selectedCatalogId: widget.selectedCatalogId,
                  onOpenNode: widget.onOpenNode,
                  onDeleteNode: widget.onDeleteNode,
                  onNewChat: widget.onNewChat,
                  signalFor: _signalFor,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.workspace,
    required this.expanded,
    required this.liveCount,
    required this.needsInput,
    required this.running,
    required this.pinned,
    required this.onPin,
    required this.onTap,
    required this.onLongPress,
  });

  final PairingWorkspaceNode workspace;
  final bool expanded;
  final int liveCount;
  final int needsInput;
  final int running;
  final bool pinned;
  final VoidCallback? onPin;
  final VoidCallback onTap;

  /// Long-press opens the delete-workspace sheet; tap stays expand/collapse.
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = workspace.panes.length;
    final title = workspace.title.isEmpty
        ? workspace.workspaceId
        : workspace.title;

    return InkWell(
      key: AppKeys.pairingWorkspaceHeader(workspace.workspaceId),
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: MobileLayout.row),
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 4),
          child: Row(
            children: [
              AnimatedRotation(
                turns: expanded ? 0.25 : 0,
                duration: const Duration(milliseconds: 160),
                child: Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                expanded ? Icons.folder_open_rounded : Icons.folder_outlined,
                size: 22,
                color: expanded ? cs.primary : cs.onSurfaceVariant,
              ),
              SizedBox(width: MobileLayout.smallGap),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
              ),
              SizedBox(width: MobileLayout.smallGap),
              _HeaderCounters(
                liveCount: liveCount,
                needsInput: needsInput,
                running: running,
                total: total,
              ),
              if (onPin != null)
                IconButton(
                  tooltip: pinned
                      ? context.l10n.mobileUnpinWorkspace
                      : context.l10n.mobilePinWorkspace,
                  onPressed: onPin,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: MobileLayout.touch,
                    height: MobileLayout.touch,
                  ),
                  iconSize: 20,
                  color: pinned ? cs.primary : cs.onSurfaceVariant,
                  icon: Icon(
                    pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Trailing activity cluster of a workspace row: the needs-input count (the one
/// thing worth interrupting a reader for, visible even when the workspace is
/// collapsed), a compact running indicator and the pane count.
///
/// Scaled at most 1.3× : these are counters, not reading text — letting them
/// follow a 2–3× system scale would push the workspace title out of a 250dp
/// row. Full-size meaning is preserved in the semantics labels.
class _HeaderCounters extends StatelessWidget {
  const _HeaderCounters({
    required this.liveCount,
    required this.needsInput,
    required this.running,
    required this.total,
  });

  final int liveCount;
  final int needsInput;
  final int running;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final online = mobileOnlineColor(context);
    final ink = cs.brightness == Brightness.dark ? Colors.white : Colors.black;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (needsInput > 0) ...[
            Semantics(
              label:
                  '${sessionSignalLabel(l10n, SessionSignal.pending)} '
                  '$needsInput',
              excludeSemantics: true,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 16),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cs.error,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$needsInput',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (running > 0)
            Semantics(
              label:
                  '${sessionSignalLabel(l10n, SessionSignal.running)} '
                  '$running',
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _OnlineDot(color: online),
                  const SizedBox(width: 3),
                  Text(
                    '$running',
                    maxLines: 1,
                    style: appMonoTextStyle(
                      context,
                      fontSize: 11,
                      height: 1.1,
                      color: online,
                    ),
                  ),
                ],
              ),
            )
          else if (liveCount > 0)
            _OnlineDot(color: online),
          if (total > 0) ...[
            const SizedBox(width: 6),
            Text(
              '$total',
              maxLines: 1,
              style: appMonoTextStyle(
                context,
                fontSize: 11.5,
                height: 1.1,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OnlineDot extends StatelessWidget {
  const _OnlineDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.workspace,
    required this.activatingKey,
    required this.onOpenNode,
    required this.onDeleteNode,
    required this.selectedCatalogId,
    required this.onNewChat,
    required this.search,
    required this.signalFor,
  });
  final String search;

  final PairingWorkspaceNode workspace;
  final String? activatingKey;
  final String? selectedCatalogId;
  final VoidCallback? onNewChat;
  final ValueChanged<PairingSessionNode> onOpenNode;
  final ValueChanged<PairingSessionNode> onDeleteNode;
  final SessionSignal? Function(PairingSessionNode) signalFor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 1, color: mobileHairlineColor(context)),
        for (final pane in workspace.panes.where(
          (p) => search.isEmpty || p.title.toLowerCase().contains(search),
        ))
          PairingNodeRow(
            node: pane,
            busy: activatingKey == pane.nodeKey,
            selected:
                selectedCatalogId != null &&
                selectedCatalogId == pane.catalogId,
            signal: signalFor(pane),
            onTap: () => onOpenNode(pane),
            onLongPress: () => onDeleteNode(pane),
          ),
        if (workspace.panes.isNotEmpty)
          Divider(height: 1, color: mobileHairlineColor(context)),
        LayoutBuilder(
          builder: (context, box) {
            final stacked =
                box.maxWidth < 282 ||
                MediaQuery.textScalerOf(context).scale(13) > 16;
            final actions = <Widget>[
              if (onNewChat != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, MobileLayout.touch),
                    maximumSize: Size.infinite,
                    foregroundColor: cs.primary,
                  ),
                  onPressed: activatingKey == null ? onNewChat : null,
                  icon: activatingKey == 'launch:${workspace.workspaceId}'
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add, size: 20),
                  label: Text(l10n.newTabTitle),
                ),
              TextButton.icon(
                key: AppKeys.pairingOpenTerminalButton(workspace.workspaceId),
                style: TextButton.styleFrom(
                  foregroundColor: cs.onSurface,
                  minimumSize: const Size(0, MobileLayout.touch),
                  maximumSize: Size.infinite,
                ),
                onPressed: activatingKey == null
                    ? () => onOpenNode(
                        PairingSessionNode(
                          workspaceId: workspace.workspaceId,
                          title: workspace.title,
                          subtitle: '',
                          live: false,
                        ),
                      )
                    : null,
                icon: const Icon(Icons.terminal_rounded, size: 20),
                label: Text(
                  workspace.panes.isEmpty
                      ? l10n.pairingOpenTerminalHere
                      : l10n.pairingNewTerminalHere,
                ),
              ),
            ];
            return stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: actions,
                  )
                : Row(
                    children: [
                      for (final action in actions) Expanded(child: action),
                    ],
                  );
          },
        ),
      ],
    );
  }
}
