import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_stash_service.dart';

String stashActionLabel(BuildContext context, GitStashAction action) {
  final l = context.l10n;
  return switch (action) {
    GitStashAction.save => l.scmStashSave,
    GitStashAction.apply => l.scmStashApply,
    GitStashAction.pop => l.scmStashPop,
    GitStashAction.drop => l.scmStashDrop,
  };
}

String stashProblemText(BuildContext context, GitStashProblem problem) {
  final l = context.l10n;
  return switch (problem) {
    GitStashProblem.failed => l.scmStashFailed,
    GitStashProblem.stale => l.scmStashStale,
    GitStashProblem.conflicts => l.scmStashConflicts,
    GitStashProblem.nothingToSave => l.scmStashNothing,
    GitStashProblem.invalidMessage => l.scmStashInvalidMessage,
    GitStashProblem.applyFailed => l.scmStashApplyFailed,
    GitStashProblem.appliedWithoutDrop => l.scmStashKept,
  };
}

String stashWorkspaceLabel(BuildContext context, GitStashShelf shelf) {
  final status = shelf.status;
  final head = status.headOid;
  return [
    status.branch ?? context.l10n.scmStashDetached,
    if (head != null) head.substring(0, head.length.clamp(0, 12)),
  ].join(' · ');
}

String stashEntryLabel(GitStashEntry entry) =>
    'stash@{${entry.index}} · ${entry.oid.substring(0, 12)}';

Future<bool> confirmGitStash(BuildContext context, GitStashPlan plan) async {
  final shelf = plan.shelf;
  final action = plan.action;
  final entry = plan.entry;
  final untracked = shelf.untracked;
  final unstaged = shelf.status.unstaged.length - untracked;
  return await showDialog<bool>(
        context: context,
        builder: (context) {
          final l = context.l10n;
          final destructive =
              action == GitStashAction.drop || action == GitStashAction.pop;
          final warning = switch (action) {
            GitStashAction.save => l.scmStashSaveWarning,
            GitStashAction.apply => l.scmStashApplyWarning,
            GitStashAction.pop => l.scmStashPopWarning,
            GitStashAction.drop => l.scmStashDropWarning,
          };
          return AlertDialog(
            scrollable: true,
            insetPadding: const EdgeInsets.all(16),
            title: Text(stashActionLabel(context, action)),
            content: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shelf.root),
                  Text(stashWorkspaceLabel(context, shelf)),
                  const SizedBox(height: 8),
                  if (entry != null) ...[
                    Text(stashEntryLabel(entry)),
                    Text(entry.subject),
                  ],
                  if (action == GitStashAction.save) ...[
                    if (plan.message.isNotEmpty) Text(plan.message),
                    Text(
                      plan.includeUntracked
                          ? l.scmStashUntracked
                          : l.scmStashTrackedOnly,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    '${l.scmStashStaged} ${shelf.status.staged.length} · '
                    '${l.scmStashUnstaged} $unstaged · '
                    '${l.scmStashNewFiles} $untracked',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    warning,
                    style: destructive
                        ? TextStyle(color: Theme.of(context).colorScheme.error)
                        : null,
                  ),
                ],
              ),
            ),
            actions: [
              TpButton(
                autofocus: true,
                variant: TpButtonVariant.outline,
                size: TpControlSize.small,
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.scmStashCancel),
              ),
              TpButton(
                key: const ValueKey('stash-confirm'),
                variant: destructive
                    ? TpButtonVariant.destructive
                    : TpButtonVariant.primary,
                size: TpControlSize.small,
                onPressed: () => Navigator.pop(context, true),
                child: Text(stashActionLabel(context, action)),
              ),
            ],
          );
        },
      ) ??
      false;
}
