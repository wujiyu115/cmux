import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';

/// Commands exposed by the header overflow menu (top-right of the panel).
enum ScmHeaderCommand {
  remotes,
  stash,
  revision,
  pullRequests,
  inspect,
  conflicts,
  pullFastForward,
  push,
  publish,
  stageAll,
  unstageAll,
  refresh,
}

/// Top strip of the Source Control panel: current branch (tap to switch),
/// tracking branch with ahead/behind counts, busy spinner, refresh and the
/// operation overflow menu.
///
/// Narrow-width safe: branch + tracking stack in a single flexible column and
/// every line ellipsizes.
class ScmHeader extends StatelessWidget {
  const ScmHeader({
    required this.branch,
    required this.upstream,
    required this.ahead,
    required this.behind,
    required this.busy,
    required this.hasConflicts,
    required this.onBranchTap,
    required this.onCommand,
    required this.canPullFastForward,
    required this.canPush,
    required this.canPublish,
    required this.canStageAll,
    required this.canUnstageAll,
    this.local = false,
    this.canInspect = false,
    super.key,
  });

  /// Current branch name, or null when HEAD is detached.
  final String? branch;
  final String? upstream;
  final int ahead;
  final int behind;
  final bool busy;
  final bool hasConflicts;
  final VoidCallback onBranchTap;
  final ValueChanged<ScmHeaderCommand> onCommand;
  final bool canPullFastForward;
  final bool canPush;
  final bool canPublish;
  final bool canStageAll;
  final bool canUnstageAll;
  final bool local;
  final bool canInspect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;

    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: l10n.gitSwitchBranch,
            child: InkWell(
              onTap: onBranchTap,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.account_tree_outlined,
                      size: 16,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  branch ?? l10n.scmDesktopDetachedHead,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TpTextStyles.of(context).smSemibold,
                                ),
                              ),
                              if (hasConflicts) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.warning_amber_rounded,
                                  size: 14,
                                  color: cs.error,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            scmTrackingSummary(
                              l10n: l10n,
                              upstream: upstream,
                              ahead: ahead,
                              behind: behind,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TpTextStyles.of(context)
                                .xsColored(cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (busy)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        TpIconButton(
          icon: Icons.refresh,
          compact: true,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.gitRefresh,
          onTap: () => onCommand(ScmHeaderCommand.refresh),
        ),
        TpActionMenuButton(
          key: const Key('scm-header-menu'),
          tooltip: l10n.scmDesktopMoreActions,
          icon: Icon(Icons.more_horiz, size: context.tpIconSizes.sm),
          size: TpIconButton.kCompactSize,
          specs: [
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.remotes,
              icon: Icons.cloud_outlined,
              label: l10n.scmManageRemotes,
              enabled: !busy,
            ),
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.pullFastForward,
              icon: Icons.download_outlined,
              label: l10n.scmDesktopPullFastForward,
              enabled: canPullFastForward,
            ),
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.push,
              icon: Icons.upload_outlined,
              label: l10n.gitPush,
              enabled: canPush,
            ),
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.publish,
              icon: Icons.cloud_upload_outlined,
              label: l10n.scmDesktopPublish,
              enabled: canPublish,
            ),
            const TpActionMenuSpec.divider(),
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.stageAll,
              icon: Icons.add,
              label: l10n.gitStageAll,
              enabled: canStageAll,
            ),
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.unstageAll,
              icon: Icons.remove,
              label: l10n.gitUnstageAll,
              enabled: canUnstageAll,
            ),
            const TpActionMenuSpec.divider(),
            if (hasConflicts && local)
              TpActionMenuSpec.item(
                value: ScmHeaderCommand.conflicts,
                icon: Icons.difference_outlined,
                label: l10n.scmOpenConflicts,
                enabled: !busy,
              ),
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.stash,
              icon: Icons.inventory_2_outlined,
              label: l10n.scmOpenStash,
              enabled: !busy,
            ),
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.revision,
              icon: Icons.history,
              label: l10n.scmOpenRevision,
              enabled: !busy,
            ),
            if (local) ...[
              TpActionMenuSpec.item(
                value: ScmHeaderCommand.inspect,
                icon: Icons.auto_awesome_outlined,
                label: l10n.scmOpenInspect,
                enabled: !busy && canInspect,
              ),
              TpActionMenuSpec.item(
                value: ScmHeaderCommand.pullRequests,
                icon: Icons.merge_outlined,
                label: l10n.scmOpenPullRequests,
                enabled: !busy,
              ),
            ],
            const TpActionMenuSpec.divider(),
            TpActionMenuSpec.item(
              value: ScmHeaderCommand.refresh,
              icon: Icons.refresh,
              label: l10n.gitRefresh,
            ),
          ],
          onSelected: (value) {
            if (value is ScmHeaderCommand) onCommand(value);
          },
        ),
      ],
    );
  }
}

/// One-line tracking summary under the branch name: tracking branch (or
/// "no upstream") plus ahead/behind counts when present.
String scmTrackingSummary({
  required AppLocalizations l10n,
  required String? upstream,
  required int ahead,
  required int behind,
}) {
  final tracking = upstream == null
      ? l10n.scmDesktopNoUpstream
      : '${l10n.scmDesktopUpstreamLabel}: $upstream';
  if (ahead == 0 && behind == 0) return tracking;
  return '$tracking · ${l10n.gitAheadBehind(ahead, behind)}';
}
