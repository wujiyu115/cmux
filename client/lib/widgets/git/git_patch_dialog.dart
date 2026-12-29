// Partial-staging dialog: pick whole blocks (hunks) or individual +/- lines of
// one tracked modified file, preview them with diff colours, then stage or
// unstage only the selection through `git apply --cached [--reverse]`.
//
// The dialog owns no git access. [GitPatchLoader] / [GitPatchApplier] are
// injected so widget tests drive it with fake patches, and every async result
// is fenced against the repository root the dialog was opened for, so a
// session switch (local ⇄ WSL ⇄ SSH) can never apply a stale selection.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/git_status.dart';
import '../../services/git/git_patch.dart';
import '../../services/git/git_patch_service.dart';

/// Loads the parsed patch snapshot of [change] from repository [root].
typedef GitPatchLoader<T> = Future<T> Function(
  String root,
  GitFileChange change,
);

/// Applies [selected] line ids from [snapshot]. Implementations must call
/// [active] right before writing and skip the write when it returns false.
typedef GitPatchApplier<T> = Future<void> Function(
  T snapshot,
  Set<int> selected, {
  required bool Function() active,
});

/// Reads the parsed patch out of a loaded snapshot.
typedef GitPatchReader<T> = GitPatch Function(T snapshot);

/// Result the dialog closes with. Anything but [cancelled] means git status is
/// no longer the truth and the caller must refresh.
enum GitPatchDialogOutcome { cancelled, applied, stale }

/// Opens the partial-staging dialog for [change] and refreshes [cubit] when the
/// selection was applied or the snapshot turned out to be stale.
Future<void> showGitPatchDialog(
  BuildContext context,
  GitCubit cubit,
  GitFileChange change,
) {
  final service = GitPatchService(cubit.service);
  return showGitPatchDialogWith<GitPatchSnapshot>(
    context,
    cubit,
    change: change,
    load: service.load,
    apply: service.apply,
    patchOf: (snapshot) => snapshot.patch,
  );
}

/// [showGitPatchDialog] with injectable patch transport (widget tests).
Future<void> showGitPatchDialogWith<T extends Object>(
  BuildContext context,
  GitCubit cubit, {
  required GitFileChange change,
  required GitPatchLoader<T> load,
  required GitPatchApplier<T> apply,
  required GitPatchReader<T> patchOf,
}) async {
  final root = cubit.state.repoRoot;
  if (root.isEmpty) return;
  final outcome = await showDialog<GitPatchDialogOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => GitPatchDialog<T>(
      change: change,
      load: load,
      apply: apply,
      patchOf: patchOf,
      repoRoot: () =>
          context.mounted && !cubit.isClosed && cubit.state.repoRoot == root
          ? root
          : '',
    ),
  );
  if (outcome == null || outcome == GitPatchDialogOutcome.cancelled) return;
  if (!context.mounted || cubit.isClosed || cubit.state.repoRoot != root) {
    return;
  }
  await cubit.refresh();
}

/// Scrollable hunk/line picker for one modified file. Public so widget tests
/// mount it directly.
class GitPatchDialog<T extends Object> extends StatefulWidget {
  const GitPatchDialog({
    super.key,
    required this.change,
    required this.load,
    required this.apply,
    required this.patchOf,
    required this.repoRoot,
  });

  /// The file whose diff is being partially staged / unstaged.
  final GitFileChange change;

  final GitPatchLoader<T> load;
  final GitPatchApplier<T> apply;
  final GitPatchReader<T> patchOf;

  /// Current repository root of the host; async results are dropped when it
  /// moved while a load or write was in flight.
  final String Function() repoRoot;

  @override
  State<GitPatchDialog<T>> createState() => _GitPatchDialogState<T>();
}

class _GitPatchDialogState<T extends Object> extends State<GitPatchDialog<T>> {
  static const double _lineHeight = 24;
  static const double _checkSize = 24;

  final _scroll = ScrollController();
  T? _snapshot;
  GitPatch? _patch;
  Set<int> _selected = <int>{};
  bool _loading = true;
  bool _submitting = false;
  bool _stale = false;
  bool _loadFailed = false;
  bool _unsupported = false;
  bool _applyFailed = false;
  bool _needsRefresh = false;
  int _loadToken = 0;

  late final String _openedRoot;
  bool get _active =>
      mounted && _openedRoot.isNotEmpty && widget.repoRoot() == _openedRoot;

  bool get _unstage => widget.change.staged;

  @override
  void initState() {
    super.initState();
    _openedRoot = widget.repoRoot();
    unawaited(_load());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static Set<int> _selectableIds(GitPatch patch) {
    final ids = <int>{};
    for (final hunk in patch.hunks) {
      for (final line in hunk.lines) {
        if (line.selectable) ids.add(line.id);
      }
    }
    return ids;
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    if (mounted) {
      setState(() {
        _loading = true;
        _snapshot = null;
        _patch = null;
        _selected = {};
        _unsupported = false;
        _loadFailed = false;
        _applyFailed = false;
        _stale = false;
      });
    }
    try {
      if (!_active) throw const GitPatchStaleException();
      final snapshot = await widget.load(_openedRoot, widget.change);
      if (!mounted || token != _loadToken) return;
      if (!_active) {
        // The window switched repositories while the diff was in flight.
        setState(() {
          _snapshot = null;
          _patch = null;
          _loading = false;
          _loadFailed = true;
        });
        return;
      }
      final patch = widget.patchOf(snapshot);
      setState(() {
        _snapshot = snapshot;
        _patch = patch;
        _selected = _selectableIds(patch);
        _loading = false;
        _needsRefresh = false;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loading = false;
        _stale = error is GitPatchStaleException;
        _unsupported = error is FormatException;
        _loadFailed = !_stale && !_unsupported;
        _needsRefresh = _needsRefresh || _stale;
      });
    }
  }

  Future<void> _apply() async {
    final snapshot = _snapshot;
    if (snapshot == null || _submitting || _selected.isEmpty) return;
    final selected = Set<int>.unmodifiable(_selected);
    setState(() {
      _submitting = true;
      _applyFailed = false;
    });
    try {
      if (!_active) throw const GitPatchStaleException();
      await widget.apply(snapshot, selected, active: () => _active);
      if (!mounted) return;
      _close(GitPatchDialogOutcome.applied);
    } catch (error) {
      if (!mounted) return;
      final stale = error is GitPatchStaleException;
      setState(() {
        _submitting = false;
        _stale = stale;
        _applyFailed = !stale;
        _needsRefresh = _needsRefresh || stale;
      });
    }
  }

  void _requestClose() {
    if (_submitting) return;
    _close(
      _needsRefresh
          ? GitPatchDialogOutcome.stale
          : GitPatchDialogOutcome.cancelled,
    );
  }

  void _close(GitPatchDialogOutcome outcome) {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (!navigator.canPop()) return;
    navigator.pop(outcome);
  }

  void _toggleLine(int id) {
    if (_submitting) return;
    setState(() {
      final next = Set<int>.of(_selected);
      if (!next.remove(id)) next.add(id);
      _selected = next;
    });
  }

  void _toggleHunk(GitPatchHunk hunk) {
    if (_submitting) return;
    final ids = [
      for (final line in hunk.lines)
        if (line.selectable) line.id,
    ];
    if (ids.isEmpty) return;
    setState(() {
      final next = Set<int>.of(_selected);
      if (ids.every(next.contains)) {
        next.removeAll(ids);
      } else {
        next.addAll(ids);
      }
      _selected = next;
    });
  }

  void _selectAll(GitPatch patch) {
    if (_submitting) return;
    setState(() => _selected = _selectableIds(patch));
  }

  void _clearSelection() {
    if (_submitting) return;
    setState(() => _selected = <int>{});
  }

  String? _errorText(AppLocalizations l10n) {
    if (_stale) return l10n.scmPatchStale;
    if (_applyFailed) return l10n.scmPatchApplyFailed;
    if (_loadFailed) return l10n.scmPatchLoadFailed;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final media = MediaQuery.sizeOf(context);
    // Narrow hosts (248dp sidebar panes) need most of their width for rows.
    final inset = media.width < 420 ? 8.0 : 24.0;
    final maxWidth = (media.width - inset * 2).clamp(180.0, double.infinity);
    final maxHeight = (media.height - inset * 2).clamp(160.0, double.infinity);
    final patch = _patch;
    final hasSelection = _selected.isNotEmpty;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: Dialog(
        insetPadding: EdgeInsets.all(inset),
        backgroundColor: cs.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: maxWidth < 680 ? maxWidth : 680,
          height: maxHeight < 520 ? maxHeight : 520,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              _buildToolbar(context, patch),
              Divider(
                height: 1,
                thickness: 1,
                color: cs.outlineVariant.withValues(alpha: 0.6),
              ),
              Expanded(child: _buildBody(context, patch)),
              if (_errorText(l10n) case final message?)
                _buildErrorBanner(context, message),
              Divider(
                height: 1,
                thickness: 1,
                color: cs.outlineVariant.withValues(alpha: 0.6),
              ),
              _buildFooter(context, patch, hasSelection),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final title = _unstage
        ? l10n.scmPatchTitleUnstage
        : l10n.scmPatchTitleStage;
    final styles = TpTextStyles.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.change.path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: styles.mutedSm,
                ),
              ],
            ),
          ),
          TpIconButton(
            key: const ValueKey('git-patch-close'),
            icon: Icons.close_rounded,
            tooltip: l10n.scmPatchClose,
            size: _checkSize,
            compact: true,
            enabled: !_submitting,
            onTap: _requestClose,
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, GitPatch? patch) {
    final l10n = context.l10n;
    final selectable = patch == null ? 0 : _selectableIds(patch).length;
    final canPick = !_loading && !_submitting && selectable > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 6, 6),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: TpButton(
                    key: const ValueKey('git-patch-select-all'),
                    variant: TpButtonVariant.ghost,
                    size: TpControlSize.small,
                    onPressed: canPick ? () => _selectAll(patch!) : null,
                    child: Text(
                      l10n.scmPatchSelectAll,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: TpButton(
                    key: const ValueKey('git-patch-clear'),
                    variant: TpButtonVariant.ghost,
                    size: TpControlSize.small,
                    onPressed: canPick && _selected.isNotEmpty
                        ? _clearSelection
                        : null,
                    child: Text(
                      l10n.scmPatchClearSelection,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
          TpIconButton(
            key: const ValueKey('git-patch-refresh'),
            icon: Icons.refresh_rounded,
            tooltip: l10n.scmPatchRefresh,
            size: _checkSize,
            compact: true,
            enabled: !_loading && !_submitting,
            onTap: _load,
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, GitPatch? patch) {
    final l10n = context.l10n;
    if (_loading) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(height: 8),
            Text(l10n.scmPatchLoading, style: TpTextStyles.of(context).mutedSm),
          ],
        ),
      );
    }
    if (patch == null) {
      return _CenteredMessage(
        text: _unsupported ? l10n.scmPatchUnsupported : l10n.scmPatchLoadFailed,
      );
    }
    if (!patch.supported) {
      return _CenteredMessage(text: l10n.scmPatchUnsupported);
    }
    final rows = _flatten(patch);
    if (rows.isEmpty) {
      return _CenteredMessage(text: l10n.scmPatchEmpty);
    }
    final colors = _DiffColors.of(context);
    return ListView.builder(
      key: const ValueKey('git-patch-rows'),
      controller: _scroll,
      primary: false,
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: rows.length,
      itemExtent: _lineHeight,
      itemBuilder: (context, index) {
        final row = rows[index];
        return switch (row) {
          _HunkRow(:final hunk) => _buildHunkRow(context, hunk, colors),
          _LineRow(:final line) => _buildLineRow(context, line, colors),
        };
      },
    );
  }

  List<_PatchRow> _flatten(GitPatch patch) {
    final rows = <_PatchRow>[];
    for (final hunk in patch.hunks) {
      rows.add(_HunkRow(hunk));
      for (final line in hunk.lines) {
        rows.add(_LineRow(line));
      }
    }
    return rows;
  }

  Widget _buildHunkRow(
    BuildContext context,
    GitPatchHunk hunk,
    _DiffColors colors,
  ) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final ids = [
      for (final line in hunk.lines)
        if (line.selectable) line.id,
    ];
    final picked = ids.where(_selected.contains).length;
    final all = ids.isNotEmpty && picked == ids.length;
    final partial = picked > 0 && !all;
    return ColoredBox(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.7),
      child: Row(
        children: [
          SizedBox(
            width: _checkSize,
            height: _lineHeight,
            child: ids.isEmpty
                ? const SizedBox.shrink()
                : Center(
                    child: TpIconButton(
                      key: ValueKey('git-patch-hunk-${ids.first}'),
                      icon: all
                          ? Icons.check_box_rounded
                          : partial
                          ? Icons.indeterminate_check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      iconSize: 16,
                      size: _checkSize,
                      compact: true,
                      color: all || partial ? cs.primary : cs.onSurfaceVariant,
                      tooltip: l10n.scmPatchSelectHunk,
                      enabled: !_submitting,
                      onTap: () => _toggleHunk(hunk),
                    ),
                  ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                hunk.header,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.2,
                  color: colors.headerFg,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLineRow(
    BuildContext context,
    GitPatchLine line,
    _DiffColors colors,
  ) {
    final selected = _selected.contains(line.id);
    final text = line.text;
    final prefix = text.isEmpty ? ' ' : text[0];
    final (Color tint, Color fg) = switch (prefix) {
      '+' => (colors.addBg, colors.addFg),
      '-' => (colors.delBg, colors.delFg),
      _ => (Colors.transparent, colors.contextFg),
    };
    final background = tint == Colors.transparent
        ? tint
        : tint.withValues(alpha: selected ? 1 : 0.35);
    return Material(
      color: background,
      child: InkWell(
        canRequestFocus: false,
        onTap: line.selectable && !_submitting
            ? () => _toggleLine(line.id)
            : null,
        child: SizedBox(
          height: _lineHeight,
          child: Row(
            children: [
              SizedBox(
                width: _checkSize,
                height: _lineHeight,
                child: line.selectable
                    ? Center(
                        child: TpIconButton(
                          key: ValueKey('git-patch-line-${line.id}'),
                          icon: selected
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          iconSize: 16,
                          size: _checkSize,
                          compact: true,
                          color: selected
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                          enabled: !_submitting,
                          onTap: () => _toggleLine(line.id),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    text.isEmpty ? ' ' : text,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      height: 1.2,
                      color: fg,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    return Container(
      key: const ValueKey('git-patch-error'),
      color: cs.errorContainer.withValues(alpha: 0.5),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 16, color: cs.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: styles.mutedSm.copyWith(color: cs.error),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(
    BuildContext context,
    GitPatch? patch,
    bool hasSelection,
  ) {
    final l10n = context.l10n;
    final canApply =
        !_loading &&
        !_submitting &&
        patch != null &&
        patch.supported &&
        hasSelection;
    final showRefresh =
        !_loading && !_submitting && (_stale || _loadFailed || patch == null);
    final applyLabel = _unstage
        ? l10n.scmPatchApplyUnstage
        : l10n.scmPatchApplyStage;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Flexible(
            child: TpButton(
              key: const ValueKey('git-patch-cancel'),
              variant: TpButtonVariant.secondary,
              size: TpControlSize.small,
              onPressed: _submitting ? null : _requestClose,
              child: Text(
                l10n.scmPatchCancel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: showRefresh
                ? TpButton(
                    key: const ValueKey('git-patch-retry'),
                    variant: TpButtonVariant.secondary,
                    size: TpControlSize.small,
                    onPressed: _load,
                    child: Text(
                      l10n.scmPatchRefresh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                : TpButton(
                    key: const ValueKey('git-patch-apply'),
                    size: TpControlSize.small,
                    onPressed: canApply ? _apply : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_submitting) ...[
                          const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            applyLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One scrollable row: either a hunk header or a diff line.
sealed class _PatchRow {
  const _PatchRow();
}

final class _HunkRow extends _PatchRow {
  const _HunkRow(this.hunk);
  final GitPatchHunk hunk;
}

final class _LineRow extends _PatchRow {
  const _LineRow(this.line);
  final GitPatchLine line;
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final styles = TpTextStyles.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(text, textAlign: TextAlign.center, style: styles.mutedSm),
      ),
    );
  }
}

/// Diff preview colours, resolved once per build from the active brightness.
class _DiffColors {
  const _DiffColors({
    required this.addBg,
    required this.addFg,
    required this.delBg,
    required this.delFg,
    required this.contextFg,
    required this.headerFg,
  });

  final Color addBg;
  final Color addFg;
  final Color delBg;
  final Color delFg;
  final Color contextFg;
  final Color headerFg;

  factory _DiffColors.of(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return _DiffColors(
      addBg: dark ? const Color(0xFF1E3A28) : const Color(0xFFE6FFEC),
      addFg: dark ? const Color(0xFF7EE2A8) : const Color(0xFF116329),
      delBg: dark ? const Color(0xFF46262A) : const Color(0xFFFFEBE9),
      delFg: dark ? const Color(0xFFFF9A93) : const Color(0xFF82071E),
      contextFg: cs.onSurfaceVariant,
      headerFg: cs.onSurfaceVariant,
    );
  }
}
