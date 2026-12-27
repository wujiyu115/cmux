import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import 'chat_markdown.dart';
import 'mobile_chat_duration.dart';
import 'mobile_chat_breathing.dart';
import '../../../pairing/mobile_layout.dart';

/// One transcript row drawn for the phone/tablet chat surface.
///
/// A pure projection of [row]: the parent owns expansion state ([expanded] /
/// [onToggle]) and the session actions ([onReuse] / [onReplay]), so this widget
/// never touches cubits, storage, or the terminal.
class MobileChatRow extends StatelessWidget {
  const MobileChatRow({
    super.key,
    required this.row,
    required this.foreground,
    required this.expanded,
    required this.onToggle,
    this.onReuse,
    this.onReplay,
    this.gallery,
  });

  final ChatTranscriptRow row;

  /// Text/icon color for this row; also derives every muted tone.
  final Color foreground;

  /// Whether a tool or thinking row is open. Ignored by message rows.
  final bool expanded;

  /// Expands/collapses a tool or thinking row.
  final VoidCallback onToggle;

  /// User: "Edit as a new message". Assistant: "Quote in a new message".
  final VoidCallback? onReuse;

  /// User: "Resend text without attachments".
  final VoidCallback? onReplay;

  /// Sent images shown above a user bubble.
  final Widget? gallery;

  /// User bubbles never take the whole width, on any screen size.
  static const double _bubbleWidthFactor = 0.85;
  static const double _bubbleRadius = 20;
  static const double _messageSize = 16;
  static const double _messageHeight = 1.5;
  static const double _metaSize = 13;

  static const double _toolIconSize = 20;

  // --------------------------------------------------------------------- styles

  TextStyle _messageStyle(BuildContext context, {Color? color}) {
    final fonts = context.tpFonts;
    return TpTextStyles.of(context).md.copyWith(
      fontSize: _messageSize,
      height: _messageHeight,
      fontFamily: fonts.uiFontFamily,
      fontFamilyFallback: fonts.uiFontFamilyFallback,
      color: color ?? foreground,
    );
  }

  TextStyle _metaStyle(BuildContext context, Color color, {double? size}) {
    final fonts = context.tpFonts;
    return TpTextStyles.of(context).sm.copyWith(
      fontSize: size ?? _metaSize,
      height: 1.35,
      fontFamily: fonts.uiFontFamily,
      fontFamilyFallback: fonts.uiFontFamilyFallback,
      color: color,
    );
  }

  TextStyle _toolBodyStyle(BuildContext context) {
    return TpTextStyles.of(context).mono.copyWith(
      fontSize: 13,
      height: 1.4,
      color: foreground.withValues(alpha: 0.8),
    );
  }

  // ---------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return switch (row.kind) {
      ChatTranscriptRowKind.user => _buildUser(context),
      ChatTranscriptRowKind.assistant => _buildAssistant(context),
      ChatTranscriptRowKind.thought => _buildThought(context),
      ChatTranscriptRowKind.tool => _buildTool(context),
      ChatTranscriptRowKind.notice => _buildNotice(context),
    };
  }

  /// Right-aligned bubble, 85% max width, 20pt radius, 8% foreground fill.
  Widget _buildUser(BuildContext context) {
    final style = _messageStyle(context);
    final hasText = row.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (gallery != null)
          Padding(
            padding: EdgeInsets.only(
              bottom: hasText ? MobileLayout.smallGap : 0,
            ),
            child: gallery!,
          ),
        if (hasText)
          LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.hasBoundedWidth
                  ? constraints.maxWidth * _bubbleWidthFactor
                  : double.infinity;
              final radius = BorderRadius.circular(_bubbleRadius);
              return ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Semantics(
                  container: true,
                  child: Material(
                    color: Colors.transparent,
                    child: Ink(
                      decoration: BoxDecoration(
                        color: foreground.withValues(alpha: 0.08),
                        borderRadius: radius,
                      ),
                      child: InkWell(
                        key: ValueKey('mobileChatRow.user.${row.id}'),
                        borderRadius: radius,
                        onLongPress: () => _openActionSheet(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: MobileLayout.gap,
                          ),
                          child: Text(row.text, style: style),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  /// Unboxed, full-width markdown. Long press anywhere on the row opens the
  /// action sheet; the markdown subtree ignores pointers so text selection does
  /// not swallow the gesture (Copy lives in the sheet).
  Widget _buildAssistant(BuildContext context) {
    return GestureDetector(
      key: ValueKey('mobileChatRow.assistant.${row.id}'),
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _openActionSheet(context),
      child: SizedBox(
        width: double.infinity,
        child: IgnorePointer(
          child: ChatMarkdown(source: row.text, style: _messageStyle(context)),
        ),
      ),
    );
  }

  /// Collapsed by default; the parent flips [expanded] through [onToggle].
  Widget _buildThought(BuildContext context) {
    final l10n = context.l10n;
    final dim = foreground.withValues(alpha: 0.58);
    final bodyStyle = _messageStyle(
      context,
      color: foreground.withValues(alpha: 0.72),
    ).copyWith(fontStyle: FontStyle.italic);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: ValueKey('mobileChatRow.thought.${row.id}'),
          onTap: onToggle,
          borderRadius: BorderRadius.circular(MobileLayout.gap),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: MobileLayout.touch),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: MobileLayout.smallGap,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.chatPaneThoughts,
                      style: _metaStyle(context, dim),
                    ),
                  ),
                  const SizedBox(width: MobileLayout.smallGap),
                  ExcludeSemantics(
                    child: Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: dim,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.only(
              top: MobileLayout.smallGap,
              left: 2,
              right: 2,
            ),
            child: IgnorePointer(
              child: ChatMarkdown(source: row.text, style: bodyStyle),
            ),
          ),
      ],
    );
  }

  /// One-line tool row: name plus target preview, optional duration/error, and
  /// a detail body on expand. A running call pulses its icon. A failed call
  /// keeps the error tone even while collapsed.
  Widget _buildTool(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final dim = foreground.withValues(alpha: 0.62);
    final failed = row.failed;
    final tone = failed ? scheme.error : dim;
    final name = row.toolName.trim();
    final preview = row.detail.trim();
    final hasBody = row.text.trim().isNotEmpty;
    final base = _metaStyle(context, dim);
    final duration = row.durationMs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          key: ValueKey('mobileChatRow.tool.${row.id}'),
          onTap: hasBody ? onToggle : null,
          borderRadius: BorderRadius.circular(MobileLayout.gap),
          child: Container(
            constraints: const BoxConstraints(minHeight: MobileLayout.touch),
            padding: const EdgeInsets.symmetric(
              vertical: MobileLayout.smallGap,
            ),
            child: Row(
              children: [
                MobileChatBreathing(
                  active: row.running,
                  child: ExcludeSemantics(
                    child: Icon(
                      failed
                          ? Icons.error_outline
                          : row.interrupted
                          ? Icons.stop_circle_outlined
                          : Icons.build_outlined,
                      size: _toolIconSize,
                      color: tone,
                    ),
                  ),
                ),
                const SizedBox(width: MobileLayout.gap),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: name.isEmpty ? row.toolName : name,
                          style: base.copyWith(
                            fontWeight: FontWeight.w600,
                            color: failed ? scheme.error : null,
                          ),
                        ),
                        if (preview.isNotEmpty)
                          TextSpan(
                            text: '  $preview',
                            style: base.copyWith(
                              color: foreground.withValues(alpha: 0.45),
                            ),
                          ),
                        if (row.interrupted)
                          TextSpan(text: ' · ${l.mobileToolInterrupted}'),
                        if (failed)
                          TextSpan(
                            text: ' · ${l.chatWorkflowFailed}',
                            style: base.copyWith(color: scheme.error),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!row.running && duration != null && duration >= 1000)
                  Padding(
                    padding: const EdgeInsets.only(left: MobileLayout.smallGap),
                    child: Text(
                      formatMobileChatDuration(l, duration ~/ 1000),
                      style: base.copyWith(fontSize: 13),
                    ),
                  ),
                if (!row.running && hasBody)
                  Padding(
                    padding: const EdgeInsets.only(left: MobileLayout.smallGap),
                    child: ExcludeSemantics(
                      child: Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                        color: tone,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (!expanded && failed && hasBody)
          Text(
            row.text.trimRight().split('\n').last,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: base.copyWith(color: scheme.error),
          ),
        if (expanded && hasBody)
          Container(
            margin: const EdgeInsets.only(top: MobileLayout.smallGap),
            padding: const EdgeInsets.all(MobileLayout.gap),
            width: double.infinity,
            decoration: BoxDecoration(
              color: foreground.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(MobileLayout.gap),
            ),
            child: Text(row.text, style: _toolBodyStyle(context)),
          ),
      ],
    );
  }

  Widget _buildNotice(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: MobileLayout.smallGap),
        child: Text(
          context.l10n.chatPaneCompacted,
          textAlign: TextAlign.center,
          style: _metaStyle(context, foreground.withValues(alpha: 0.45)),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- long press

  /// Copy / reuse / quote / replay, using the pane's existing localized labels.
  Future<void> _openActionSheet(BuildContext context) async {
    final l10n = context.l10n;
    final isUser = row.kind == ChatTranscriptRowKind.user;
    final text = row.text;
    final actions = <_ChatRowAction>[
      if (text.trim().isNotEmpty)
        _ChatRowAction(
          icon: Icons.copy_outlined,
          label: l10n.editorCopy,
          onTap: () => unawaited(Clipboard.setData(ClipboardData(text: text))),
        ),
      if (isUser && onReuse != null)
        _ChatRowAction(
          icon: Icons.edit_outlined,
          label: l10n.chatEditText,
          onTap: onReuse!,
        ),
      if (isUser && onReplay != null)
        _ChatRowAction(
          icon: Icons.replay,
          label: l10n.chatResendText,
          onTap: onReplay!,
        ),
      if (!isUser && onReuse != null)
        _ChatRowAction(
          icon: Icons.format_quote,
          label: l10n.chatQuoteText,
          onTap: onReuse!,
        ),
    ];
    if (actions.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final action in actions)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: MobileLayout.inset,
                ),
                leading: Icon(action.icon, size: 20),
                title: Text(
                  action.label,
                  style: _metaStyle(
                    sheetContext,
                    foreground.withValues(alpha: 0.9),
                  ).copyWith(fontSize: 15, height: 1.4),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  action.onTap();
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _ChatRowAction {
  const _ChatRowAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
}
