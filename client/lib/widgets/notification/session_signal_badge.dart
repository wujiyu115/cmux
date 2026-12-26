import 'package:flutter/material.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/session_inbox_item.dart';

String sessionSignalLabel(AppLocalizations l, SessionSignal signal) =>
    switch (signal) {
      SessionSignal.pending => l.chatPendingTitle,
      SessionSignal.waiting => l.inboxNeedsYou,
      SessionSignal.running => l.agentActivityRunning,
      SessionSignal.completed => l.agentActivityCompleted,
      SessionSignal.cancelled => l.agentActivityCancelled,
      SessionSignal.failed => l.agentActivityFailed,
      SessionSignal.unconfirmed => l.agentActivityUnconfirmed,
      SessionSignal.interrupted => l.inboxInterrupted,
    };

class SessionSignalBadge extends StatelessWidget {
  const SessionSignalBadge(this.signal, {this.compact = false, super.key});
  final SessionSignal signal;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = cs.brightness == Brightness.dark;
    final (icon, color) = switch (signal) {
      SessionSignal.pending || SessionSignal.waiting => (
        Icons.pan_tool_alt_outlined,
        dark ? Colors.amber.shade300 : Colors.orange.shade900,
      ),
      SessionSignal.running => (Icons.autorenew_rounded, cs.primary),
      SessionSignal.completed => (
        Icons.check_circle_outline,
        dark ? Colors.greenAccent.shade100 : Colors.green.shade800,
      ),
      SessionSignal.failed => (Icons.error_outline, cs.error),
      SessionSignal.cancelled => (Icons.cancel_outlined, cs.onSurfaceVariant),
      SessionSignal.unconfirmed => (Icons.help_outline, cs.error),
      SessionSignal.interrupted => (Icons.pause_circle_outline, cs.error),
    };
    final label = sessionSignalLabel(context.l10n, signal);
    final glyph = Icon(icon, color: color, size: compact ? 16 : 14);
    if (compact) return Tooltip(message: label, child: glyph);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        glyph,
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
