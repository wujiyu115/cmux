import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/pi_branch.dart';

/// Key of the branch-from-history button in the composer toolbar.
const chatForkHistoryButtonKey = ValueKey('chat-fork-history-button');

/// Key of the scrollable message list inside the fork-history dialog.
const chatForkHistoryListKey = ValueKey('chat-fork-history-list');

/// Key of the row that branches from [entryId].
ValueKey<String> chatForkHistoryItemKey(String entryId) =>
    ValueKey('chat-fork-history-item-$entryId');

/// Key of the confirm button of the fork-history dialog.
const chatForkHistoryConfirmKey = ValueKey('chat-fork-history-confirm');

/// Key of the cancel button of the fork-history dialog.
const chatForkHistoryCancelKey = ValueKey('chat-fork-history-cancel');

/// Longest preview one row shows before it is cut with an ellipsis.
const int chatForkHistoryPreviewChars = 160;

/// Asks which user message a new Pi branch should start from.
///
/// [messages] `null` means the history could not be loaded; an empty list
/// means the session has no user message to branch from yet. Both states are
/// shown in the dialog so the failure is visible instead of silently doing
/// nothing. Resolves to the chosen entry id, or `null` when cancelled/closed.
Future<String?> showChatForkHistoryDialog(
  BuildContext context, {
  required List<PiForkMessage>? messages,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => ChatForkHistoryDialog(messages: messages),
  );
}

/// Selectable list of the user messages a Pi session can branch from.
class ChatForkHistoryDialog extends StatefulWidget {
  const ChatForkHistoryDialog({super.key, required this.messages});

  /// `null` when loading the history failed.
  final List<PiForkMessage>? messages;

  @override
  State<ChatForkHistoryDialog> createState() => _ChatForkHistoryDialogState();
}

class _ChatForkHistoryDialogState extends State<ChatForkHistoryDialog> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final messages = widget.messages;
    final cs = Theme.of(context).colorScheme;
    final spacing = context.tpSpacing;
    return TpDialog(
      maxWidth: 480,
      maxHeight: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TpDialogHeader(
            title: l10n.chatPiForkHistoryTitle,
            onClose: () => Navigator.of(context).pop(),
          ),
          SizedBox(height: spacing.md),
          Text(
            l10n.chatPiForkHistoryHint,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          SizedBox(height: spacing.md),
          Flexible(child: _buildBody(context, messages)),
          TpDialogActions(
            children: [
              TextButton(
                key: chatForkHistoryCancelKey,
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.chatPiForkHistoryCancel),
              ),
              FilledButton(
                key: chatForkHistoryConfirmKey,
                onPressed: _selected == null
                    ? null
                    : () => Navigator.of(context).pop(_selected),
                child: Text(l10n.chatPiForkHistoryPick),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, List<PiForkMessage>? messages) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    if (messages == null) {
      return _notice(context, l10n.chatPiForkHistoryFailed);
    }
    if (messages.isEmpty) {
      return _notice(context, l10n.chatPiForkHistoryEmpty);
    }
    return ListView.builder(
      key: chatForkHistoryListKey,
      shrinkWrap: true,
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final selected = _selected == message.entryId;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: selected
                ? cs.primary.withValues(alpha: 0.12)
                : cs.onSurface.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              key: chatForkHistoryItemKey(message.entryId),
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _selected = message.entryId),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${index + 1}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        _preview(message.text),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: cs.onSurface,
                          fontWeight: selected ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _notice(BuildContext context, String text) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      ),
    );
  }
}

/// One-line preview of a user message: whitespace collapsed, long text cut.
String _preview(String text) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (flat.length <= chatForkHistoryPreviewChars) return flat;
  final cut = flat.substring(0, chatForkHistoryPreviewChars);
  final lastSpace = cut.lastIndexOf(' ');
  final head = lastSpace > chatForkHistoryPreviewChars ~/ 2
      ? cut.substring(0, lastSpace)
      : cut;
  return '${head.trimRight()}…';
}
