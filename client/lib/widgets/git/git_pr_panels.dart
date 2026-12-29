// Presentational panels for [GitPrDialog]: the create form fields and the
// pull-request detail (metadata, review / merge actions, unified diff).
//
// Both widgets are stateless and callback-driven; every GitHub write is decided
// and confirmed by the dialog, never here.

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_pr_service.dart';

/// Abbreviated commit id for compact display.
String gitPrShortOid(String oid) {
  final trimmed = oid.trim();
  if (trimmed.isEmpty) return '—';
  return trimmed.length <= 12 ? trimmed : trimmed.substring(0, 12);
}

/// Localized label for a merge strategy.
String gitPrMergeMethodLabel(AppLocalizations l10n, GitPrMergeMethod method) =>
    switch (method) {
      GitPrMergeMethod.merge => l10n.scmPrMergeMethodMerge,
      GitPrMergeMethod.squash => l10n.scmPrMergeMethodSquash,
      GitPrMergeMethod.rebase => l10n.scmPrMergeMethodRebase,
    };

/// Localized label for a review action.
String gitPrReviewLabel(AppLocalizations l10n, GitPrReviewEvent event) =>
    switch (event) {
      GitPrReviewEvent.comment => l10n.scmPrReviewComment,
      GitPrReviewEvent.approve => l10n.scmPrReviewApprove,
      GitPrReviewEvent.requestChanges => l10n.scmPrReviewRequestChanges,
    };

/// Maps a validation failure to localized text. Anything else (gh exit codes,
/// transport output) becomes a generic failure: raw stderr may carry repository
/// URLs or tokens and is never rendered.
String gitPrDescribeError(AppLocalizations l10n, Object error) {
  if (error is GitPrValidationException) {
    return switch (error.error) {
      GitPrError.invalidRoot => l10n.scmPrErrInvalidRoot,
      GitPrError.notRepository => l10n.scmPrErrNotRepository,
      GitPrError.ghUnavailable => l10n.scmPrErrGhUnavailable,
      GitPrError.noGithubRepo => l10n.scmPrErrNoGithubRepo,
      GitPrError.invalidNumber => l10n.scmPrErrInvalidNumber,
      GitPrError.invalidBranch => l10n.scmPrErrInvalidBranch,
      GitPrError.notPushed => l10n.scmPrErrNotPushed,
      GitPrError.emptyTitle => l10n.scmPrErrTitleRequired,
      GitPrError.emptyReviewBody => l10n.scmPrErrReviewBodyRequired,
      GitPrError.prNotOpen => l10n.scmPrErrPrNotOpen,
      GitPrError.invalidHeadOid => l10n.scmPrErrInvalidHeadOid,
    };
  }
  return l10n.scmPrActionFailed;
}

/// Dialog header: title, repository slug, busy indicator and close/refresh.
class GitPrHeader extends StatelessWidget {
  const GitPrHeader({
    super.key,
    required this.slug,
    required this.busy,
    required this.loading,
    required this.onRefresh,
    required this.onClose,
  });

  final String? slug;
  final bool busy;
  final bool loading;
  final VoidCallback onRefresh;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final spacing = context.tpSpacing;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.lg,
        spacing.sm,
        spacing.xs,
        spacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.scmPrTitle,
                  overflow: TextOverflow.ellipsis,
                  style: styles.lgSemiboldSnug,
                ),
                if (slug != null)
                  Text(
                    slug!,
                    key: const ValueKey<String>('git-pr-repo'),
                    overflow: TextOverflow.ellipsis,
                    style: styles.mutedXs,
                  ),
              ],
            ),
          ),
          if (busy || (loading && slug == null))
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          TpIconButton(
            key: const ValueKey<String>('git-pr-refresh'),
            icon: Icons.refresh_rounded,
            tooltip: l10n.scmPrRefresh,
            compact: true,
            color: cs.onSurfaceVariant,
            enabled: !busy && !loading,
            onTap: onRefresh,
          ),
          TpIconButton(
            key: const ValueKey<String>('git-pr-close'),
            icon: Icons.close_rounded,
            tooltip: l10n.scmPrClose,
            compact: true,
            color: cs.onSurfaceVariant,
            onTap: onClose,
          ),
        ],
      ),
    );
  }
}

/// One selectable pull-request row.
class GitPrListTile extends StatelessWidget {
  const GitPrListTile({
    super.key,
    required this.pr,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final GitPrSummary pr;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        key: ValueKey<String>('git-pr-row-${pr.number}'),
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? cs.primaryContainer.withValues(alpha: 0.55)
                : cs.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '#${pr.number} ${pr.title}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: styles.smMedium,
              ),
              const SizedBox(height: 3),
              Text(
                '${pr.headRefName} → ${pr.baseRefName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: styles.mutedXs,
              ),
              if (pr.isDraft)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    l10n.scmPrDraft,
                    style: styles.xs.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Collapsible create-PR section (toggle button + form fields).
class GitPrCreateSection extends StatelessWidget {
  const GitPrCreateSection({
    super.key,
    required this.snapshot,
    required this.formOpen,
    required this.busy,
    required this.base,
    required this.head,
    required this.draft,
    required this.titleController,
    required this.bodyController,
    required this.onToggleForm,
    required this.onPickBase,
    required this.onPickHead,
    required this.onToggleDraft,
    required this.onEdited,
    required this.onSubmit,
    this.formError,
  });

  final GitPrSnapshot snapshot;
  final bool formOpen;
  final bool busy;
  final String? base;
  final String? head;
  final bool draft;
  final TextEditingController titleController;
  final TextEditingController bodyController;
  final VoidCallback onToggleForm;
  final ValueChanged<String> onPickBase;
  final ValueChanged<String> onPickHead;
  final VoidCallback onToggleDraft;
  final VoidCallback onEdited;
  final VoidCallback onSubmit;
  final String? formError;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final spacing = context.tpSpacing;
    final canCreate = !busy && snapshot.branches.isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.md,
        spacing.md,
        spacing.md,
        spacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TpButton(
              key: const ValueKey<String>('git-pr-create-toggle'),
              variant: TpButtonVariant.outline,
              onPressed: canCreate ? onToggleForm : null,
              child: Text(l10n.scmPrCreate),
            ),
          ),
          if (formOpen) ...[
            const SizedBox(height: 8),
            GitPrCreateFormFields(
              snapshot: snapshot,
              base: base,
              head: head,
              draft: draft,
              busy: busy,
              titleController: titleController,
              bodyController: bodyController,
              errorText: formError,
              onEdited: onEdited,
              onPickBase: onPickBase,
              onPickHead: onPickHead,
              onToggleDraft: onToggleDraft,
              onSubmit: onSubmit,
            ),
          ],
        ],
      ),
    );
  }
}

/// Create-PR form: base/head pushed branches, title, body and draft toggle.
class GitPrCreateFormFields extends StatelessWidget {
  const GitPrCreateFormFields({
    super.key,
    required this.snapshot,
    required this.base,
    required this.head,
    required this.draft,
    required this.busy,
    required this.titleController,
    required this.bodyController,
    required this.onPickBase,
    required this.onPickHead,
    required this.onToggleDraft,
    required this.onSubmit,
    this.errorText,
    this.onEdited,
  });

  final GitPrSnapshot snapshot;
  final String? base;
  final String? head;
  final bool draft;
  final bool busy;
  final TextEditingController titleController;
  final TextEditingController bodyController;
  final ValueChanged<String> onPickBase;
  final ValueChanged<String> onPickHead;
  final VoidCallback onToggleDraft;
  final VoidCallback onSubmit;
  final String? errorText;
  final VoidCallback? onEdited;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (snapshot.branches.isEmpty)
          Text(l10n.scmPrErrNoBranch, style: styles.mutedXs),
        Text(l10n.scmPrBaseBranch, style: styles.mutedXs),
        const SizedBox(height: 4),
        _branchChoices(
          snapshot: snapshot,
          selected: base,
          keyPrefix: 'git-pr-base',
          onPick: onPickBase,
        ),
        const SizedBox(height: 8),
        Text(l10n.scmPrHeadBranch, style: styles.mutedXs),
        const SizedBox(height: 4),
        _branchChoices(
          snapshot: snapshot,
          selected: head,
          keyPrefix: 'git-pr-head',
          onPick: onPickHead,
        ),
        const SizedBox(height: 8),
        Text(l10n.scmPrTitleLabel, style: styles.mutedXs),
        const SizedBox(height: 4),
        TpInput(
          key: const ValueKey<String>('git-pr-title-field'),
          controller: titleController,
          decoration: const InputDecoration(isDense: true),
          onChanged: (_) => onEdited?.call(),
        ),
        const SizedBox(height: 8),
        Text(l10n.scmPrBodyLabel, style: styles.mutedXs),
        const SizedBox(height: 4),
        TpInput(
          key: const ValueKey<String>('git-pr-body-field'),
          controller: bodyController,
          decoration: const InputDecoration(isDense: true),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TpButton(
            key: const ValueKey<String>('git-pr-draft-toggle'),
            variant: draft ? TpButtonVariant.primary : TpButtonVariant.outline,
            onPressed: busy ? null : onToggleDraft,
            child: Text(l10n.scmPrDraft),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              errorText!,
              key: const ValueKey<String>('git-pr-form-error'),
              style: styles.xs.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TpButton(
            key: const ValueKey<String>('git-pr-create-submit'),
            onPressed: busy ? null : onSubmit,
            child: Text(l10n.scmPrCreateSubmit),
          ),
        ),
      ],
    );
  }

  Widget _branchChoices({
    required GitPrSnapshot snapshot,
    required String? selected,
    required String keyPrefix,
    required ValueChanged<String> onPick,
  }) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final branch in snapshot.branches)
          TpButton(
            key: ValueKey<String>('$keyPrefix-${branch.name}'),
            variant: branch.name == selected
                ? TpButtonVariant.primary
                : TpButtonVariant.outline,
            onPressed: busy ? null : () => onPick(branch.name),
            child: Text(branch.name),
          ),
      ],
    );
  }
}

/// Pull-request detail: metadata, review buttons, merge controls and diff.
class GitPrDetailPanel extends StatelessWidget {
  const GitPrDetailPanel({
    super.key,
    required this.selected,
    required this.loading,
    required this.busy,
    required this.mergeMethod,
    required this.onReview,
    required this.onMerge,
    required this.onMergeMethod,
    this.view,
    this.errorText,
  });

  /// False when no pull request is selected.
  final bool selected;
  final bool loading;
  final bool busy;
  final GitPrMergeMethod mergeMethod;
  final GitPrDetailView? view;

  /// Already localized error text for a failed detail load.
  final String? errorText;
  final ValueChanged<GitPrReviewEvent> onReview;
  final VoidCallback onMerge;
  final ValueChanged<GitPrMergeMethod> onMergeMethod;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    final cs = Theme.of(context).colorScheme;
    if (!selected) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          l10n.scmPrSelectHint,
          key: const ValueKey<String>('git-pr-select-hint'),
          textAlign: TextAlign.center,
          style: styles.mutedXs,
        ),
      );
    }
    if (loading && view == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.scmPrLoadingDetail,
              key: const ValueKey<String>('git-pr-detail-loading'),
              style: styles.mutedXs,
            ),
          ],
        ),
      );
    }
    if (view == null) {
      return Text(
        errorText ?? l10n.scmPrActionFailed,
        key: const ValueKey<String>('git-pr-detail-error'),
        style: styles.sm.copyWith(color: cs.error),
      );
    }
    final detail = view!.detail;
    final canAct = !busy && !loading && detail.isOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('#${detail.number} ${detail.title}', style: styles.mdSemibold),
        const SizedBox(height: 4),
        Text(
          [
            detail.isDraft ? l10n.scmPrDraft : l10n.scmPrStateOpen,
            if (detail.author.isNotEmpty)
              '${l10n.scmPrAuthor}: ${detail.author}',
          ].join(' · '),
          style: styles.mutedXs,
        ),
        const SizedBox(height: 4),
        Text(
          '${detail.headRefName} → ${detail.baseRefName}',
          style: styles.mutedXs,
        ),
        Text(
          '${l10n.scmPrHeadCommit}: ${gitPrShortOid(detail.headRefOid)}',
          key: const ValueKey<String>('git-pr-detail-head'),
          style: styles.mutedXs,
        ),
        Text(
          '${l10n.scmPrChanges}: ${detail.changedFiles} '
          '(+${detail.additions} -${detail.deletions})',
          style: styles.mutedXs,
        ),
        if (detail.body.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(detail.body.trim(), style: styles.sm),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final event in GitPrReviewEvent.values)
              TpButton(
                key: ValueKey<String>('git-pr-review-${event.name}'),
                variant: TpButtonVariant.outline,
                onPressed: canAct ? () => onReview(event) : null,
                child: Text(gitPrReviewLabel(l10n, event)),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(l10n.scmPrMergeMethod, style: styles.mutedXs),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final method in GitPrMergeMethod.values)
              TpButton(
                key: ValueKey<String>('git-pr-merge-method-${method.name}'),
                variant: method == mergeMethod
                    ? TpButtonVariant.primary
                    : TpButtonVariant.outline,
                onPressed: busy ? null : () => onMergeMethod(method),
                child: Text(gitPrMergeMethodLabel(l10n, method)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TpButton(
            key: const ValueKey<String>('git-pr-merge'),
            onPressed: canAct ? onMerge : null,
            child: Text(l10n.scmPrMerge),
          ),
        ),
        const SizedBox(height: 12),
        Text(l10n.scmPrDiff, style: styles.mutedXs),
        const SizedBox(height: 4),
        Text(
          view!.diff.trim().isEmpty ? l10n.scmPrDiffEmpty : view!.diff,
          key: const ValueKey<String>('git-pr-diff'),
          style: styles.xs.copyWith(fontFamily: 'monospace', height: 1.35),
        ),
      ],
    );
  }
}
