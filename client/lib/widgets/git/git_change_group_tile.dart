import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../services/git/git_changes_visible_rows.dart';

/// Collapsible group header row for the grouped git changes list.
///
/// Sized to [kGitChangesRowExtent] so headers and file rows share one fixed
/// extent list. Tapping the header toggles the group.
class GitChangeGroupHeader extends StatelessWidget {
  const GitChangeGroupHeader({
    required this.title,
    required this.count,
    required this.collapsed,
    required this.onToggleCollapsed,
    this.totalCount,
    this.actions = const [],
    this.highlight = false,
    super.key,
  });

  final String title;
  final int count;

  /// Unfiltered group size; shown as `count / totalCount` when a search
  /// filter narrows the group.
  final int? totalCount;
  final bool collapsed;
  final VoidCallback onToggleCollapsed;
  final List<Widget> actions;

  /// Conflict groups paint their title in the error color.
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final filtered = totalCount != null && totalCount != count;

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onToggleCollapsed,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal:
                  kGitChangesNodePaddingLeft +
                  kGitChangesRowHorizontalPadding +
                  kGitChangesRowScrollbarGutter,
              vertical: kGitChangesRowVerticalPadding,
            ),
            child: OverflowBox(
              maxWidth: double.infinity,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                height: kGitChangesNodeHeight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: AnimatedRotation(
                        turns: collapsed ? 0.0 : 0.25,
                        duration: const Duration(milliseconds: 150),
                        child: Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: highlight ? cs.error : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      title,
                      maxLines: 1,
                      style: styles.xsBoldWideColored(
                        highlight ? cs.error : cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _countBadge(context, cs, filtered),
                    if (actions.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      ...actions,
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

  Widget _countBadge(BuildContext context, ColorScheme cs, bool filtered) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        filtered ? '$count/$totalCount' : '$count',
        style: TpTextStyles.of(context).xsColored(cs.onSurfaceVariant),
      ),
    );
  }
}
