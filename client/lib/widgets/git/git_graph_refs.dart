// Ref labels shown next to a commit row in the history graph (`HEAD`, local
// branches, remote-tracking branches and tags). Purely presentational — the
// names come from `git log --decorate=full`.

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../services/git/git_review_models.dart';

/// Compact, wrapping row of ref badges for one commit.
///
/// [maxVisible] caps how many badges are rendered before collapsing the rest
/// into a `+N` marker, so a 248dp tool panel keeps the subject readable.
class GitGraphRefChips extends StatelessWidget {
  const GitGraphRefChips({super.key, required this.refs, this.maxVisible = 2});

  final List<GitReviewRef> refs;
  final int maxVisible;

  @override
  Widget build(BuildContext context) {
    if (refs.isEmpty) return const SizedBox.shrink();
    final visible = refs.take(maxVisible).toList(growable: false);
    final hidden = refs.length - visible.length;
    final styles = TpTextStyles.of(context);
    return Wrap(
      spacing: 4,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final ref in visible) _RefChip(ref: ref),
        if (hidden > 0) Text('+$hidden', maxLines: 1, style: styles.mutedXs),
      ],
    );
  }
}

class _RefChip extends StatelessWidget {
  const _RefChip({required this.ref});

  final GitReviewRef ref;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final (Color background, Color foreground) = switch (ref.kind) {
      GitReviewRefKind.head => (cs.primary, cs.onPrimary),
      GitReviewRefKind.branch => (
        cs.primary.withValues(alpha: 0.16),
        cs.primary,
      ),
      GitReviewRefKind.remote => (
        cs.onSurface.withValues(alpha: 0.08),
        cs.onSurfaceVariant,
      ),
      GitReviewRefKind.tag => (
        const Color(0xFFF59E0B).withValues(alpha: 0.18),
        const Color(0xFFB45309),
      ),
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 108),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        ref.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: styles.xs.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
    );
  }
}
