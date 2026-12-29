part of 'git_combined_review_dialog.dart';

/// Cache/selection identity for one changed file.
class _ReviewRow {
  const _ReviewRow(this.change);

  factory _ReviewRow.of(GitFileChange change) => _ReviewRow(change);

  final GitFileChange change;

  String get key => '${change.staged ? 's' : 'w'}:${change.path}';
}

sealed class _ReviewItem {
  const _ReviewItem();
}

class _SectionItem extends _ReviewItem {
  const _SectionItem({required this.staged, required this.count});

  final bool staged;
  final int count;
}

class _EmptySectionItem extends _ReviewItem {
  const _EmptySectionItem({required this.staged});

  /// Mentioned so callers read symmetrically; the hint text is shared.
  final bool staged;
}

class _FileItem extends _ReviewItem {
  const _FileItem({required this.row});

  final _ReviewRow row;
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.staged,
    required this.count,
    required this.busy,
    this.onStageAll,
    this.onUnstageAll,
  });

  final bool staged;
  final int count;
  final bool busy;
  final VoidCallback? onStageAll;
  final VoidCallback? onUnstageAll;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final spacing = context.tpSpacing;
    final label = staged ? l10n.gitStagedChanges : l10n.gitChanges;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.md,
        spacing.md,
        spacing.xs,
        spacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$label $count',
              overflow: TextOverflow.ellipsis,
              style: styles.mutedSm.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (onStageAll != null)
            TpIconButton(
              icon: Icons.add_circle_outline_rounded,
              tooltip: l10n.gitStageAll,
              compact: true,
              enabled: !busy,
              color: cs.onSurfaceVariant,
              onTap: onStageAll!,
            ),
          if (onUnstageAll != null)
            TpIconButton(
              icon: Icons.remove_circle_outline_rounded,
              tooltip: l10n.gitUnstageAll,
              compact: true,
              enabled: !busy,
              color: cs.onSurfaceVariant,
              onTap: onUnstageAll!,
            ),
        ],
      ),
    );
  }
}

class _EmptySectionRow extends StatelessWidget {
  const _EmptySectionRow();

  @override
  Widget build(BuildContext context) {
    final styles = TpTextStyles.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Text(context.l10n.gitNoChanges, style: styles.mutedSm),
    );
  }
}

class _ReviewFileRow extends StatefulWidget {
  const _ReviewFileRow({
    super.key,
    required this.change,
    required this.selected,
    required this.enabled,
    required this.onTap,
    required this.onStage,
    required this.onUnstage,
    required this.onPatch,
  });

  final GitFileChange change;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onStage;
  final VoidCallback onUnstage;
  final VoidCallback? onPatch;

  @override
  State<_ReviewFileRow> createState() => _ReviewFileRowState();
}

class _ReviewFileRowState extends State<_ReviewFileRow> {
  var _hovered = false;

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
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final change = widget.change;
    final background = widget.selected
        ? cs.primary.withValues(alpha: 0.14)
        : _hovered
        ? cs.onSurface.withValues(alpha: 0.06)
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.only(left: 8, right: 2),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  child: Text(
                    change.badge,
                    style: styles.xs.copyWith(
                      color: _badgeColor(cs),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    change.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: widget.selected
                        ? styles.md.copyWith(fontWeight: FontWeight.w600)
                        : styles.md,
                  ),
                ),
                if (widget.onPatch != null)
                  TpIconButton(
                    icon: Icons.playlist_add_check,
                    tooltip: change.staged
                        ? l10n.scmSelectUnstage
                        : l10n.scmSelectStage,
                    compact: true,
                    enabled: widget.enabled,
                    onTap: widget.onPatch,
                  ),
                if (change.kind == GitChangeKind.conflicted)
                  Tooltip(
                    message: l10n.scmListConflictHint,
                    child: Icon(Icons.warning_amber, size: 16, color: cs.error),
                  )
                else if (change.staged)
                  TpIconButton(
                    icon: Icons.remove_circle_outline_rounded,
                    tooltip: l10n.scmReviewUnstageFile,
                    compact: true,
                    enabled: widget.enabled,
                    color: cs.onSurfaceVariant,
                    onTap: widget.onUnstage,
                  )
                else
                  TpIconButton(
                    icon: Icons.add_circle_outline_rounded,
                    tooltip: l10n.scmReviewStageFile,
                    compact: true,
                    enabled: widget.enabled,
                    color: cs.onSurfaceVariant,
                    onTap: widget.onStage,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TpTextStyles.of(context).mutedMd,
        ),
      ),
    );
  }
}

/// Invisible drag strip that resizes the dialog from one edge/corner.
///
/// Must be wrapped in a [Positioned] by the enclosing [Stack].
class _ResizeHandle extends StatelessWidget {
  const _ResizeHandle({super.key, required this.cursor, required this.onDrag});

  final MouseCursor cursor;
  final ValueChanged<DragUpdateDetails> onDrag;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: onDrag,
        child: const SizedBox.expand(),
      ),
    );
  }
}
