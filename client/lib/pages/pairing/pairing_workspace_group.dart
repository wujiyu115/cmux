import 'package:flutter/material.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/pairing/pairing_client.dart';
import '../../theme/app_fonts.dart';
import '../../utils/ui/app_keys.dart';
import 'mobile_chrome.dart';
import 'pairing_node_row.dart';

/// One workspace and its terminals, as a collapsible row in the desktop detail
/// list: chevron, folder, name, and the terminal count at the trailing edge
/// (with a liveness dot), following the reference's tree.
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
  });

  final PairingWorkspaceNode workspace;
  final String search;
  final bool offline;
  final bool pinned;
  final VoidCallback? onPin;
  final String? activatingKey;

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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final workspace = widget.workspace;
    final liveCount = workspace.panes.where((n) => n.live).length;

    final matched =
        widget.search.isNotEmpty &&
        !workspace.title.toLowerCase().contains(widget.search);
    final open = _expanded || matched;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: mobileCardColor(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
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
    required this.pinned,
    required this.onPin,
    required this.onTap,
    required this.onLongPress,
  });

  final PairingWorkspaceNode workspace;
  final bool expanded;
  final int liveCount;
  final bool pinned;
  final VoidCallback? onPin;
  final VoidCallback onTap;

  /// Long-press opens the delete-workspace sheet; tap stays expand/collapse.
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = workspace.panes.length;

    return InkWell(
      key: AppKeys.pairingWorkspaceHeader(workspace.workspaceId),
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.only(left: 12, right: 4),
          child: Row(
            children: [
              AnimatedRotation(
                turns: expanded ? 0.25 : 0,
                duration: const Duration(milliseconds: 160),
                child: Icon(
                  Icons.chevron_right,
                  size: 17,
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                expanded ? Icons.folder_open_rounded : Icons.folder_outlined,
                size: 21,
                color: expanded ? cs.primary : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  workspace.title.isEmpty
                      ? workspace.workspaceId
                      : workspace.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (liveCount > 0) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: mobileOnlineColor(context),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                '$total',
                style: appMonoTextStyle(
                  context,
                  fontSize: 12,
                  color: cs.onSurfaceVariant,
                ),
              ),
              if (onPin != null)
                IconButton(
                  tooltip: pinned
                      ? context.l10n.mobileUnpinWorkspace
                      : context.l10n.mobilePinWorkspace,
                  onPressed: onPin,
                  constraints: const BoxConstraints.tightFor(
                    width: 44,
                    height: 46,
                  ),
                  iconSize: 18,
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

class _Body extends StatelessWidget {
  const _Body({
    required this.workspace,
    required this.activatingKey,
    required this.onOpenNode,
    required this.onDeleteNode,
    required this.selectedCatalogId,
    required this.onNewChat,
    required this.search,
  });
  final String search;

  final PairingWorkspaceNode workspace;
  final String? activatingKey;
  final String? selectedCatalogId;
  final VoidCallback? onNewChat;
  final ValueChanged<PairingSessionNode> onOpenNode;
  final ValueChanged<PairingSessionNode> onDeleteNode;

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
                    minimumSize: const Size(0, 48),
                    maximumSize: Size.infinite,
                    foregroundColor: cs.primary,
                  ),
                  onPressed: activatingKey == null ? onNewChat : null,
                  icon: activatingKey == 'launch:${workspace.workspaceId}'
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_comment_outlined, size: 17),
                  label: Text(l10n.mobileNewChat),
                ),
              TextButton.icon(
                key: AppKeys.pairingOpenTerminalButton(workspace.workspaceId),
                style: TextButton.styleFrom(
                  foregroundColor: cs.onSurface,
                  minimumSize: const Size(0, 48),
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
                icon: const Icon(Icons.terminal_rounded, size: 18),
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
