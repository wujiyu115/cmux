import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../l10n/l10n_extensions.dart';
import '../mobile_layout.dart';
import 'mobile_git_models.dart';

/// Full-width informational strip inside the changes view (legacy host,
/// offline, conflicts, truncated list).
class MobileGitBanner extends StatelessWidget {
  const MobileGitBanner(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    padding: const EdgeInsets.symmetric(
      horizontal: MobileLayout.gutter,
      vertical: MobileLayout.smallGap,
    ),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

/// Centered placeholder for empty/error/stale states with a manual refresh.
class MobileGitMessage extends StatelessWidget {
  const MobileGitMessage(this.text, {super.key, this.onRefresh});

  final String text;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(MobileLayout.sectionGap),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (onRefresh != null) ...[
              const SizedBox(height: MobileLayout.gap),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, MobileLayout.touch),
                ),
                onPressed: () => onRefresh!(),
                child: Text(l.gitRefresh),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Branch, ahead/behind, staged/unstaged counts and upstream of the snapshot.
class MobileGitStatusHeader extends StatelessWidget {
  const MobileGitStatusHeader({super.key, required this.snapshot});

  final MobileGitSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final branch = snapshot.branch.isEmpty ? 'HEAD' : snapshot.branch;
    final staged = snapshot.stagedCount > 0
        ? snapshot.stagedCount
        : snapshot.staged.length;
    final unstaged = snapshot.unstagedCount > 0
        ? snapshot.unstagedCount
        : snapshot.unstaged.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MobileLayout.gutter,
        MobileLayout.smallGap,
        MobileLayout.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_tree_outlined, size: 20),
              const SizedBox(width: MobileLayout.smallGap),
              Expanded(
                child: Text(
                  branch,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              Text(
                l.gitAheadBehind(snapshot.ahead, snapshot.behind),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${l.gitStagedChanges} $staged · ${l.gitChanges} $unstaged',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (snapshot.isModern)
            Text(
              '${l.scmPUpstream}: ${snapshot.upstream ?? l.scmPNoUpstream}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

/// Commit message composer with commit/push/pull actions. The controller is
/// owned by the caller so the draft survives rebuilds and tab switches.
class MobileGitComposer extends StatelessWidget {
  const MobileGitComposer({
    super.key,
    required this.controller,
    required this.branch,
    required this.upstream,
    required this.conflicts,
    required this.onChanged,
    required this.onCommit,
    required this.onPush,
    required this.onPull,
  });

  final TextEditingController controller;
  final String branch;
  final String? upstream;
  final bool conflicts;
  final ValueChanged<String> onChanged;
  final VoidCallback? onCommit;
  final VoidCallback? onPush;
  final VoidCallback? onPull;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MobileLayout.gutter,
        MobileLayout.gap,
        MobileLayout.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.gitCommit, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: MobileLayout.smallGap),
          TpTextarea(
            controller: controller,
            minHeight: 96,
            maxHeight: 160,
            resizable: false,
            decoration: InputDecoration(
              hintText: l.gitCommitMessageHint(branch),
            ),
            onChanged: onChanged,
          ),
          const SizedBox(height: MobileLayout.smallGap),
          Wrap(
            spacing: MobileLayout.smallGap,
            runSpacing: MobileLayout.smallGap,
            children: [
              TpButton(onPressed: onCommit, child: Text(l.gitCommit)),
              TpButton(
                variant: TpButtonVariant.secondary,
                onPressed: onPush,
                child: Text(l.gitPush),
              ),
              TpButton(
                variant: TpButtonVariant.secondary,
                onPressed: onPull,
                child: Text(l.gitPull),
              ),
            ],
          ),
          if (upstream == null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l.scmPPushNeedsUpstream,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (conflicts)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l.scmPConflict,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}
