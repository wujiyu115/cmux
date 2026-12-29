import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../models/git_status.dart';

/// The single dynamic primary action pinned to the bottom of the Source
/// Control panel.
///
/// Priority order (see [resolveScmPrimaryAction]):
/// 1. conflicts → resolve-conflicts prompt wins over everything else;
/// 2. staged changes → commit only what is staged;
/// 3. only unstaged changes → stage everything;
/// 4. clean tree → branch/upstream state decides publish / push /
///    fast-forward pull / diverged hint / up to date.
///
/// Never auto-merges and never force-pushes: a diverged branch is surfaced as
/// a state that needs manual handling, not as an action.
enum ScmPrimaryActionKind {
  resolveConflicts,
  commitStaged,
  stageAll,
  publish,
  push,
  pullFastForward,
  diverged,
  synced,
}

/// Resolved primary-action state for a [GitRepoStatus] snapshot.
@immutable
class ScmPrimaryAction {
  const ScmPrimaryAction({
    required this.kind,
    required this.enabled,
    this.stagedCount = 0,
    this.ahead = 0,
    this.behind = 0,
  });

  final ScmPrimaryActionKind kind;

  /// Whether the action may run (ignoring a separate `busy` flag).
  final bool enabled;
  final int stagedCount;
  final int ahead;
  final int behind;

  @override
  bool operator ==(Object other) =>
      other is ScmPrimaryAction &&
      other.kind == kind &&
      other.enabled == enabled &&
      other.stagedCount == stagedCount &&
      other.ahead == ahead &&
      other.behind == behind;

  @override
  int get hashCode => Object.hash(kind, enabled, stagedCount, ahead, behind);
}

/// Picks the primary action for [status] (conflicts > staged > unstaged >
/// clean-tree upstream state).
ScmPrimaryAction resolveScmPrimaryAction(GitRepoStatus status) {
  final stagedCount = status.staged.length;
  final ahead = status.ahead;
  final behind = status.behind;

  ScmPrimaryAction withCounts(ScmPrimaryActionKind kind, bool enabled) =>
      ScmPrimaryAction(
        kind: kind,
        enabled: enabled,
        stagedCount: stagedCount,
        ahead: ahead,
        behind: behind,
      );

  if (status.hasConflicts) {
    return withCounts(ScmPrimaryActionKind.resolveConflicts, true);
  }
  if (stagedCount > 0) {
    return withCounts(ScmPrimaryActionKind.commitStaged, true);
  }
  if (status.unstaged.isNotEmpty) {
    return withCounts(ScmPrimaryActionKind.stageAll, true);
  }
  // Clean tree from here on.
  final detached = status.branch == null;
  if (detached || status.upstream == null) {
    // A detached HEAD cannot publish a branch; keep the button disabled.
    return withCounts(ScmPrimaryActionKind.publish, !detached);
  }
  if (ahead > 0 && behind > 0) {
    return withCounts(ScmPrimaryActionKind.diverged, false);
  }
  if (behind > 0) {
    return withCounts(ScmPrimaryActionKind.pullFastForward, true);
  }
  if (ahead > 0) {
    return withCounts(ScmPrimaryActionKind.push, true);
  }
  return withCounts(ScmPrimaryActionKind.synced, false);
}

/// Bottom primary-action bar: optional status hint line plus the single
/// primary button. Narrow-width safe (label ellipsizes, button fills width).
class ScmPrimaryActionBar extends StatelessWidget {
  const ScmPrimaryActionBar({
    required this.action,
    required this.busy,
    required this.onResolveConflicts,
    required this.onCommit,
    required this.onStageAll,
    required this.onPublish,
    required this.onPush,
    required this.onPullFastForward,
    super.key,
  });

  final ScmPrimaryAction action;
  final bool busy;
  final VoidCallback onResolveConflicts;
  final VoidCallback onCommit;
  final VoidCallback onStageAll;
  final VoidCallback onPublish;
  final VoidCallback onPush;
  final VoidCallback onPullFastForward;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final off = busy || !action.enabled;

    final (IconData icon, String label) = switch (action.kind) {
      ScmPrimaryActionKind.resolveConflicts => (
        Icons.warning_amber_rounded,
        l10n.scmDesktopResolveConflicts,
      ),
      ScmPrimaryActionKind.commitStaged => (
        Icons.check,
        '${l10n.scmDesktopCommitStaged} (${action.stagedCount})',
      ),
      ScmPrimaryActionKind.stageAll => (Icons.add, l10n.gitStageAll),
      ScmPrimaryActionKind.publish => (
        Icons.cloud_upload_outlined,
        l10n.scmDesktopPublish,
      ),
      ScmPrimaryActionKind.push => (Icons.upload_outlined, l10n.gitPush),
      ScmPrimaryActionKind.pullFastForward => (
        Icons.download_outlined,
        l10n.scmDesktopPullFastForward,
      ),
      ScmPrimaryActionKind.diverged => (
        Icons.call_split,
        l10n.scmDesktopDiverged,
      ),
      ScmPrimaryActionKind.synced => (
        Icons.check_circle_outline,
        l10n.scmDesktopSynced,
      ),
    };

    final VoidCallback? onPressed = switch (action.kind) {
      ScmPrimaryActionKind.resolveConflicts => busy ? null : onResolveConflicts,
      ScmPrimaryActionKind.commitStaged => off ? null : onCommit,
      ScmPrimaryActionKind.stageAll => off ? null : onStageAll,
      ScmPrimaryActionKind.publish => off ? null : onPublish,
      ScmPrimaryActionKind.push => off ? null : onPush,
      ScmPrimaryActionKind.pullFastForward => off ? null : onPullFastForward,
      ScmPrimaryActionKind.diverged || ScmPrimaryActionKind.synced => null,
    };

    final hint = switch (action.kind) {
      ScmPrimaryActionKind.resolveConflicts => l10n.scmDesktopConflictHint,
      ScmPrimaryActionKind.diverged => l10n.scmDesktopDivergedHint,
      _ => null,
    };
    final hintColor = action.kind == ScmPrimaryActionKind.resolveConflicts
        ? cs.error
        : cs.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hint != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                action.kind == ScmPrimaryActionKind.resolveConflicts
                    ? Icons.error_outline
                    : Icons.info_outline,
                size: 14,
                color: hintColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  hint,
                  style: TpTextStyles.of(context).xsColored(hintColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        FilledButton(
          key: const Key('scm-primary-action'),
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(38),
            maximumSize: Size.infinite,
            visualDensity: VisualDensity.standard,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            backgroundColor:
                action.kind == ScmPrimaryActionKind.resolveConflicts
                ? cs.error
                : null,
            foregroundColor:
                action.kind == ScmPrimaryActionKind.resolveConflicts
                ? cs.onError
                : cs.onPrimary,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: context.tpIconSizes.sm,
                color: onPressed == null
                    ? cs.onSurface.withValues(alpha: 0.38)
                    : null,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
