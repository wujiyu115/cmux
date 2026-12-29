import 'package:flutter/material.dart';

import '../../../services/git/git_patch.dart';
import '../../../theme/app_fonts.dart';
import '../../../theme/app_typography_scale.dart';
import '../mobile_layout.dart';

/// `@@ … @@` row of the line-selection list: one checkbox toggles every
/// selectable line of that block, the same grouping the desktop dialog uses.
class MobileGitPatchHunkRow extends StatelessWidget {
  const MobileGitPatchHunkRow({
    super.key,
    required this.hunk,
    required this.selected,
    required this.enabled,
    required this.onToggle,
  });

  final GitPatchHunk hunk;

  /// True when every selectable line of the hunk is already selected.
  final bool selected;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final selectable = hunk.selectableLines.isNotEmpty;
    final style = appMonoTextStyle(
      context,
      fontSize: context.appTypography.bodySmall,
    );
    return Container(
      color: cs.surfaceContainerHighest,
      child: Row(
        children: [
          SizedBox(
            width: MobileLayout.touch,
            child: selectable
                ? Checkbox(
                    value: selected,
                    onChanged: enabled ? (_) => onToggle() : null,
                  )
                : null,
          ),
          Expanded(
            child: Text(
              hunk.header,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: MobileLayout.smallGap),
        ],
      ),
    );
  }
}

/// One content line of a hunk. Selectable lines (additions and deletions) get a
/// checkbox; context lines keep the same indent so the code stays aligned and
/// still wraps instead of scrolling sideways on a 320dp screen.
class MobileGitPatchLineRow extends StatelessWidget {
  const MobileGitPatchLineRow({
    super.key,
    required this.line,
    required this.selected,
    required this.enabled,
    required this.onToggle,
  });

  final GitPatchLine line;
  final bool selected;
  final bool enabled;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = appMonoTextStyle(
      context,
      fontSize: context.appTypography.bodySmall,
    );
    final Color? background = line.isAddition
        ? cs.primary.withValues(alpha: 0.14)
        : line.isDeletion
        ? cs.error.withValues(alpha: 0.12)
        : null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: MobileLayout.touch,
          child: line.selectable
              ? Checkbox(
                  value: selected,
                  onChanged: enabled ? (_) => onToggle() : null,
                )
              : null,
        ),
        Expanded(
          child: Container(
            color: background,
            padding: const EdgeInsets.only(
              right: MobileLayout.smallGap,
              top: 2,
              bottom: 2,
            ),
            child: Text(
              line.text,
              style: style.copyWith(
                color: cs.onSurface,
                fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
