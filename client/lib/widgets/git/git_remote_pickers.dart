// Confirmation + branch-picker prompts used by [GitRemoteDialog].
//
// Every mutating remote action goes through [showGitRemoteConfirmDialog] so the
// user always sees what will happen (and, for a new tracking branch, can rename
// the local branch before it is created). The picker is the confirmation step
// for "set upstream": it lists remote branches grouped by remote and only
// resolves once the user confirms a selection.

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_remote_service.dart';

/// Result of a confirmation prompt: [confirmed] plus the edited text when the
/// prompt asked for one.
class GitRemoteConfirmOutcome {
  const GitRemoteConfirmOutcome({required this.confirmed, this.text});

  final bool confirmed;
  final String? text;
}

/// Localized validation for the prompt's text field; null means valid.
typedef GitRemoteFieldValidator = String? Function(
  String value,
  AppLocalizations l10n,
);

/// Shows a confirmation prompt; returns null when dismissed without a choice.
Future<GitRemoteConfirmOutcome?> showGitRemoteConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  String? textLabel,
  String? initialText,
  GitRemoteFieldValidator? validate,
}) {
  return showDialog<GitRemoteConfirmOutcome>(
    context: context,
    builder: (_) => _GitRemoteConfirmDialog(
      title: title,
      body: body,
      confirmLabel: confirmLabel,
      textLabel: textLabel,
      initialText: initialText,
      validate: validate,
    ),
  );
}

/// Shows a searchable, grouped remote-branch picker; returns the chosen branch
/// or null when cancelled.
Future<GitRemoteBranch?> showGitRemoteBranchPicker(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required List<GitRemoteGroup> groups,
}) {
  return showDialog<GitRemoteBranch>(
    context: context,
    builder: (_) => _GitRemoteBranchPickerDialog(
      title: title,
      body: body,
      confirmLabel: confirmLabel,
      groups: groups,
    ),
  );
}

class _GitRemoteConfirmDialog extends StatefulWidget {
  const _GitRemoteConfirmDialog({
    required this.title,
    required this.body,
    required this.confirmLabel,
    this.textLabel,
    this.initialText,
    this.validate,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final String? textLabel;
  final String? initialText;
  final GitRemoteFieldValidator? validate;

  @override
  State<_GitRemoteConfirmDialog> createState() =>
      _GitRemoteConfirmDialogState();
}

class _GitRemoteConfirmDialogState extends State<_GitRemoteConfirmDialog> {
  late final TextEditingController? _controller =
      widget.textLabel == null && widget.initialText == null
      ? null
      : TextEditingController(text: widget.initialText ?? '');

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _confirm() {
    Navigator.of(context)
        .pop(GitRemoteConfirmOutcome(confirmed: true, text: _controller?.text));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final controller = _controller;
    final errorText = controller == null
        ? null
        : widget.validate?.call(controller.text.trim(), l10n);

    return AlertDialog(
      key: const ValueKey<String>('git-remote-confirm-dialog'),
      title: Text(widget.title, overflow: TextOverflow.ellipsis),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.body, style: styles.sm),
            if (controller != null) ...[
              const SizedBox(height: 12),
              Text(widget.textLabel!, style: styles.mutedXs),
              const SizedBox(height: 4),
              TpInput(
                key: const ValueKey<String>('git-remote-confirm-name'),
                controller: controller,
                autofocus: true,
                decoration: const InputDecoration(isDense: true),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _confirm(),
              ),
              if (errorText != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    errorText,
                    key: const ValueKey<String>('git-remote-confirm-error'),
                    style: styles.xs.copyWith(color: cs.error),
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TpButton(
          key: const ValueKey<String>('git-remote-cancel'),
          variant: TpButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.scmRemoteCancel),
        ),
        TpButton(
          key: const ValueKey<String>('git-remote-confirm'),
          onPressed: errorText == null ? _confirm : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _GitRemoteBranchPickerDialog extends StatefulWidget {
  const _GitRemoteBranchPickerDialog({
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.groups,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final List<GitRemoteGroup> groups;

  @override
  State<_GitRemoteBranchPickerDialog> createState() =>
      _GitRemoteBranchPickerDialogState();
}

class _GitRemoteBranchPickerDialogState
    extends State<_GitRemoteBranchPickerDialog> {
  final TextEditingController _search = TextEditingController();
  GitRemoteBranch? _selected;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final groups = groupGitRemoteBranches(
      remotes: const [],
      remoteBranches: [for (final g in widget.groups) ...g.branches],
      query: _search.text,
    );
    final media = MediaQuery.sizeOf(context);
    final maxHeight = media.height * 0.6;

    return AlertDialog(
      key: const ValueKey<String>('git-remote-picker'),
      title: Text(widget.title, overflow: TextOverflow.ellipsis),
      content: SizedBox(
        width: 340,
        height: maxHeight.clamp(180.0, 360.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.body, style: styles.mutedXs),
            const SizedBox(height: 8),
            TpInput(
              key: const ValueKey<String>('git-remote-picker-search'),
              controller: _search,
              decoration: InputDecoration(
                isDense: true,
                hintText: l10n.scmRemoteSearchHint,
                prefixIcon: const Icon(Icons.search, size: 16),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: groups.every((g) => g.branches.isEmpty)
                  ? Center(
                      child: Text(
                        l10n.scmRemoteNoBranches,
                        style: styles.mutedSm,
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        for (final group in groups)
                          if (group.branches.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(0, 8, 0, 2),
                              child: Text(
                                group.remote,
                                overflow: TextOverflow.ellipsis,
                                style: styles.mutedXs,
                              ),
                            ),
                            for (final branch in group.branches)
                              _row(context, branch, cs, styles),
                          ],
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TpButton(
          key: const ValueKey<String>('git-remote-picker-cancel'),
          variant: TpButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.scmRemoteCancel),
        ),
        TpButton(
          key: const ValueKey<String>('git-remote-picker-confirm'),
          onPressed: _selected == null
              ? null
              : () => Navigator.of(context).pop(_selected),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    GitRemoteBranch branch,
    ColorScheme cs,
    TpTextStyles styles,
  ) {
    final selected = _selected == branch;
    return InkWell(
      key: ValueKey<String>('git-remote-picker-${branch.shortName}'),
      borderRadius: BorderRadius.circular(6),
      onTap: () => setState(() => _selected = branch),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          color: selected ? cs.primary.withValues(alpha: 0.12) : null,
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 14,
              color: selected ? cs.primary : cs.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                branch.name,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: selected ? styles.smSemibold : styles.sm,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
