// Desktop aggregate review dialog: one resizable window over every pending
// change in the repository, grouped into staged / unstaged sections.
//
// Behaviour:
//  * clicking a file navigates the diff pane to that file,
//  * diffs load on demand (visible rows prefetch, capped concurrency),
//  * each row can stage / unstage its own file,
//  * refresh re-reads git status and drops stale diff results,
//  * results are fenced to the repo root that requested them so a session
//    switch (local ⇄ WSL ⇄ SSH) never shows another repository's diff.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/git_status.dart';
import '../../services/git/git_patch_service.dart';
import 'git_patch_dialog.dart';
import 'git_review_diff_cache.dart';
import 'git_review_diff_pane.dart';

part 'git_combined_review_rows.dart';

/// Opens the desktop combined review dialog for [cubit]'s repository.
Future<void> showGitCombinedDiff(BuildContext context, GitCubit cubit) {
  return showDialog<void>(
    context: context,
    builder: (_) => GitCombinedReviewDialog(cubit: cubit),
  );
}

/// Resizable review dialog body. Public so widget tests can mount it directly.
class GitCombinedReviewDialog extends StatefulWidget {
  const GitCombinedReviewDialog({super.key, required this.cubit});

  final GitCubit cubit;

  @override
  State<GitCombinedReviewDialog> createState() =>
      _GitCombinedReviewDialogState();
}

class _GitCombinedReviewDialogState extends State<GitCombinedReviewDialog> {
  static const double _minWidth = 520;
  static const double _minHeight = 360;
  static const double _inset = 24;

  late final GitDiffCache _cache;
  Size? _size;
  bool _continuous = false;
  final _patches = ScrollController();
  static const _patchHeight = 360.0;
  String? _selectedKey;
  String? _dismissedError;
  late (String, GitRepoStatus) _snapshot;

  GitCubit get _cubit => widget.cubit;

  @override
  void initState() {
    super.initState();
    _cache = GitDiffCache(onChanged: _onCacheChanged);
    _snapshot = (_cubit.state.repoRoot, _cubit.state.status);
    // Fresh status when the dialog opens; never awaits — the first frame shows
    // whatever the panel already had.
    unawaited(_cubit.refresh());
  }

  @override
  void dispose() {
    _patches.dispose();
    _cache.dispose();
    super.dispose();
  }

  void _onCacheChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _onStateChanged(GitState state) {
    final next = (state.repoRoot, state.status);
    if (next == _snapshot) return;
    _snapshot = next;
    // Status (or repo root) moved: every cached diff is stale.
    _cache.invalidateAll();
    if (!mounted) return;
    setState(() {});
  }

  Future<String> _loadWorkingDiff(GitFileChange change) async {
    final l10n = context.l10n;
    final root = _cubit.state.repoRoot;
    final text = await _cubit.diff(change);
    if (root != _cubit.state.repoRoot) {
      throw GitReviewDiffFailure(l10n.scmReviewDiffLoadFailed);
    }
    if (text == null) {
      throw GitReviewDiffFailure(
        _cubit.state.errorMessage ?? l10n.scmReviewDiffLoadFailed,
      );
    }
    return text;
  }

  Future<String?> _reloadWorkingDiff(
    GitFileChange change,
    bool ignoreWhitespace,
    bool fullContext,
  ) async {
    final root = _cubit.state.repoRoot;
    final text = await _cubit.diff(
      change,
      ignoreWhitespace: ignoreWhitespace,
      fullContext: fullContext,
    );
    if (root != _cubit.state.repoRoot) return null;
    return text;
  }

  void _prefetch(String key, GitFileChange change) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _cache.ensure(key, () => _loadWorkingDiff(change));
    });
  }

  Future<void> _stage(GitFileChange change) async {
    await _cubit.stageFiles([change]);
  }

  Future<void> _unstage(GitFileChange change) async {
    await _cubit.unstageFiles([change]);
  }

  VoidCallback? _patchAction(GitFileChange change) {
    if (_cubit.state.status.hasConflicts ||
        !GitPatchService.available(_cubit.service, change))
      return null;
    return () async {
      await showGitPatchDialog(context, _cubit, change);
      if (mounted) setState(_cache.invalidateAll);
    };
  }

  Future<void> _refresh() async {
    await _cubit.refresh();
    // The worktree content may have changed without changing its status code.
    if (mounted) setState(_cache.invalidateAll);
  }

  void _resize({double dx = 0, double dy = 0, required Size maxSize}) {
    final current = _size ?? _defaultSize(maxSize);
    final next = Size(
      (current.width + dx).clamp(_effectiveMinWidth(maxSize), maxSize.width),
      (current.height + dy).clamp(_effectiveMinHeight(maxSize), maxSize.height),
    );
    if (next == current) return;
    setState(() => _size = next);
  }

  double _effectiveMinWidth(Size maxSize) =>
      maxSize.width < _minWidth ? maxSize.width : _minWidth;

  double _effectiveMinHeight(Size maxSize) =>
      maxSize.height < _minHeight ? maxSize.height : _minHeight;

  Size _defaultSize(Size maxSize) {
    final width = (maxSize.width * 0.82).clamp(
      _effectiveMinWidth(maxSize),
      maxSize.width,
    );
    final height = (maxSize.height * 0.82).clamp(
      _effectiveMinHeight(maxSize),
      maxSize.height,
    );
    return Size(width, height);
  }

  List<_ReviewItem> _buildItems(GitRepoStatus status) {
    final items = <_ReviewItem>[];
    for (final section in [true, false]) {
      final changes = section ? status.staged : status.unstaged;
      items.add(_SectionItem(staged: section, count: changes.length));
      if (changes.isEmpty) {
        items.add(_EmptySectionItem(staged: section));
        continue;
      }
      for (final change in changes) {
        items.add(_FileItem(row: _ReviewRow.of(change)));
      }
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final media = MediaQuery.sizeOf(context);
    final maxSize = Size(
      (media.width - _inset * 2).clamp(240.0, double.infinity),
      (media.height - _inset * 2).clamp(200.0, double.infinity),
    );
    final size = _size == null
        ? _defaultSize(maxSize)
        : Size(
            (_size!.width).clamp(_effectiveMinWidth(maxSize), maxSize.width),
            (_size!.height).clamp(_effectiveMinHeight(maxSize), maxSize.height),
          );

    return Dialog(
      insetPadding: const EdgeInsets.all(_inset),
      backgroundColor: cs.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: BlocConsumer<GitCubit, GitState>(
        bloc: _cubit,
        listener: (context, state) => _onStateChanged(state),
        builder: (context, state) {
          final status = state.status;
          final items = _buildItems(status);
          final fileKeys = items
              .whereType<_FileItem>()
              .map((i) => i.row.key)
              .toList(growable: false);
          final selectedKey =
              (_selectedKey != null && fileKeys.contains(_selectedKey))
              ? _selectedKey
              : (fileKeys.isEmpty ? null : fileKeys.first);
          final selectedChange = selectedKey == null
              ? null
              : items
                    .whereType<_FileItem>()
                    .firstWhere((i) => i.row.key == selectedKey)
                    .row
                    .change;

          final errorMessage = state.errorMessage;

          final listWidth = (size.width * (size.width < 700 ? 0.44 : 0.32))
              .clamp(200.0, 340.0);

          final Widget body;
          if (!state.gitAvailable) {
            body = _CenteredMessage(text: l10n.gitNotInstalled);
          } else if (!status.isRepository) {
            body = state.isLoading
                ? const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : _CenteredMessage(text: l10n.gitNotARepository);
          } else {
            body = Row(
              children: [
                SizedBox(
                  width: listWidth,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: items.length,
                    itemBuilder: (context, index) => _buildListItem(
                      context,
                      items[index],
                      selectedKey: selectedKey,
                      busy: state.busy,
                    ),
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: cs.outlineVariant.withValues(alpha: 0.6),
                ),
                Expanded(
                  child: _continuous && selectedChange != null
                      ? _buildPatches(
                          items.whereType<_FileItem>().toList(),
                          state.busy,
                        )
                      : _diffPane(selectedKey, selectedChange),
                ),
              ],
            );
          }

          return SizedBox(
            key: const ValueKey<String>('review-dialog-shell'),
            width: size.width,
            height: size.height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeader(context, state, status),
                      if (errorMessage != null &&
                          errorMessage != _dismissedError)
                        GitReviewErrorBanner(
                          message: errorMessage,
                          onDismiss: () =>
                              setState(() => _dismissedError = errorMessage),
                        ),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: cs.outlineVariant.withValues(alpha: 0.6),
                      ),
                      Expanded(child: body),
                    ],
                  ),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 6,
                  child: _ResizeHandle(
                    key: const ValueKey<String>('review-resize-right'),
                    cursor: SystemMouseCursors.resizeLeftRight,
                    onDrag: (d) => _resize(dx: d.delta.dx, maxSize: maxSize),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 6,
                  child: _ResizeHandle(
                    key: const ValueKey<String>('review-resize-bottom'),
                    cursor: SystemMouseCursors.resizeUpDown,
                    onDrag: (d) => _resize(dy: d.delta.dy, maxSize: maxSize),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  width: 16,
                  height: 16,
                  child: _ResizeHandle(
                    key: const ValueKey<String>('review-resize-corner'),
                    cursor: SystemMouseCursors.resizeDownRight,
                    onDrag: (d) => _resize(
                      dx: d.delta.dx,
                      dy: d.delta.dy,
                      maxSize: maxSize,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    GitState state,
    GitRepoStatus status,
  ) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final spacing = context.tpSpacing;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.lg,
        spacing.md,
        spacing.sm,
        spacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.scmReviewCombinedTitle,
                  overflow: TextOverflow.ellipsis,
                  style: styles.lgSemiboldSnug,
                ),
                const SizedBox(height: 2),
                Text(
                  '${l10n.gitStagedChanges} ${status.staged.length} · '
                  '${l10n.gitChanges} ${status.unstaged.length}',
                  overflow: TextOverflow.ellipsis,
                  style: styles.mutedSm,
                ),
              ],
            ),
          ),
          if (status.hasChanges)
            TpIconButton(
              key: const ValueKey('scm-review-continuous'),
              icon: _continuous
                  ? Icons.article_outlined
                  : Icons.view_agenda_outlined,
              tooltip: _continuous ? l10n.scmSingleFile : l10n.scmContinuous,
              compact: true,
              onTap: () => setState(() => _continuous = !_continuous),
            ),
          if (state.busy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          TpIconButton(
            icon: Icons.refresh_rounded,
            tooltip: l10n.gitRefresh,
            compact: true,
            color: cs.onSurfaceVariant,
            onTap: () => unawaited(_refresh()),
          ),
          TpIconButton(
            icon: Icons.close_rounded,
            tooltip: MaterialLocalizations.of(context).cancelButtonLabel,
            compact: true,
            color: cs.onSurfaceVariant,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }

  Widget _diffPane(String? key, GitFileChange? change) => GitReviewDiffPane(
    cache: _cache,
    entryKey: key,
    path: change?.path,
    loader: () => _loadWorkingDiff(change!),
    reloadDiff: change == null
        ? null
        : (ignore, full) => _reloadWorkingDiff(change, ignore, full),
  );

  Widget _buildPatches(List<_FileItem> files, bool busy) => ListView.builder(
    controller: _patches,
    itemExtent: _patchHeight,
    itemCount: files.length,
    itemBuilder: (context, index) {
      final row = files[index].row;
      final change = row.change;
      final l = context.l10n;
      return Column(
        key: ValueKey(row.key),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${change.staged ? l.scmListGroupStaged : l.scmListGroupUnstaged} · ${change.path}',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                if (_patchAction(change) case final action?)
                  TpIconButton(
                    icon: Icons.playlist_add_check,
                    tooltip: change.staged
                        ? l.scmSelectUnstage
                        : l.scmSelectStage,
                    enabled: !busy,
                    onTap: action,
                  ),
                if (change.kind != GitChangeKind.conflicted)
                  TpIconButton(
                    icon: change.staged ? Icons.remove : Icons.add,
                    tooltip: change.staged ? l.gitUnstage : l.gitStage,
                    onTap: busy
                        ? null
                        : () =>
                              change.staged ? _unstage(change) : _stage(change),
                  ),
              ],
            ),
          ),
          Expanded(child: _diffPane(row.key, change)),
          const Divider(height: 1),
        ],
      );
    },
  );

  Widget _buildListItem(
    BuildContext context,
    _ReviewItem item, {
    required String? selectedKey,
    required bool busy,
  }) {
    final item_ = item;
    if (item_ is _SectionItem) {
      return _SectionHeader(
        staged: item_.staged,
        count: item_.count,
        busy: busy,
        onStageAll: item_.staged || item_.count == 0
            ? null
            : () => unawaited(_cubit.stageAll()),
        onUnstageAll: item_.staged && item_.count > 0
            ? () => unawaited(_cubit.unstageAll())
            : null,
      );
    }
    if (item_ is _EmptySectionItem) {
      return const _EmptySectionRow();
    }
    final row = (item_ as _FileItem).row;
    return _buildFileRow(
      context,
      row,
      selected: row.key == selectedKey,
      busy: busy,
    );
  }

  Widget _buildFileRow(
    BuildContext context,
    _ReviewRow row, {
    required bool selected,
    required bool busy,
  }) {
    final change = row.change;
    if (!selected) {
      // Visible rows warm their diff so navigating feels instant; the cache
      // caps concurrency and skips anything already loaded.
      _prefetch(row.key, change);
    }
    return _ReviewFileRow(
      key: ValueKey<String>('review-row-${row.key}'),
      change: change,
      selected: selected,
      enabled: !busy,
      onTap: () {
        setState(() => _selectedKey = row.key);
        if (!_continuous || !_patches.hasClients) return;
        final status = _cubit.state.status;
        final index = [...status.staged, ...status.unstaged].indexOf(change);
        if (index >= 0)
          _patches.jumpTo(
            (index * _patchHeight).clamp(
              0.0,
              _patches.position.maxScrollExtent,
            ),
          );
      },
      onPatch: _patchAction(change),
      onStage: () => unawaited(_stage(change)),
      onUnstage: () => unawaited(_unstage(change)),
    );
  }
}
