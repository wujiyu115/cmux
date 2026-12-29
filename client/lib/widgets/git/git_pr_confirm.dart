// Confirmation prompt used by [GitPrDialog] before any GitHub write.
//
// Every write shows the repository, target and head commit that were read
// moments earlier, so the user confirms exactly what will be executed. The
// prompt doubles as a small text form (PR title/body, review comment).

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';

/// Result of a confirmation prompt: [confirmed] plus the edited text, if any.
class GitPrConfirmOutcome {
  const GitPrConfirmOutcome({required this.confirmed, this.text});

  final bool confirmed;
  final String? text;
}

/// Localized validation for a prompt field; null means valid.
typedef GitPrFieldValidator = String? Function(
  String value,
  AppLocalizations l10n,
);

/// Shows the confirmation prompt; returns null when dismissed.
Future<GitPrConfirmOutcome?> showGitPrConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  List<String> details = const [],
  String? textLabel,
  String? initialText,
  GitPrFieldValidator? validate,
}) {
  return showDialog<GitPrConfirmOutcome>(
    context: context,
    builder: (_) => _GitPrConfirmDialog(
      title: title,
      body: body,
      confirmLabel: confirmLabel,
      details: details,
      textLabel: textLabel,
      initialText: initialText,
      validate: validate,
    ),
  );
}

class _GitPrConfirmDialog extends StatefulWidget {
  const _GitPrConfirmDialog({
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.details,
    this.textLabel,
    this.initialText,
    this.validate,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final List<String> details;
  final String? textLabel;
  final String? initialText;
  final GitPrFieldValidator? validate;

  @override
  State<_GitPrConfirmDialog> createState() => _GitPrConfirmDialogState();
}

class _GitPrConfirmDialogState extends State<_GitPrConfirmDialog> {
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
        .pop(GitPrConfirmOutcome(confirmed: true, text: _controller?.text));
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
      key: const ValueKey<String>('git-pr-confirm-dialog'),
      title: Text(widget.title, overflow: TextOverflow.ellipsis),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.body, style: styles.sm),
              if (widget.details.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  key: const ValueKey<String>('git-pr-confirm-details'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final line in widget.details)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1),
                          child: Text(
                            line,
                            style: styles.xs,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (controller != null) ...[
                const SizedBox(height: 12),
                Text(widget.textLabel!, style: styles.mutedXs),
                const SizedBox(height: 4),
                TpInput(
                  key: const ValueKey<String>('git-pr-confirm-field'),
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(isDense: true),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) {
                    final error = widget.validate?.call(
                      controller.text.trim(),
                      context.l10n,
                    );
                    if (error == null) _confirm();
                  },
                ),
                if (errorText != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      errorText,
                      key: const ValueKey<String>('git-pr-confirm-error'),
                      style: styles.xs.copyWith(color: cs.error),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TpButton(
          key: const ValueKey<String>('git-pr-cancel'),
          variant: TpButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.scmPrCancel),
        ),
        TpButton(
          key: const ValueKey<String>('git-pr-confirm'),
          onPressed: errorText == null ? _confirm : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
