import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../l10n/l10n_extensions.dart';
import '../../models/git_status.dart';
import '../../services/git/git_changes_visible_rows.dart';

import 'package:shared_ui/shared_ui.dart';

import '../file_icon_widget.dart';

/// One changed file row in the source control changes tree.
///
/// Shows a status badge + file name; trailing actions depend on the area:
/// staged rows offer "unstage", unstaged rows offer "discard" + "stage".
/// Tapping the row opens the diff.
///
/// A null [onStage] / [onUnstage] / [onDiscard] hides that action, which is
/// how unresolved conflict rows drop the discard button. [onTap] overrides the
/// row tap (used for modifier-click multi-selection); when it is null the row
/// opens the diff.
///
/// In [flat] mode the label shows the full repo-relative path with a dimmed
/// directory prefix instead of the bare basename.
class GitChangeTile extends StatefulWidget {
  const GitChangeTile({
    required this.change,
    required this.depth,
    required this.onOpenDiff,
    this.onStage,
    this.onUnstage,
    this.onDiscard,
    this.onPatch,
    this.onTap,
    this.selected = false,
    this.selectionActive = false,
    this.onToggleSelect,
    this.hoverEnabled = true,
    this.flat = false,
    super.key,
  });

  final GitFileChange change;
  final int depth;
  final VoidCallback onOpenDiff;
  final VoidCallback? onStage;
  final VoidCallback? onUnstage;
  final VoidCallback? onDiscard;
  final VoidCallback? onPatch;

  /// Row tap override (modifier-click selection); defaults to [onOpenDiff].
  final VoidCallback? onTap;

  /// True when this row is part of the current multi-selection.
  final bool selected;

  /// True when a selection exists, so the leading checkbox slot is shown.
  final bool selectionActive;

  /// Toggles this row's selection from its leading checkbox.
  final VoidCallback? onToggleSelect;
  final bool hoverEnabled;

  /// Flat view: label shows the dimmed directory prefix + basename.
  final bool flat;

  @override
  State<GitChangeTile> createState() => _GitChangeTileState();
}

class _GitChangeTileState extends State<GitChangeTile> {
  var _hovered = false;

  @override
  void didUpdateWidget(covariant GitChangeTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.hoverEnabled && _hovered) {
      _hovered = false;
    }
  }

  void _setHovered(bool value) {
    if (!widget.hoverEnabled || _hovered == value) return;
    setState(() => _hovered = value);
  }

  Color _badgeColor(ColorScheme cs) => switch (widget.change.kind) {
    GitChangeKind.added => const Color(0xFF2EA043),
    GitChangeKind.untracked => const Color(0xFF2EA043),
    GitChangeKind.deleted => cs.error,
    GitChangeKind.conflicted => cs.error,
    GitChangeKind.renamed => cs.primary,
    GitChangeKind.modified => const Color(0xFFB58900),
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final change = widget.change;
    final name = p.basename(change.path);
    final rowColor = widget.selected
        ? cs.primary.withValues(alpha: 0.14)
        : (_hovered ? TpHover.defaultHoverColor(context) : null);

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => _setHovered(true),
        onExit: (_) => _setHovered(false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap ?? widget.onOpenDiff,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            clipBehavior: Clip.none,
            decoration: rowColor != null
                ? BoxDecoration(
                    color: rowColor,
                    borderRadius: BorderRadius.circular(6),
                  )
                : null,
            padding: EdgeInsets.fromLTRB(
              widget.depth * kGitChangesIndentWidth +
                  kGitChangesNodePaddingLeft +
                  kGitChangesRowHorizontalPadding,
              kGitChangesRowVerticalPadding,
              kGitChangesNodePaddingRight +
                  kGitChangesRowHorizontalPadding +
                  kGitChangesRowScrollbarGutter,
              kGitChangesRowVerticalPadding,
            ),
            child: OverflowBox(
              maxWidth: double.infinity,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                height: kGitChangesNodeHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.selectionActive && widget.onToggleSelect != null)
                      _selectionBox(cs),
                    const SizedBox(width: 16),
                    FileIconWidget(fileName: name),
                    const SizedBox(width: 6),
                    _buildLabel(context, cs, name),
                    const SizedBox(width: 8),
                    if (_hovered && _actions(context).isNotEmpty)
                      ..._actions(context)
                    else
                      _badge(cs),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(BuildContext context, ColorScheme cs, String name) {
    final styles = TpTextStyles.of(context);
    if (!widget.flat) {
      return Text(name, maxLines: 1, style: styles.md);
    }
    final normalized = p.posix.normalize(widget.change.path);
    final dir = p.posix.dirname(normalized);
    final prefix = dir == '.' || dir.isEmpty ? '' : '$dir/';
    if (prefix.isEmpty) {
      return Text(name, maxLines: 1, style: styles.md);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: prefix, style: styles.mdColored(cs.onSurfaceVariant)),
          TextSpan(text: name, style: styles.md),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _selectionBox(ColorScheme cs) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: widget.onToggleSelect,
    child: SizedBox(
      width: 16,
      height: 16,
      child: Icon(
        widget.selected ? Icons.check_box : Icons.check_box_outline_blank,
        size: 15,
        color: widget.selected ? cs.primary : cs.onSurfaceVariant,
      ),
    ),
  );

  Widget _badge(ColorScheme cs) {
    final badge = SizedBox(
      width: 22,
      child: Text(
        widget.change.badge,
        textAlign: TextAlign.center,
        style: TpTextStyles.of(context).smBoldColored(_badgeColor(cs)),
      ),
    );
    if (widget.change.kind != GitChangeKind.conflicted) return badge;
    // Unresolved conflicts cannot be discarded from the row; the tooltip
    // explains why the discard action is missing.
    return Tooltip(message: context.l10n.scmListConflictHint, child: badge);
  }

  List<Widget> _actions(BuildContext context) {
    final l10n = context.l10n;
    return [
      if (widget.onPatch != null)
        TpIconButton(
          icon: Icons.playlist_add_check,
          compact: true,
          size: TpIconButton.kCompactSize,
          tooltip: widget.change.staged
              ? l10n.scmSelectUnstage
              : l10n.scmSelectStage,
          onTap: widget.onPatch,
        ),
      if (widget.onDiscard != null)
        TpIconButton(
          icon: Icons.undo,
          compact: true,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.gitDiscard,
          onTap: widget.onDiscard,
        ),
      if (widget.onUnstage != null)
        TpIconButton(
          icon: Icons.remove,
          compact: true,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.gitUnstage,
          onTap: widget.onUnstage,
        ),
      if (widget.onStage != null)
        TpIconButton(
          icon: Icons.add,
          compact: true,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.gitStage,
          onTap: widget.onStage,
        ),
    ];
  }
}
