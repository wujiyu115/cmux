import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';

/// Key of the side-question input field.
const chatSideQuestionFieldKey = ValueKey('chat-side-question-field');

/// Key of the confirm ("new & ask") button.
const chatSideQuestionConfirmKey = ValueKey('chat-side-question-confirm');

/// Key of the cancel button.
const chatSideQuestionCancelKey = ValueKey('chat-side-question-cancel');

/// Longest side question accepted, counted in UTF-16 code units.
const int chatSideQuestionMaxLength = 8000;

/// Why a side-question draft cannot be submitted.
enum ChatSideQuestionError {
  /// Nothing but whitespace was entered.
  empty,

  /// The trimmed question is longer than [chatSideQuestionMaxLength].
  tooLong,

  /// The trimmed question starts with `/` or `!`, which the CLI would run as
  /// a command instead of sending as a prompt.
  commandPrefix,
}

/// Validates a raw side-question draft.
///
/// Returns `null` when [raw] (trimmed) is a plain question that may be sent to
/// the new Pi pane.
ChatSideQuestionError? chatSideQuestionValidate(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return ChatSideQuestionError.empty;
  if (text.length > chatSideQuestionMaxLength) {
    return ChatSideQuestionError.tooLong;
  }
  if (text.startsWith('/') || text.startsWith('!')) {
    return ChatSideQuestionError.commandPrefix;
  }
  return null;
}

/// Asks for a follow-up ("side") question to run in a new Pi pane while the
/// current task keeps running.
///
/// Resolves to the trimmed, validated plain text the user edited, or `null`
/// when the dialog is cancelled or dismissed.
Future<String?> showChatSideQuestion(
  BuildContext context, {
  String initialText = '',
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => ChatSideQuestionDialog(initialText: initialText),
  );
}

/// Dialog behind [showChatSideQuestion].
class ChatSideQuestionDialog extends StatefulWidget {
  const ChatSideQuestionDialog({super.key, this.initialText = ''});

  /// Draft the user starts from; still fully editable.
  final String initialText;

  @override
  State<ChatSideQuestionDialog> createState() => _ChatSideQuestionDialogState();
}

class _ChatSideQuestionDialogState extends State<ChatSideQuestionDialog> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  ChatSideQuestionError? get _error =>
      chatSideQuestionValidate(_controller.text);

  void _cancel() => Navigator.of(context).pop();

  void _submit() {
    final text = _controller.text.trim();
    if (chatSideQuestionValidate(text) != null) return;
    Navigator.of(context).pop(text);
  }

  String? _errorText(BuildContext context) {
    final l10n = context.l10n;
    return switch (_error) {
      ChatSideQuestionError.tooLong => l10n.chatSideQuestionTooLong,
      ChatSideQuestionError.commandPrefix =>
        l10n.chatSideQuestionCommandNotAllowed,
      ChatSideQuestionError.empty || null => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spacing = context.tpSpacing;
    final dialogTheme = context.tpTheme.dialogTheme;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final usable =
        media.size.height -
        keyboard -
        media.padding.vertical -
        dialogTheme.insetPadding.vertical;
    final maxHeight = usable > 0 ? usable.clamp(200.0, 560.0) : 560.0;
    final baseStyle =
        theme.textTheme.bodyMedium ?? const TextStyle(fontSize: 14);
    final fieldHeight = maxHeight >= 380
        ? tpTextareaHeightForLines(baseStyle, lines: 5)
        : math.max(
            64.0,
            math.min(
              tpTextareaHeightForLines(baseStyle, lines: 3),
              maxHeight - 170,
            ),
          );
    final submitEnabled = _error == null;
    // Tighter frame on phones / with the soft keyboard up so the dialog keeps
    // fitting instead of being squeezed to a sliver.
    final compact = media.size.width < 420 || maxHeight < 420;
    final compactPadding = EdgeInsets.symmetric(
      horizontal: spacing.lg,
      vertical: spacing.md,
    );
    final horizontalInset = compact ? spacing.lg : null;
    final header = TpDialogHeader(
      title: context.l10n.chatSideQuestion,
      onClose: _cancel,
      horizontalInset: horizontalInset,
    );
    final body = _buildBody(context, spacing, fieldHeight);
    final actions = _buildActions(
      context,
      submitEnabled,
      horizontalInset: horizontalInset,
    );

    return TpDialog(
      maxWidth: 520,
      maxHeight: maxHeight,
      contentPadding: compact ? compactPadding : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // With a soft keyboard up (or a very short window) the pinned
          // layout can run out of height; scroll everything instead so the
          // dialog never overflows.
          if (constraints.maxHeight < 240) {
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  SizedBox(height: spacing.md),
                  body,
                  actions,
                ],
              ),
            );
          }
          return TpDialogPinnedLayout(
            header: header,
            bodyTopSpacing: spacing.md,
            body: body,
            footer: actions,
          );
        },
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    TpSpacing spacing,
    double fieldHeight,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final errorText = _errorText(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.chatSideQuestionHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
        SizedBox(height: spacing.md),
        TpTextarea(
          key: chatSideQuestionFieldKey,
          controller: _controller,
          focusNode: _focusNode,
          autofocus: true,
          resizable: false,
          minHeight: fieldHeight,
          maxHeight: fieldHeight,
          decoration: InputDecoration(
            labelText: context.l10n.chatSideQuestionFieldLabel,
            hintText: context.l10n.chatSideQuestionFieldHint,
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (errorText != null) ...[
          SizedBox(height: spacing.sm),
          Text(
            errorText,
            style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
          ),
        ],
      ],
    );
  }

  Widget _buildActions(
    BuildContext context,
    bool submitEnabled, {
    double? horizontalInset,
  }) {
    return TpDialogActions(
      horizontalInset: horizontalInset,
      children: [
        TextButton(
          key: chatSideQuestionCancelKey,
          onPressed: _cancel,
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          key: chatSideQuestionConfirmKey,
          onPressed: submitEnabled ? _submit : null,
          child: Text(context.l10n.chatSideQuestionConfirm),
        ),
      ],
    );
  }
}
