import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_transcript_row.dart';

/// Only the controls advertised by the connected agent are offered.
class ChatAgentControls extends StatelessWidget {
  const ChatAgentControls({
    super.key,
    required this.controls,
    this.piOptionKeys = false,
    required this.busy,
    required this.onAction,
    required this.onCommand,
    this.showPickers = true,
    required this.foreground,
  });
  final ChatControls controls;
  final bool piOptionKeys;
  final bool busy;
  final Color foreground;
  final void Function(String action, String value, String? id) onAction;
  final ValueChanged<String> onCommand;
  final bool showPickers;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final dialog = controls.dialog;
    Widget picker(
      List<String> choices,
      String hint,
      ValueChanged<String> select, {
      String? current,
    }) {
      return Expanded(
        child: TpSelect<String>(
          key: ValueKey((hint, current)),
          items: choices,
          initialItem: current,
          itemLabel: (label) => label,
          enabled: controls.ready && !busy,
          hintText: hint,
          searchHintText: l.chatPaneSearch,
          emptySearchText: l.chatPaneNoResults,
          onChanged: (value) {
            if (value != null) select(value);
          },
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (controls.failed && controls.remote)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l.chatSshDisconnected),
                TpButton(
                  onPressed: () => onAction('reconnect', '', null),
                  child: Text(l.chatReconnect),
                ),
              ],
            )
          else if (controls.failed)
            Text(
              l.chatPaneRpcFailed,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          else if (dialog != null)
            _AgentDialog(
              key: ValueKey(dialog['id']),
              dialog: dialog,
              optionKeys:
                  piOptionKeys && controls.ready && dialog['approval'] == null,
              foreground: foreground,
              onAction: onAction,
            )
          else if (controls.ready && showPickers)
            Row(
              children: [
                if (controls.models.isNotEmpty)
                  picker(
                    controls.models,
                    l.chatPaneModel,
                    (value) => onAction('model', value, null),
                    current: controls.model,
                  ),
                if (controls.commands.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  picker(controls.commands, l.chatPaneCommands, onCommand),
                ],
              ],
            ),
          if (showPickers &&
              controls.ready &&
              dialog == null &&
              (controls.efforts.isNotEmpty || controls.totalTokens != null))
            Row(
              children: [
                if (controls.efforts.isNotEmpty)
                  picker(
                    controls.efforts,
                    l.chatDepth,
                    (v) => onAction('effort', v, null),
                    current: controls.efforts.contains(controls.effort)
                        ? controls.effort
                        : null,
                  ),
                if (controls.totalTokens != null)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        [
                          l.chatUsage,
                          controls.totalTokens,
                          if (controls.contextPercent != null)
                            '· ${controls.contextPercent}%',
                        ].join(' '),
                        style: TextStyle(color: foreground),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
            ),
          if (controls.error case final error?)
            Text(
              error,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: foreground),
            ),
        ],
      ),
    );
  }
}

class _AgentDialog extends StatefulWidget {
  const _AgentDialog({
    super.key,
    required this.dialog,
    required this.optionKeys,
    required this.foreground,
    required this.onAction,
  });
  final Map<String, Object?> dialog;
  final bool optionKeys;
  final Color foreground;
  final void Function(String action, String value, String? id) onAction;
  @override
  State<_AgentDialog> createState() => _AgentDialogState();
}

class _AgentDialogState extends State<_AgentDialog> {
  late final _input = TextEditingController(
    text: widget.dialog['prefill'] as String?,
  );
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final d = widget.dialog;
    final method = d['method'];
    final customAnswer = method == 'select' && d['allowOther'] == true;
    void reply(String? value) => widget.onAction(
      value == null ? 'cancel' : 'answer',
      value ?? '',
      d['id'] as String,
    );
    final options = method == 'select'
        ? (d['options'] as List).whereType<String>().toList()
        : const <String>[];
    final numbered = widget.optionKeys && !customAnswer && options.isNotEmpty;
    final body = ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 200),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (d['approval'] == 'command')
              Text(
                l.chatPaneApproveCommand,
                style: TextStyle(color: widget.foreground),
              ),
            if (d['approval'] == 'files')
              Text(
                l.chatPaneApproveChanges,
                style: TextStyle(color: widget.foreground),
              ),
            for (final field in ['title', 'message'])
              if (d[field] case final String text)
                SelectableText(
                  text,
                  style: TextStyle(color: widget.foreground),
                ),
            if (method == 'editor' || method == 'input' || customAnswer)
              TextField(
                controller: _input,
                maxLines: method == 'editor' ? 3 : 1,
                decoration: InputDecoration(
                  hintText: d['placeholder'] as String?,
                ),
                style: TextStyle(color: widget.foreground),
              ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                TpButton(
                  variant: TpButtonVariant.outline,
                  onPressed: () => reply(method == 'confirm' ? 'false' : null),
                  child: Text(
                    method == 'confirm' ? l.chatPaneReject : l.chatPaneCancel,
                  ),
                ),
                for (final (index, option) in options.indexed)
                  TpButton(
                    onPressed: () => reply(option),
                    child: Text(
                      numbered && index < 9
                          ? l.chatPiNumberedOption('${index + 1}', option)
                          : option,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                if (method != 'select' || customAnswer)
                  TpButton(
                    onPressed: () =>
                        reply(method == 'confirm' ? 'true' : _input.text),
                    child: Text(l.chatPaneAllow),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (!numbered) return body;
    // Scope digits to this question. They never answer confirmations, fire
    // while searching, or consume key repeats when the next question opens.
    return CallbackShortcuts(
      bindings: {
        for (final (index, option) in options.take(9).indexed)
          for (final first in [
            LogicalKeyboardKey.digit1,
            LogicalKeyboardKey.numpad1,
          ])
            SingleActivator(
              LogicalKeyboardKey(first.keyId + index),
              includeRepeats: false,
            ): () =>
                reply(option),
      },
      child: Focus(autofocus: true, child: body),
    );
  }
}
