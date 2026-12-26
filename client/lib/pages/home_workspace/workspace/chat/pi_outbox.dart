import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import 'chat_transcript_type.dart';

/// Stable keys for the outbox card and its actions (also used by widget tests).
const piOutboxKey = ValueKey('pi-outbox');
const piOutboxPauseKey = ValueKey('pi-outbox-pause');
const piOutboxSendAllKey = ValueKey('pi-outbox-send-all');
const piOutboxEditFieldKey = ValueKey('pi-outbox-edit-field');
const piOutboxEditSaveKey = ValueKey('pi-outbox-edit-save');
const piOutboxEditCancelKey = ValueKey('pi-outbox-edit-cancel');

ValueKey<String> piOutboxItemKey(int index) =>
    ValueKey('pi-outbox-item-$index');
ValueKey<String> piOutboxSteerKey(int index) =>
    ValueKey('pi-outbox-steer-$index');
ValueKey<String> piOutboxEditKey(int index) =>
    ValueKey('pi-outbox-edit-$index');
ValueKey<String> piOutboxRemoveKey(int index) =>
    ValueKey('pi-outbox-remove-$index');
ValueKey<String> piOutboxMoveUpKey(int index) =>
    ValueKey('pi-outbox-up-$index');
ValueKey<String> piOutboxMoveDownKey(int index) =>
    ValueKey('pi-outbox-down-$index');

/// The Pi pending-message outbox: an ordered list of prompts queued behind the
/// current turn, with per-item steer/edit/remove/reorder and pause/resume plus
/// a merge-and-send-all action.
///
/// Renders nothing (occupying no space) unless the family supports an outbox
/// and at least one message is actually queued. Every mutation is forwarded to
/// [onAction] as `('outbox', jsonEncode({...}), null)` keyed by the outbox
/// revision the user acted on, so the service can reject stale mutations.
class PiOutbox extends StatefulWidget {
  const PiOutbox({
    super.key,
    required this.controls,
    required this.foreground,
    required this.onAction,
    required this.enabled,
  });

  final ChatControls controls;
  final Color foreground;
  final Future<bool> Function(String action, String value, String? id) onAction;

  /// False when the pane cannot send (not ready, a dialog owns the answer, …).
  final bool enabled;

  @override
  State<PiOutbox> createState() => _PiOutboxState();
}

class _PiOutboxState extends State<PiOutbox> {
  int? _editingIndex;
  TextEditingController? _editController;

  bool get _canAct => widget.enabled && !widget.controls.outboxSending;

  @override
  void didUpdateWidget(covariant PiOutbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = _editingIndex;
    if (index == null) return;
    final staleRevision =
        widget.controls.outboxRevision != oldWidget.controls.outboxRevision;
    if (staleRevision || index >= widget.controls.outbox.length) {
      _stopEditing();
    }
  }

  @override
  void dispose() {
    _editController?.dispose();
    super.dispose();
  }

  void _stopEditing() {
    _editController?.dispose();
    _editController = null;
    if (mounted) {
      setState(() => _editingIndex = null);
    } else {
      _editingIndex = null;
    }
  }

  void _startEditing(int index) {
    if (!_canAct) return;
    _editController?.dispose();
    setState(() {
      _editingIndex = index;
      _editController = TextEditingController(
        text: widget.controls.outbox[index],
      );
    });
  }

  Future<void> _act(String op, {int? index, int? to, String? text}) async {
    if (!_canAct) return;
    final payload = <String, Object?>{
      'op': op,
      'version': widget.controls.outboxRevision,
      if (index != null) 'index': index,
      if (to != null) 'to': to,
      if (text != null) 'text': text,
    };
    await widget.onAction('outbox', jsonEncode(payload), null);
  }

  Future<void> _saveEdit(int index) async {
    final controller = _editController;
    if (controller == null || !_canAct) return;
    final text = controller.text;
    if (text.trim().isEmpty) return;
    final ok = await widget.onAction(
      'outbox',
      jsonEncode({
        'op': 'edit',
        'version': widget.controls.outboxRevision,
        'index': index,
        'text': text,
      }),
      null,
    );
    if (ok && mounted) _stopEditing();
  }

  @override
  Widget build(BuildContext context) {
    final controls = widget.controls;
    final items = controls.outbox;
    if (!controls.outboxSupported || items.isEmpty) {
      return const SizedBox.shrink();
    }
    final l = context.l10n;
    final type = ChatTranscriptType.of(context);
    final fg = widget.foreground;
    final dim = fg.withValues(alpha: 0.62);
    final paused = controls.outboxPaused;
    final sending = controls.outboxSending;
    final canAct = _canAct;

    return Container(
      key: piOutboxKey,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${l.chatOutboxTitle} · ${items.length}',
                style: type.meta.copyWith(
                  color: fg.withValues(alpha: 0.86),
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (paused)
                Text(l.chatOutboxPaused, style: type.meta.copyWith(color: dim)),
              if (sending)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                ),
              TpButton(
                key: piOutboxPauseKey,
                variant: TpButtonVariant.ghost,
                size: TpControlSize.small,
                onPressed: canAct
                    ? () => _act(paused ? 'resume' : 'pause')
                    : null,
                child: Text(paused ? l.chatOutboxResume : l.chatOutboxPause),
              ),
              TpButton(
                key: piOutboxSendAllKey,
                variant: TpButtonVariant.secondary,
                size: TpControlSize.small,
                onPressed: canAct ? () => _act('sendAll') : null,
                child: Text(l.chatOutboxSendAll),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < items.length; i++)
            _buildItem(i, items, l, type, fg, dim),
        ],
      ),
    );
  }

  Widget _buildItem(
    int index,
    List<String> items,
    AppLocalizations l,
    ChatTranscriptType type,
    Color fg,
    Color dim,
  ) {
    final canAct = _canAct;
    final editing = _editingIndex == index;
    final text = items[index];
    final isFirst = index == 0;
    final isLast = index == items.length - 1;

    return Padding(
      key: piOutboxItemKey(index),
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        container: true,
        label: l.chatOutboxItemLabel(index + 1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (editing)
              _buildEditor(index, l, type, fg, dim)
            else ...[
              Text(
                text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: type.body.copyWith(color: fg),
              ),
              Wrap(
                spacing: 2,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _iconAction(
                    key: piOutboxSteerKey(index),
                    icon: Icons.play_arrow_rounded,
                    tooltip: l.chatOutboxSteerHint,
                    onTap: canAct ? () => _act('steer', index: index) : null,
                  ),
                  _iconAction(
                    key: piOutboxEditKey(index),
                    icon: Icons.edit_outlined,
                    tooltip: l.chatOutboxEditHint,
                    onTap: canAct ? () => _startEditing(index) : null,
                  ),
                  _iconAction(
                    key: piOutboxMoveUpKey(index),
                    icon: Icons.keyboard_arrow_up,
                    tooltip: l.chatOutboxMoveUpHint,
                    onTap: canAct && !isFirst
                        ? () => _act('move', index: index, to: index - 1)
                        : null,
                  ),
                  _iconAction(
                    key: piOutboxMoveDownKey(index),
                    icon: Icons.keyboard_arrow_down,
                    tooltip: l.chatOutboxMoveDownHint,
                    onTap: canAct && !isLast
                        ? () => _act('move', index: index, to: index + 1)
                        : null,
                  ),
                  _iconAction(
                    key: piOutboxRemoveKey(index),
                    icon: Icons.delete_outline,
                    tooltip: l.chatOutboxRemoveHint,
                    onTap: canAct ? () => _act('remove', index: index) : null,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _iconAction({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
  }) => TpIconButton(
    key: key,
    icon: icon,
    tooltip: tooltip,
    size: TpIconButton.kCompactSize,
    compact: true,
    color: widget.foreground,
    enabled: onTap != null,
    onTap: onTap,
  );

  Widget _buildEditor(
    int index,
    AppLocalizations l,
    ChatTranscriptType type,
    Color fg,
    Color dim,
  ) {
    final controller = _editController;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: piOutboxEditFieldKey,
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          style: type.body.copyWith(color: fg),
          decoration: InputDecoration(
            isDense: true,
            hintText: l.chatOutboxEditHint,
            hintStyle: type.meta.copyWith(color: dim),
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => _saveEdit(index),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            TpButton(
              key: piOutboxEditSaveKey,
              variant: TpButtonVariant.primary,
              size: TpControlSize.small,
              onPressed: _canAct ? () => _saveEdit(index) : null,
              child: Text(l.chatOutboxSave),
            ),
            TpButton(
              key: piOutboxEditCancelKey,
              variant: TpButtonVariant.ghost,
              size: TpControlSize.small,
              onPressed: _stopEditing,
              child: Text(l.chatOutboxCancel),
            ),
          ],
        ),
      ],
    );
  }
}
