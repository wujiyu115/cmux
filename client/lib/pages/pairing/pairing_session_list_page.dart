import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/pairing_client_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/session_inbox_item.dart';
import '../../widgets/notification/session_navigation.dart';
import '../../services/pairing/pairing_client.dart';
import '../../theme/app_fonts.dart';
import '../../utils/ui/app_keys.dart';
import 'mobile_chrome.dart';
import 'mobile_layout.dart';
import 'pairing_delete_sheet.dart';
import 'pairing_reconnect_strip.dart';
import 'paired_new_tab.dart';
import 'pairing_new_group_sheet.dart';
import 'pairing_new_workspace_sheet.dart';
import 'pairing_tablet_layout.dart';
import 'pairing_workspace_group.dart';

part 'pairing_workspace_tree.dart';

/// A paired desktop's workspace tree, in the reference's detail-screen shape:
/// circular back / more chips, an oversized host title, liveness under it, then
/// the workspace rows. The bottom bar carries the real controls this screen has
/// — an online-only filter, workspace search, and the create action.
///
/// Every workspace is listed (including dormant ones); tapping a workspace
/// unfolds its terminals, tapping a terminal opens its live mirror.
class PairingSessionListPage extends StatefulWidget {
  const PairingSessionListPage({super.key, this.embedded = false});

  /// Rendered as [PairingTabletShell]'s sidebar rather than as the whole screen.
  ///
  /// Only the page title scales down: the prototype's 30pt title is sized for a
  /// 393pt column and, in a 336pt sidebar, crowds the workspace rows it heads.
  /// Everything else — bottom bar, search, long-press actions — is the same
  /// phone furniture and keeps the phone measurements.
  final bool embedded;

  @override
  State<PairingSessionListPage> createState() => _PairingSessionListPageState();
}

class _PairingSessionListPageState extends State<PairingSessionListPage> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  bool _onlineOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PairingClientCubit, PairingClientState>(
      buildWhen: (a, b) =>
          !identical(a.workspaces, b.workspaces) ||
          !identical(a.groups, b.groups) ||
          !identical(a.pendingChats, b.pendingChats) ||
          !identical(a.activities, b.activities) ||
          !identical(a.targets, b.targets) ||
          !identical(a.pairedDesktops, b.pairedDesktops) ||
          a.connectGeneration != b.connectGeneration ||
          a.activeCatalogId != b.activeCatalogId ||
          a.activeHostName != b.activeHostName ||
          a.activatingKey != b.activatingKey ||
          a.reconnecting != b.reconnecting ||
          a.phase != b.phase,
      builder: (context, state) {
        final l10n = context.l10n;
        final cubit = context.read<PairingClientCubit>();
        final visible = _visibleWorkspaces(state);
        final recent = cubit.recentPane;
        final pending = state.pendingPanes;
        final panes = <InboxPane>[
          for (final ws in state.workspaces)
            for (final pane in ws.panes)
              if (pane.live && (pane.catalogId?.isNotEmpty ?? false))
                (
                  id: pane.catalogId!,
                  workspaceId: ws.workspaceId,
                  workspace: ws.title,
                  title: pane.title.isEmpty
                      ? (pane.isChat
                            ? l10n.newPaneModeChat
                            : l10n.newPaneModeTerminal)
                      : pane.title,
                  chat: pane.isChat,
                ),
        ];
        final items = SessionInboxItem.collect(
          panes: panes,
          pending: state.reconnecting ? const {} : state.pendingChats,
          activities: state.activityFeed.map((e) => e.entry),
        );
        final signals = {for (final item in items) item.id: item};
        final livePanes = panes.length;
        final liveWorkspaces = state.workspaces
            .where((w) => w.panes.any((p) => p.live))
            .length;
        return Scaffold(
          key: AppKeys.pairingSessionListPage,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TopBar(
                  onBack: cubit.cancel,
                  onMore: () => _showMoreMenu(context, cubit),
                  state: state,
                  livePanes: livePanes,
                ),
                if (!widget.embedded || state.activeCatalogId == null)
                  PairingReconnectStrip(cubit: cubit),
                Expanded(
                  child: SessionNavigation(
                    mobile: true,
                    inbox: cubit.sessionInbox,
                    panes: panes,
                    items: items,
                    enabled: !state.reconnecting && state.activatingKey == null,
                    selectedId: state.activeCatalogId,
                    onOpen: (pane) =>
                        _openLive(cubit, pane, state.connectGeneration),
                    workspaces: Column(
                      children: [
                        Expanded(
                          child: RefreshIndicator(
                            onRefresh: cubit.refreshWorkspaces,
                            child: CustomScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              slivers: [
                                SliverPadding(
                                  padding: EdgeInsets.fromLTRB(
                                    MobileLayout.gutter,
                                    MobileLayout.smallGap,
                                    MobileLayout.gutter,
                                    0,
                                  ),
                                  sliver: SliverList.list(
                                    children: [
                                      if (pending.isNotEmpty && _query.isEmpty)
                                        ListTile(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: MobileLayout.inset,
                                              ),
                                          leading: Badge.count(
                                            count: pending.length,
                                            child: const Icon(
                                              Icons.pending_actions,
                                            ),
                                          ),
                                          title: Text(
                                            l10n.chatPendingTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            pending.first.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                          ),
                                          onTap: () =>
                                              _reviewPending(cubit, pending),
                                        ),
                                      if (recent != null &&
                                          state.activeCatalogId == null &&
                                          _query.isEmpty)
                                        Card.filled(
                                          color: mobileCardColor(context),
                                          margin: const EdgeInsets.only(
                                            bottom: MobileLayout.gap,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              MobileLayout.radius,
                                            ),
                                          ),
                                          child: ListTile(
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  horizontal:
                                                      MobileLayout.inset,
                                                ),
                                            leading: Icon(
                                              Icons.history_rounded,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                            ),
                                            title: Text(
                                              recent.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            subtitle: Text(
                                              l10n.mobileResumePane,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            trailing: const Icon(
                                              Icons.arrow_forward_rounded,
                                              size: 20,
                                            ),
                                            enabled: !state.reconnecting,
                                            onTap: () =>
                                                cubit.activateAndOpen(recent),
                                          ),
                                        ),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${l10n.pairingWorkspaces}  ${visible.length}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                            ),
                                          ),
                                          _FilterButton(
                                            active: _onlineOnly,
                                            compact: widget.embedded,
                                            badgeCount: liveWorkspaces,
                                            onTap: () => setState(
                                              () => _onlineOnly = !_onlineOnly,
                                            ),
                                          ),
                                        ],
                                      ),
                                      SizedBox(height: MobileLayout.smallGap),
                                      if (state.workspaces.isEmpty)
                                        _EmptyNotice(
                                          text: l10n.pairingNoWorkspaces,
                                        )
                                      else if (visible.isEmpty)
                                        _EmptyNotice(
                                          text:
                                              l10n.pairingNoMatchingWorkspaces,
                                        ),
                                    ],
                                  ),
                                ),
                                SliverPadding(
                                  padding: const EdgeInsets.fromLTRB(
                                    MobileLayout.gutter,
                                    0,
                                    MobileLayout.gutter,
                                    MobileLayout.sectionGap,
                                  ),
                                  sliver: _WorkspaceTree(
                                    workspaces: visible,
                                    groups: state.groups,
                                    pinned: cubit.pinnedWorkspaceIds,
                                    search: _query.trim().isNotEmpty,
                                    tile: (ws, pinned) => _workspaceTile(
                                      context,
                                      state,
                                      ws,
                                      cubit,
                                      pinned,
                                      signals,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            MobileLayout.gutter,
                            MobileLayout.smallGap,
                            MobileLayout.gutter,
                            MobileLayout.gap,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _SearchPill(
                                  controller: _search,
                                  query: _query,
                                  onChanged: (value) =>
                                      setState(() => _query = value),
                                ),
                              ),
                              const SizedBox(width: 10),
                              AbsorbPointer(
                                absorbing: state.reconnecting,
                                child: _CreateButton(
                                  onTap: () =>
                                      _openCreateMenu(context, cubit, state),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Search matches workspace names and their terminal titles; the online-only
  /// filter keeps workspaces that have at least one live pane.
  List<PairingWorkspaceNode> _visibleWorkspaces(PairingClientState state) {
    final query = _query.trim().toLowerCase();
    return [
      for (final workspace in state.workspaces)
        if ((!_onlineOnly || workspace.panes.any((p) => p.live)) &&
            (query.isEmpty ||
                workspace.title.toLowerCase().contains(query) ||
                workspace.panes.any(
                  (p) => p.title.toLowerCase().contains(query),
                )))
          workspace,
    ];
  }

  Future<bool> _openLive(
    PairingClientCubit cubit,
    InboxPane target,
    int generation,
  ) async {
    final state = cubit.state;
    if (state.reconnecting ||
        state.connectGeneration != generation ||
        state.activatingKey != null) {
      return false;
    }
    final pane = state.workspaces
        .where((ws) => ws.workspaceId == target.workspaceId)
        .expand((ws) => ws.panes)
        .where((p) => p.live && p.catalogId == target.id)
        .firstOrNull;
    if (pane == null) return false;
    if (state.pendingChats.contains(target.id)) {
      await _reviewPending(cubit, [pane]);
    } else {
      await cubit.activateAndOpen(pane);
    }
    return !cubit.isClosed &&
        generation == cubit.state.connectGeneration &&
        !cubit.state.reconnecting &&
        cubit.state.activeCatalogId == target.id;
  }

  Future<void> _reviewPending(
    PairingClientCubit cubit,
    List<PairingSessionNode> panes,
  ) async {
    final generation = cubit.state.connectGeneration;
    final id = panes.length == 1
        ? panes.single.catalogId
        : await showModalBottomSheet<String>(
            context: context,
            useSafeArea: true,
            builder: (context) =>
                BlocBuilder<PairingClientCubit, PairingClientState>(
                  bloc: cubit,
                  builder: (context, state) {
                    final active = state.pendingPanes;
                    final names = {
                      for (final w in state.workspaces) w.workspaceId: w.title,
                    };
                    if (active.isEmpty ||
                        state.connectGeneration != generation) {
                      return SafeArea(
                        child: CloseButton(
                          onPressed: () => Navigator.pop(context),
                        ),
                      );
                    }
                    return SafeArea(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: active.length,
                        itemBuilder: (context, i) {
                          final pane = active[i];
                          return ListTile(
                            leading: const Icon(Icons.pending_actions),
                            title: Text(
                              pane.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              names[pane.workspaceId] ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => Navigator.pop(context, pane.catalogId),
                          );
                        },
                      ),
                    );
                  },
                ),
          );
    if (!mounted || id == null || generation != cubit.state.connectGeneration) {
      return;
    }
    final pane = cubit.state.pendingPanes
        .where((p) => p.catalogId == id)
        .firstOrNull;
    if (pane == null) return;
    await cubit.activateAndOpen(pane);
    if (cubit.isClosed) return;
    if (!pane.isChat &&
        cubit.state.activeCatalogId == id &&
        cubit.state.pendingChats.contains(id) &&
        cubit.state.connectGeneration == generation) {
      try {
        await cubit.workbench(id, 'view', {'mode': 'chat'});
      } on Object {
        // The normal terminal mirror remains available if the dialog expired.
      }
    }
  }

  void _showMoreMenu(BuildContext context, PairingClientCubit cubit) {
    final l10n = context.l10n;
    showModalBottomSheet<void>(
      context: context,
      // Tablet: a one-row sheet spanning 1366pt reads as a toolbar, so cap and
      // let BottomSheet centre it. A phone passes its own width (a no-op).
      constraints: BoxConstraints(
        maxWidth: PairingTabletLayout.sheetMaxWidthFor(context),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (cubit.state.activeHostUrl case final url?)
              ListTile(
                leading: const Icon(Icons.lan_outlined),
                title: Text(l10n.pairingLanLabel),
                subtitle: SelectableText(url),
              ),
            ListTile(
              leading: const Icon(Icons.refresh, size: 22),
              title: Text(l10n.pairingRefresh),
              onTap: () {
                Navigator.of(sheetContext).pop();
                cubit.refreshWorkspaces();
              },
            ),
            ListTile(
              leading: const Icon(Icons.link_off, size: 22),
              title: Text(l10n.pairingDisconnect),
              onTap: () {
                Navigator.of(sheetContext).pop();
                cubit.cancel();
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Bottom-sheet menu: create a workspace or a group. Both flows run on the
  /// desktop over the pairing channel.
  void _openCreateMenu(
    BuildContext context,
    PairingClientCubit cubit,
    PairingClientState state,
  ) {
    final l10n = context.l10n;
    final groups = state.groups;
    final targets = state.targets;
    showModalBottomSheet<void>(
      context: context,
      constraints: BoxConstraints(
        maxWidth: PairingTabletLayout.sheetMaxWidthFor(context),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined, size: 22),
              title: Text(l10n.pairingNewWorkspace),
              onTap: () {
                Navigator.of(sheetContext).pop();
                showPairingNewWorkspaceSheet(context, cubit, groups, targets);
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_special_outlined, size: 22),
              title: Text(l10n.pairingNewGroup),
              onTap: () {
                Navigator.of(sheetContext).pop();
                showPairingNewGroupSheet(context, cubit, groups);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _workspaceTile(
    BuildContext context,
    PairingClientState state,
    PairingWorkspaceNode ws,
    PairingClientCubit cubit,
    bool pinned,
    Map<String, SessionInboxItem> signals,
  ) {
    return PairingWorkspaceGroup(
      signals: signals,
      key: ValueKey(ws.workspaceId),
      pinned: pinned,
      onPin: () async {
        final ok = await cubit.toggleWorkspacePin(ws.workspaceId);
        if (!ok && context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(context.l10n.mobilePinFailed)));
        }
      },
      search: _query.trim().toLowerCase(),
      offline: state.reconnecting,
      workspace: ws,
      activatingKey: state.activatingKey,
      // Which terminal the right pane is showing. On a phone the list is gone
      // while mirroring, so this only matters in the tablet sidebar — where it
      // is the only cue that a row is "open" rather than just tapped.
      selectedCatalogId: state.activeCatalogId,
      onOpenNode: (node) async {
        final item = signals[node.catalogId];
        if (item == null || !node.live) {
          await cubit.activateAndOpen(node);
          return;
        }
        final opened = await _openLive(cubit, (
          id: item.id,
          workspaceId: item.workspaceId,
          workspace: item.workspace,
          title: item.title,
          chat: item.chat,
        ), state.connectGeneration);
        if (opened && !cubit.isClosed) cubit.sessionInbox.markRead(item);
      },
      onNewChat: () async {
        final launch = await showPairedNewTab(context, cubit);
        if (!context.mounted || launch == null) return;
        final ok = await cubit.launchPane(ws.workspaceId, launch);
        if (!ok && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.mobileWorkbenchFailed)),
          );
        }
      },
      // Long-press is the destructive affordance: tap keeps its meaning, so
      // nothing accidental can delete a workspace.
      onDeleteWorkspace: (workspace) =>
          showPairingDeleteWorkspaceSheet(context, cubit, workspace),
      onDeleteNode: (node) =>
          showPairingCloseTerminalSheet(context, cubit, node),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.onBack,
    required this.onMore,
    required this.state,
    required this.livePanes,
  });
  final PairingClientState state;
  final int livePanes;

  final VoidCallback onBack;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MobileLayout.gutter,
        MobileLayout.smallGap,
        MobileLayout.gutter,
        4,
      ),
      child: Row(
        children: [
          MobileRoundButton(
            icon: Icons.arrow_back,
            tooltip: context.l10n.back,
            onTap: onBack,
            size: MobileLayout.touch,
            iconSize: 20,
          ),
          SizedBox(width: MobileLayout.gap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final name =
                        state.activeHostName ??
                        context.l10n.pairingDesktopFallback;
                    return Tooltip(
                      message: name,
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: constraints.maxWidth < 180 ? 18 : 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 7,
                      color: state.reconnecting
                          ? Theme.of(context).colorScheme.tertiary
                          : mobileOnlineColor(context),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        state.reconnecting
                            ? context.l10n.mobileReconnecting
                            : '${context.l10n.pairingConnectedBadge} · ${context.l10n.mobileLivePanes(livePanes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: MobileLayout.smallGap),
          MobileRoundButton(
            key: AppKeys.pairingWorkspaceMoreButton,
            icon: Icons.more_horiz,
            tooltip: context.l10n.moreActions,
            onTap: onMore,
            size: MobileLayout.touch,
          ),
        ],
      ),
    );
  }
}

class _EmptyNotice extends StatelessWidget {
  const _EmptyNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// The detail screen's floating control strip: online-only filter, workspace
/// search, and the create action. Mirrors the reference bottom bar, with real
/// behaviour behind each control instead of decorative slots.

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.active,
    required this.badgeCount,
    required this.compact,
    required this.onTap,
  });

  final bool active;
  final int badgeCount;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      toggled: active,
      label: compact ? context.l10n.pairingOnlyOnline : null,
      button: true,
      child: InkWell(
        key: AppKeys.pairingOnlineOnlyToggle,
        borderRadius: BorderRadius.circular(MobileLayout.radius),
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          constraints: const BoxConstraints(minHeight: MobileLayout.touch),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: active ? cs.primaryContainer : null,
            borderRadius: BorderRadius.circular(MobileLayout.radius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active ? Icons.check_circle_outline : Icons.filter_list,
                size: 20,
                color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
              ),
              SizedBox(width: MobileLayout.smallGap / 2),
              Text(
                compact
                    ? '$badgeCount'
                    : '${context.l10n.pairingOnlyOnline}  $badgeCount',
                style: TextStyle(
                  fontSize: 13,
                  color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({
    required this.controller,
    required this.query,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: MobileLayout.touch,
      padding: EdgeInsetsDirectional.only(
        start: MobileLayout.gutter,
        end: query.isEmpty ? MobileLayout.gutter : 0,
      ),
      decoration: BoxDecoration(
        color: mobileCardColor(context),
        borderRadius: BorderRadius.circular(MobileLayout.touch / 2),
        border: Border.all(color: mobileHairlineColor(context)),
      ),
      child: Row(
        children: [
          Icon(Icons.search, size: 20, color: cs.onSurfaceVariant),
          SizedBox(width: MobileLayout.smallGap),
          Expanded(
            child: TextField(
              key: AppKeys.pairingWorkspaceSearchField,
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: 15, color: cs.onSurface),
              // The global input theme is an outlined, filled control; the pill
              // supplies both, so every state border must be switched off or a
              // focus ring is painted inside the pill.
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                hintText: context.l10n.pairingSearchWorkspaces,
                hintStyle: TextStyle(
                  fontSize: 15,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.85),
                ),
              ),
            ),
          ),
          if (query.isNotEmpty)
            InkWell(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              borderRadius: BorderRadius.circular(24),
              child: SizedBox.square(
                dimension: MobileLayout.touch,
                child: Icon(
                  Icons.cancel,
                  size: 20,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CreateButton extends StatelessWidget {
  const _CreateButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: context.l10n.pairingCreate,
      child: Material(
        color: cs.primary,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: AppKeys.pairingWorkspaceCreateButton,
          onTap: onTap,
          child: SizedBox(
            width: MobileLayout.touch,
            height: MobileLayout.touch,
            child: Icon(Icons.add, size: 24, color: cs.onPrimary),
          ),
        ),
      ),
    );
  }
}

/// A collapsible section grouping workspaces under a group label. A null [title]
/// renders the "ungrouped" label.
class _GroupSection extends StatelessWidget {
  const _GroupSection({
    super.key,
    required this.title,
    required this.count,
    required this.expanded,
    required this.onTap,
  });

  final String? title;
  final int count;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final label = title ?? context.l10n.workspaceNavUngrouped;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: MobileLayout.touch),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 4,
            vertical: MobileLayout.smallGap,
          ),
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
              SizedBox(width: MobileLayout.smallGap),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: cs.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: MobileLayout.smallGap),
              Text(
                '$count',
                style: appMonoTextStyle(
                  context,
                  fontSize: 13,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
