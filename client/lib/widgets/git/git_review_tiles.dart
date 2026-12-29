part of 'git_review_panel.dart';

/// Placeholder empty pane (nothing selected) — shares the localized hint.
class _ReviewHint extends StatelessWidget {
  const _ReviewHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TpTextStyles.of(context).mutedMd,
        ),
      ),
    );
  }
}

class _CommitTile extends StatefulWidget {
  const _CommitTile({
    super.key,
    required this.commit,
    required this.selected,
    required this.onTap,
    this.graphRow,
    this.graphLanes,
    this.refs = const [],
  });

  final GitReviewCommit commit;
  final bool selected;
  final VoidCallback onTap;

  /// Graph row (lanes, edges, node) drawn left of the commit text.
  final GitGraphRow? graphRow;

  /// Lanes reserved across the whole list so every row lines up.
  final int? graphLanes;

  /// Decorations (`HEAD`, branches, tags) rendered under the subject.
  final List<GitReviewRef> refs;

  @override
  State<_CommitTile> createState() => _CommitTileState();
}

class _CommitTileState extends State<_CommitTile> {
  var _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final commit = widget.commit;
    final graphRow = widget.graphRow;
    final graphWidth = graphRow == null
        ? 0.0
        : GitGraphRowView.widthFor(widget.graphLanes ?? graphRow.laneCount);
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
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                if (graphRow != null)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: graphWidth,
                    child: IgnorePointer(
                      child: GitGraphRowView(
                        row: graphRow,
                        selected: widget.selected,
                        laneCount: widget.graphLanes,
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(
                    left: graphRow == null ? 0 : graphWidth + 6,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        commit.subject,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: widget.selected
                            ? styles.md.copyWith(fontWeight: FontWeight.w600)
                            : styles.md,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_GitReviewPanelState._shortSha(commit.sha)} · '
                        '${commit.author} · '
                        '${_GitReviewPanelState._formatDate(commit.date)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: styles.mutedSm,
                      ),
                      if (widget.refs.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        GitGraphRefChips(refs: widget.refs),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One changed file row in the history / compare lists (no stage action).
class _ReviewFilePathTile extends StatefulWidget {
  const _ReviewFilePathTile({
    super.key,
    required this.change,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  final GitFileChange change;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  State<_ReviewFilePathTile> createState() => _ReviewFilePathTileState();
}

class _ReviewFilePathTileState extends State<_ReviewFilePathTile> {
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
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 8),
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
                        ? styles.sm.copyWith(fontWeight: FontWeight.w600)
                        : styles.sm,
                  ),
                ),
                if (widget.trailing != null) widget.trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
