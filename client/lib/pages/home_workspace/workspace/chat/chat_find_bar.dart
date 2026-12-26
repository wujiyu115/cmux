import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import 'chat_transcript_type.dart';

/// In-transcript search bar: query field, match counter, step buttons, close.
///
/// It sits above the message list and never owns the query: the pane passes a
/// controller it keeps alive so closing and reopening the bar preserves the
/// draft the user was typing.
class ChatFindBar extends StatelessWidget {
  const ChatFindBar({
    required this.controller,
    required this.focusNode,
    required this.foreground,
    required this.matchCount,
    required this.selectedIndex,
    required this.onChanged,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final Color foreground;
  final int matchCount;

  /// Index of the selected hit, or -1 when nothing matches.
  final int selectedIndex;
  final ValueChanged<String> onChanged;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onClose;

  /// Below this width the counter and buttons drop onto their own line.
  static const double narrowWidth = 260;

  @override
  Widget build(BuildContext context) {
    final type = ChatTranscriptType.of(context);
    final l10n = context.l10n;
    final dim = foreground.withValues(alpha: 0.55);
    final count = matchCount == 0
        ? '0/0'
        : '${selectedIndex < 0 ? 0 : selectedIndex + 1}/$matchCount';
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(count, maxLines: 1, style: type.metaIn(dim)),
        ),
        TpIconButton(
          icon: Icons.keyboard_arrow_up,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.editorFindPrevious,
          enabled: matchCount > 0,
          onTap: onPrevious,
        ),
        TpIconButton(
          icon: Icons.keyboard_arrow_down,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.editorFindNext,
          enabled: matchCount > 0,
          onTap: onNext,
        ),
        TpIconButton(
          icon: Icons.close,
          size: TpIconButton.kCompactSize,
          tooltip: l10n.editorFindClose,
          onTap: onClose,
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final field = _buildField(type, l10n, dim);
          if (constraints.maxWidth < narrowWidth) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                Align(alignment: Alignment.centerRight, child: controls),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: 4),
              controls,
            ],
          );
        },
      ),
    );
  }

  Widget _buildField(
    ChatTranscriptType type,
    AppLocalizations l10n,
    Color dim,
  ) {
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): _FindStepIntent(
          forward: true,
        ),
        SingleActivator(LogicalKeyboardKey.numpadEnter): _FindStepIntent(
          forward: true,
        ),
        SingleActivator(LogicalKeyboardKey.enter, shift: true): _FindStepIntent(
          forward: false,
        ),
        SingleActivator(LogicalKeyboardKey.escape): _FindCloseIntent(),
      },
      child: Actions(
        actions: {
          _FindStepIntent: CallbackAction<_FindStepIntent>(
            onInvoke: (intent) {
              if (intent.forward) {
                onNext();
              } else {
                onPrevious();
              }
              return null;
            },
          ),
          _FindCloseIntent: CallbackAction<_FindCloseIntent>(
            onInvoke: (_) {
              onClose();
              return null;
            },
          ),
        },
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          onSubmitted: (_) => onNext(),
          maxLines: 1,
          textInputAction: TextInputAction.search,
          style: type.bodyIn(foreground),
          decoration: InputDecoration(
            isDense: true,
            hintText: l10n.editorFindHint,
            hintStyle: type.bodyIn(dim.withValues(alpha: 0.7)),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: foreground.withValues(alpha: 0.15)),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 8,
            ),
          ),
        ),
      ),
    );
  }
}

class _FindStepIntent extends Intent {
  const _FindStepIntent({required this.forward});

  final bool forward;
}

class _FindCloseIntent extends Intent {
  const _FindCloseIntent();
}
