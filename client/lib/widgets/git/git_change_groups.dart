import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/git_status.dart';
import '../../models/layout_preferences.dart';
import '../../services/git/git_changes_visible_rows.dart';
import 'git_change_folder_tile.dart';
import 'git_change_group_model.dart';
import 'git_change_group_tile.dart';
import 'git_change_group_toolbar.dart';
import '../../services/git/git_patch_service.dart';
import 'git_change_tile.dart';
import 'git_patch_dialog.dart';

/// Grouped git changes list for the desktop Source Control panel.
///
/// Sections are ordered conflicts → staged → unstaged → untracked and each is
/// collapsible. It owns its search box, multi-selection (ctrl/⌘/shift click),
/// batch stage/unstage/discard, folder actions, and both tree and flat
/// presentations, plus its own scroll controllers, so the host only needs to
/// place it inside an `Expanded`.
///
/// Large lists stay cheap: rows are flattened once per build (pure model in
/// `git_change_group_model.dart`) and rendered through a fixed-extent sliver.
class GitChangeGroups extends StatefulWidget {
  const GitChangeGroups({
    required this.cubit,
    required this.viewMode,
    required this.onOpenDiff,
    required this.onDiscard,
    super.key,
  });

  final GitCubit cubit;
  final GitChangesViewMode viewMode;

  /// Opens the diff for a row (plain click).
  final ValueChanged<GitFileChange> onOpenDiff;

  /// Confirms + discards one worktree change (host-owned confirmation dialog).
  final ValueChanged<GitFileChange> onDiscard;

  @override
  State<GitChangeGroups> createState() => _GitChangeGroupsState();
}

class _GitChangeGroupsState extends State<GitChangeGroups> {
  final _searchController = TextEditingController();
  final _listScrollController = ScrollController();
  final _horizontalScrollController = ScrollController();

  String _query = '';
  final Set<String> _selectedKeys = {};
  String? _anchorKey;
  final Set<GitChangeGroupId> _collapsedGroups = {};

  String _lastRepoRoot = '';
  GitRepoStatus? _lastStatus;
  var _hoverEnabled = true;
  var _activeScrolls = 0;

  @override
  void initState() {
    super.initState();
    _lastRepoRoot = widget.cubit.state.repoRoot;
    _lastStatus = widget.cubit.state.status;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _listScrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  Set<String> get _selection => _selectedKeys;

  // ---------------------------------------------------------------- selection

  void _resetSelection() {
    _selectedKeys.clear();
    _anchorKey = null;
  }

  /// Selection and collapses belong to one repository; drop them when the
  /// cubit switches repo (see [_handleStateChanged]).
  void _resetForRepo(String repoRoot) {
    _lastRepoRoot = repoRoot;
    _resetSelection();
    _collapsedGroups.clear();
    _query = '';
    if (_searchController.text.isNotEmpty) _searchController.clear();
    if (_listScrollController.hasClients) {
      _listScrollController.jumpTo(0);
    }
  }

  void _handleStateChanged(GitState state) {
    if (state.repoRoot != _lastRepoRoot) {
      _lastStatus = state.status;
      setState(() => _resetForRepo(state.repoRoot));
      return;
    }
    // Only a new status snapshot can invalidate a selection (busy/loading
    // ticks reuse the same instance, so skip the O(n) group pass for them).
    if (identical(state.status, _lastStatus)) return;
    _lastStatus = state.status;
    // Drop selections whose change disappeared (refresh, stage, discard, …).
    final valid = gitChangeValidSelectionKeys(
      buildGitChangeGroups(status: state.status),
    );
    final stale = [
      for (final key in _selectedKeys)
        if (!valid.contains(key)) key,
    ];
    final anchorStale = _anchorKey != null && !valid.contains(_anchorKey);
    if (stale.isEmpty && !anchorStale) return;
    setState(() {
      _selectedKeys.removeAll(stale);
      if (anchorStale) _anchorKey = null;
    });
  }

  void _toggleKey(String key) {
    setState(() {
      if (!_selectedKeys.remove(key)) _selectedKeys.add(key);
      _anchorKey = key;
    });
  }

  void _toggleKeySet(Set<String> keys) {
    setState(() {
      final allSelected = keys.isNotEmpty && keys.every(_selectedKeys.contains);
      if (allSelected) {
        _selectedKeys.removeAll(keys);
      } else {
        _selectedKeys.addAll(keys);
      }
      _anchorKey = null;
    });
  }

  bool _isCtrlOrMetaPressed() {
    final keyboard = HardwareKeyboard.instance;
    return keyboard.isControlPressed || keyboard.isMetaPressed;
  }

  void _handleFileTap(GitChangeFileRow row, List<GitChangeGroupRow> rows) {
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final toggle = _isCtrlOrMetaPressed();
    if (shift && _anchorKey != null) {
      final range = gitChangeRangeSelectionKeys(
        rows,
        anchorKey: _anchorKey!,
        targetKey: row.key,
      );
      setState(() {
        _selectedKeys
          ..clear()
          ..addAll(range);
      });
      return;
    }
    if (shift || toggle) {
      _toggleKey(row.key);
      return;
    }
    if (_selectedKeys.isNotEmpty) {
      setState(_resetSelection);
    }
    widget.onOpenDiff(row.change);
  }

  void _handleFolderTap(GitChangeFolderRow row) {
    if (_isCtrlOrMetaPressed() || HardwareKeyboard.instance.isShiftPressed) {
      _toggleKeySet(row.selectionKeys);
      return;
    }
    widget.cubit.toggleFolderExpanded(row.folderPath);
  }

  void _toggleGroupCollapsed(
    GitChangeGroupId groupId,
    Map<String, GitChangeSelectionEntry> entries,
  ) {
    setState(() {
      if (_collapsedGroups.remove(groupId)) return;
      _collapsedGroups.add(groupId);
      // Collapsed rows are not visible; drop their selection so a batch action
      // never touches a row the user can no longer see.
      _selectedKeys.removeWhere((key) => entries[key]?.groupId == groupId);
      final anchor = _anchorKey;
      if (anchor != null && entries[anchor]?.groupId == groupId) {
        _anchorKey = null;
      }
    });
  }

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
      // Hidden rows must never stay selected behind a filter.
      _resetSelection();
    });
  }

  void _clearSearch() {
    if (_searchController.text.isEmpty && _query.isEmpty) return;
    _searchController.clear();
    _onSearchChanged('');
  }

  // ------------------------------------------------------------------ actions

  List<GitChangeSelectionEntry> _entriesFor(
    Map<String, GitChangeSelectionEntry> entries,
    Iterable<String> keys,
    bool Function(GitChangeSelectionEntry entry) test,
  ) {
    final result = <GitChangeSelectionEntry>[];
    for (final key in keys) {
      final entry = entries[key];
      if (entry != null && test(entry)) result.add(entry);
    }
    return result;
  }

  /// Conflicts are excluded: they must be resolved in the editor first, and
  /// the cubit refuses index writes for unmerged entries.
  bool _canStage(GitChangeSelectionEntry entry) =>
      entry.groupId != GitChangeGroupId.staged &&
      entry.groupId != GitChangeGroupId.conflicts;

  bool _canUnstage(GitChangeSelectionEntry entry) =>
      entry.groupId == GitChangeGroupId.staged;

  /// Conflicts are never discardable: they must be resolved first.
  bool _canDiscard(GitChangeSelectionEntry entry) =>
      entry.groupId == GitChangeGroupId.unstaged ||
      entry.groupId == GitChangeGroupId.untracked;

  Future<void> _stageEntries(List<GitChangeSelectionEntry> entries) async {
    if (entries.isEmpty) return;
    await widget.cubit.stageFiles([for (final e in entries) e.change]);
  }

  Future<void> _unstageEntries(List<GitChangeSelectionEntry> entries) async {
    if (entries.isEmpty) return;
    await widget.cubit.unstageFiles([for (final e in entries) e.change]);
  }

  Future<void> _discardEntries(List<GitChangeSelectionEntry> entries) async {
    if (entries.isEmpty) return;
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => TpDialog(
        maxWidth: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TpDialogHeader(
              title: l10n.scmListDiscardSelectedConfirmTitle,
              onClose: () => Navigator.of(ctx).pop(false),
            ),
            const SizedBox(height: 16),
            Text(l10n.scmListDiscardSelectedConfirmBody),
            TpDialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: Text(l10n.gitDiscard),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    for (final entry in entries) {
      if (!mounted) return;
      await widget.cubit.discard(entry.change);
    }
  }

  // -------------------------------------------------------------------- build

  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _activeScrolls++;
      if (_hoverEnabled) setState(() => _hoverEnabled = false);
      return false;
    }
    if (notification is ScrollEndNotification) {
      _activeScrolls = (_activeScrolls - 1).clamp(0, 1 << 30);
      if (_activeScrolls == 0 && !_hoverEnabled) {
        setState(() => _hoverEnabled = true);
      }
    }
    return false;
  }

  String _groupTitle(BuildContext context, GitChangeGroupId id) {
    final l10n = context.l10n;
    return switch (id) {
      GitChangeGroupId.conflicts => l10n.scmListGroupConflicts,
      GitChangeGroupId.staged => l10n.scmListGroupStaged,
      GitChangeGroupId.unstaged => l10n.scmListGroupUnstaged,
      GitChangeGroupId.untracked => l10n.scmListGroupUntracked,
    };
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<GitCubit, GitState>(
      listener: (context, state) => _handleStateChanged(state),
      builder: (context, state) {
        final l10n = context.l10n;
        if (!state.status.hasChanges) {
          final cs = Theme.of(context).colorScheme;
          return Center(
            child: Text(
              l10n.gitNoChanges,
              style: TpTextStyles.of(context).smColored(cs.onSurfaceVariant),
            ),
          );
        }

        final groups = buildGitChangeGroups(
          status: state.status,
          query: _query,
        );
        final entries = gitChangeSelectionIndex(groups);
        // Defensive intersection: render only selections that still exist.
        final selection = {
          for (final key in _selection)
            if (entries.containsKey(key)) key,
        };
        final tree = widget.viewMode == GitChangesViewMode.tree;
        final filtering = _query.trim().isNotEmpty;
        final expanded = filtering
            ? {
                for (final group in groups)
                  ...gitChangesAllFolderPaths(group.visible),
              }
            : state.expandedFolderPaths;
        final view = buildGitChangeGroupRows(
          groups: groups,
          tree: tree,
          expandedFolderPaths: expanded,
          collapsedGroups: _collapsedGroups,
        );
        final rows = view.rows;
        final hasVisibleRows = groups.any((g) => g.visible.isNotEmpty);

        final stageTargets = _entriesFor(entries, selection, _canStage);
        final unstageTargets = _entriesFor(entries, selection, _canUnstage);
        final discardTargets = _entriesFor(entries, selection, _canDiscard);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 10, bottom: 6),
              child: GitChangeSearchField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                onClear: _clearSearch,
              ),
            ),
            if (selection.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 10, bottom: 6),
                child: GitChangeSelectionBar(
                  selectedCount: selection.length,
                  busy: state.busy,
                  onStageSelected: stageTargets.isEmpty
                      ? null
                      : () => unawaited(_stageEntries(stageTargets)),
                  onUnstageSelected: unstageTargets.isEmpty
                      ? null
                      : () => unawaited(_unstageEntries(unstageTargets)),
                  onDiscardSelected: discardTargets.isEmpty
                      ? null
                      : () => unawaited(_discardEntries(discardTargets)),
                  onClearSelection: () => setState(_resetSelection),
                ),
              ),
            Expanded(
              child: !hasVisibleRows
                  ? Center(
                      child: Text(
                        l10n.scmListNoMatches,
                        style: TpTextStyles.of(context).smColored(
                          Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final fileLabelStyle = TpTextStyles.of(context).sm;
                        final folderLabelStyle = TpTextStyles.of(context)
                            .smMedium;
                        final contentWidth = math.max(
                          constraints.maxWidth,
                          gitChangesMinContentWidth(
                                rows: view.measureRows,
                                fileLabelStyle: fileLabelStyle,
                                folderLabelStyle: folderLabelStyle,
                                textScaler: MediaQuery.textScalerOf(context),
                                fullPaths: !tree,
                              ) +
                              (selection.isEmpty ? 0 : 16) +
                              TpIconButton.kCompactSize,
                        );

                        return TpOverlayScrollbar(
                          axis: Axis.horizontal,
                          controller: _horizontalScrollController,
                          notificationPredicate: (notification) =>
                              notification.metrics.axis == Axis.horizontal,
                          child: TpOverlayScrollbar(
                            controller: _listScrollController,
                            notificationPredicate: (notification) =>
                                notification.metrics.axis == Axis.vertical,
                            child: SingleChildScrollView(
                              controller: _horizontalScrollController,
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: contentWidth,
                                height: constraints.maxHeight,
                                child: NotificationListener<ScrollNotification>(
                                  onNotification: _onScrollNotification,
                                  child: CustomScrollView(
                                    scrollCacheExtent: ScrollCacheExtent.pixels(
                                      400,
                                    ),
                                    controller: _listScrollController,
                                    slivers: [
                                      SliverFixedExtentList(
                                        itemExtent: kGitChangesRowExtent,
                                        delegate: SliverChildBuilderDelegate(
                                          (context, index) => SizedBox(
                                            width: contentWidth,
                                            child: _buildRow(
                                              context: context,
                                              row: rows[index],
                                              rows: rows,
                                              entries: entries,
                                              selection: selection,
                                              tree: tree,
                                              expanded: expanded,
                                              busy: state.busy,
                                            ),
                                          ),
                                          childCount: rows.length,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildRow({
    required BuildContext context,
    required GitChangeGroupRow row,
    required List<GitChangeGroupRow> rows,
    required Map<String, GitChangeSelectionEntry> entries,
    required Set<String> selection,
    required bool tree,
    required Set<String> expanded,
    required bool busy,
  }) {
    switch (row) {
      case GitChangeGroupHeaderRow():
        return GitChangeGroupHeader(
          key: ValueKey('group:${row.groupId.name}'),
          title: _groupTitle(context, row.groupId),
          count: row.visibleCount,
          totalCount: row.totalCount,
          collapsed: row.collapsed,
          highlight: row.groupId == GitChangeGroupId.conflicts,
          onToggleCollapsed: () => _toggleGroupCollapsed(row.groupId, entries),
          actions: _headerActions(row, busy),
        );
      case GitChangeFolderRow():
        final selected =
            row.selectionKeys.isNotEmpty &&
            row.selectionKeys.every(selection.contains);
        final partial = !selected && row.selectionKeys.any(selection.contains);
        // Conflicts cannot be written to the index: no folder-level action.
        final conflicting = row.groupId == GitChangeGroupId.conflicts;
        return GitChangeFolderTile(
          key: ValueKey('${row.groupId.name}:folder:${row.folderPath}'),
          folderPath: row.folderPath,
          name: row.name,
          depth: row.depth,
          cubit: widget.cubit,
          hoverEnabled: _hoverEnabled,
          expanded: expanded.contains(row.folderPath),
          selected: selected,
          partiallySelected: partial,
          selectionActive: selection.isNotEmpty,
          onToggleSelect: () => _toggleKeySet(row.selectionKeys),
          onTap: () => _handleFolderTap(row),
          onStage: conflicting || row.groupId == GitChangeGroupId.staged || busy
              ? null
              : () => unawaited(widget.cubit.stageFiles(row.changes)),
          onUnstage: row.groupId == GitChangeGroupId.staged && !busy
              ? () => unawaited(widget.cubit.unstageFiles(row.changes))
              : null,
        );
      case GitChangeFileRow():
        final change = row.change;
        final isStaged = row.groupId == GitChangeGroupId.staged;
        final conflicting = row.groupId == GitChangeGroupId.conflicts;
        final discardable = _canDiscard(entries[row.key]!);
        return GitChangeTile(
          key: ValueKey(row.key),
          change: change,
          depth: row.depth,
          flat: !tree,
          hoverEnabled: _hoverEnabled,
          selected: selection.contains(row.key),
          selectionActive: selection.isNotEmpty,
          onToggleSelect: () => _toggleKey(row.key),
          onOpenDiff: () => widget.onOpenDiff(change),
          onPatch:
              !busy &&
                  !widget.cubit.state.status.hasConflicts &&
                  GitPatchService.available(widget.cubit.service, change)
              ? () =>
                    unawaited(showGitPatchDialog(context, widget.cubit, change))
              : null,
          onTap: () => _handleFileTap(row, rows),
          // Unresolved conflicts expose no index/discard action at all.
          onStage: isStaged || conflicting || busy
              ? null
              : () => unawaited(widget.cubit.stage(change)),
          onUnstage: isStaged && !busy
              ? () => unawaited(widget.cubit.unstage(change))
              : null,
          onDiscard: discardable && !busy
              ? () => widget.onDiscard(change)
              : null,
        );
    }
  }

  List<Widget> _headerActions(GitChangeGroupHeaderRow row, bool busy) {
    final l10n = context.l10n;
    final changes = row.changes;
    if (changes.isEmpty) return const [];
    switch (row.groupId) {
      case GitChangeGroupId.staged:
        return [
          TpIconButton(
            key: ValueKey('group:${row.groupId.name}:unstage-all'),
            icon: Icons.remove,
            compact: true,
            size: TpIconButton.kCompactSize,
            tooltip: l10n.gitUnstageAll,
            enabled: !busy,
            onTap: () => unawaited(widget.cubit.unstageFiles(changes)),
          ),
        ];
      case GitChangeGroupId.unstaged:
      case GitChangeGroupId.untracked:
        return [
          TpIconButton(
            key: ValueKey('group:${row.groupId.name}:stage-all'),
            icon: Icons.add,
            compact: true,
            size: TpIconButton.kCompactSize,
            tooltip: l10n.gitStageAll,
            enabled: !busy,
            onTap: () => unawaited(widget.cubit.stageFiles(changes)),
          ),
        ];
      case GitChangeGroupId.conflicts:
        // No group-wide action: an unresolved conflict must be resolved in the
        // editor before it can be staged, and it is never discarded here.
        return const [];
    }
  }
}
