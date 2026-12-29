// Small presentation pieces shared by the read-only AI code review dialog.

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_inspect_service.dart';

/// Localized copy for a [GitInspectFailure].
String gitInspectFailureText(AppLocalizations l10n, GitInspectFailure failure) {
  return switch (failure) {
    GitInspectFailure.noChanges => l10n.scmInspectNoChanges,
    GitInspectFailure.allFiltered => l10n.scmInspectAllFiltered,
    GitInspectFailure.unreadable => l10n.scmInspectUnreadable,
    GitInspectFailure.piUnavailable => l10n.scmInspectPiUnavailable,
    GitInspectFailure.timedOut => l10n.scmInspectTimedOut,
    GitInspectFailure.cancelled => l10n.scmInspectCancelled,
    GitInspectFailure.emptyResponse => l10n.scmInspectEmptyResponse,
    GitInspectFailure.repoChanged => l10n.scmInspectRepoChanged,
    GitInspectFailure.failed => l10n.scmInspectFailed,
  };
}

/// Tone of an inline notice inside the review dialog.
enum GitInspectBannerTone { info, warning, error }

/// Inline notice strip.
class GitInspectBanner extends StatelessWidget {
  const GitInspectBanner({super.key, required this.text, required this.tone});

  final String text;
  final GitInspectBannerTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (tone) {
      GitInspectBannerTone.info => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      GitInspectBannerTone.warning => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      GitInspectBannerTone.error => (
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: fg),
      ),
    );
  }
}

/// Labeled, selectable monospace preview of one prompt part.
class GitInspectPreviewBlock extends StatelessWidget {
  const GitInspectPreviewBlock({
    super.key,
    required this.label,
    required this.text,
  });

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ts = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: ts.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: SelectableText(
            text,
            style: ts.bodySmall?.copyWith(
              fontFamily: 'monospace',
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

/// Staged / unstaged scope picker that wraps on narrow dialogs.
class GitInspectScopeSelector extends StatelessWidget {
  const GitInspectScopeSelector({
    super.key,
    required this.scope,
    required this.enabled,
    required this.onSelected,
  });

  final GitInspectScope scope;
  final bool enabled;
  final ValueChanged<GitInspectScope> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ts = Theme.of(context).textTheme;
    TpButton option(GitInspectScope value, String label) {
      return TpButton(
        variant: scope == value
            ? TpButtonVariant.primary
            : TpButtonVariant.outline,
        onPressed: enabled ? () => onSelected(value) : null,
        child: Text(label),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(l10n.scmInspectScopeLabel, style: ts.labelLarge),
        const SizedBox(width: 4),
        option(GitInspectScope.staged, l10n.scmInspectScopeStaged),
        option(GitInspectScope.unstaged, l10n.scmInspectScopeUnstaged),
      ],
    );
  }
}

/// Explicit consent row: the send button stays disabled until it is checked.
class GitInspectConsentRow extends StatelessWidget {
  const GitInspectConsentRow({
    super.key,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ts = Theme.of(context).textTheme;
    return InkWell(
      onTap: enabled ? () => onChanged(!value) : null,
      borderRadius: BorderRadius.circular(6),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: Checkbox(
              value: value,
              onChanged: enabled ? (next) => onChanged(next ?? false) : null,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(l10n.scmInspectConsentLabel, style: ts.bodySmall),
          ),
        ],
      ),
    );
  }
}
