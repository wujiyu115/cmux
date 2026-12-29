import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_changes_visible_rows.dart';

import 'package:shared_ui/shared_ui.dart';

/// Folder row in the git changes tree view.
class GitChangeFolderTile extends StatefulWidget {
  const GitChangeFolderTile({
    required this.folderPath,
    required this.name,
    required this.depth,
    required this.cubit,
    this.onStage,
    this.onUnstage,
    this.onTap,
    this.selected = false,
    this.partiallySelected = false,
    this.selectionActive = false,
    this.onToggleSelect,
    this.countLabel,
    this.expanded,
    this.hoverEnabled = true,
    super.key,
  });

  final String folderPath;
  final String name;
  final int depth;
  final GitCubit cubit;
  final VoidCallback? onStage;
  final VoidCallback? onUnstage;

  /// Folder tap override (modifier-click selection); defaults to toggling the
  /// folder's expanded state.
  final VoidCallback? onTap;

  /// True when every displayed change under this folder is selected.
  final bool selected;

  /// True when some (but not all) displayed changes are selected.
  final bool partiallySelected;

  /// True when a selection exists, so the leading checkbox slot is shown.
  final bool selectionActive;

  /// Toggles the selection of every displayed change under this folder.
  final VoidCallback? onToggleSelect;

  /// Optional trailing count hint (e.g. filtered folder totals).
  final String? countLabel;

  /// Expansion override used while a search filter auto-expands folders.
  final bool? expanded;
  final bool hoverEnabled;

  @override
  State<GitChangeFolderTile> createState() => _GitChangeFolderTileState();
}

class _GitChangeFolderTileState extends State<GitChangeFolderTile> {
  var _hovered = false;

  @override
  void didUpdateWidget(covariant GitChangeFolderTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.hoverEnabled && _hovered) {
      _hovered = false;
    }
  }

  void _setHovered(bool value) {
    if (!widget.hoverEnabled || _hovered == value) return;
    setState(() => _hovered = value);
  }

  List<Widget> _actions(BuildContext context) {
    final l10n = context.l10n;
    final actions = <Widget>[];
    if (widget.onUnstage != null) {
      actions.add(
        TpIconButton(
          icon: Icons.remove,
          compact: true,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.gitUnstageFolder,
          onTap: widget.onUnstage!,
        ),
      );
    }
    if (widget.onStage != null) {
      actions.add(
        TpIconButton(
          icon: Icons.add,
          compact: true,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.gitStageFolder,
          onTap: widget.onStage!,
        ),
      );
    }
    return actions;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isExpanded =
        widget.expanded ??
        context.select<GitCubit, bool>(
          (c) => c.state.expandedFolderPaths.contains(widget.folderPath),
        );
    final rowColor = _hovered
        ? TpHover.defaultHoverColor(context)
        : (widget.selected || widget.partiallySelected
              ? cs.primary.withValues(alpha: 0.10)
              : null);
    final showActions =
        _hovered && (widget.onStage != null || widget.onUnstage != null);
    final showSelection =
        widget.selectionActive && widget.onToggleSelect != null;

    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) => _setHovered(true),
        onExit: (_) => _setHovered(false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap:
              widget.onTap ??
              () => widget.cubit.toggleFolderExpanded(widget.folderPath),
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
                    if (showSelection)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onToggleSelect,
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: Icon(
                            widget.selected
                                ? Icons.check_box
                                : widget.partiallySelected
                                ? Icons.indeterminate_check_box
                                : Icons.check_box_outline_blank,
                            size: 15,
                            color: widget.selected || widget.partiallySelected
                                ? cs.primary
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: AnimatedRotation(
                        turns: isExpanded ? 0.25 : 0.0,
                        duration: const Duration(milliseconds: 150),
                        child: Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Icon(
                      isExpanded ? Icons.folder_open : Icons.folder_outlined,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.name,
                      maxLines: 1,
                      style: TpTextStyles.of(context).md,
                    ),
                    if (widget.countLabel != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        widget.countLabel!,
                        maxLines: 1,
                        style: TpTextStyles.of(context)
                            .xsColored(cs.onSurfaceVariant),
                      ),
                    ],
                    if (showActions) ...[
                      const SizedBox(width: 8),
                      ..._actions(context),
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
