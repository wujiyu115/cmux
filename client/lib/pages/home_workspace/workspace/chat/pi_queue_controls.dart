import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_transcript_row.dart';
import 'chat_transcript_type.dart';

/// Stable keys for the two queue actions (also used by widget tests).
const piQueueSteerKey = ValueKey('pi-queue-steer');
const piQueueFollowUpKey = ValueKey('pi-queue-follow-up');

/// Whether the Pi busy-time queue actions (steer / follow-up) apply.
///
/// The pane only offers them where they can actually land: a Pi store, a live
/// native action channel, input the PTY will accept, a turn that is still
/// running, and no dialog currently owning the answer. Enter never queues —
/// these are deliberate taps.
bool piQueueActionsAvailable(
  ChatTranscriptSnapshot snapshot, {
  required bool canSend,
  required bool hasOnAction,
}) {
  final controls = snapshot.controls;
  if (!hasOnAction || !canSend || snapshot.family != 'pi') return false;
  if (!snapshot.busy || controls == null) return false;
  return controls.ready &&
      controls.dialog == null &&
      controls.piPhase != 'starting';
}

/// True when the Pi status strip has anything to say. Every part is optional:
/// an idle session with no pending queue and no phase renders nothing at all.
bool piQueueStatusVisible(ChatTranscriptSnapshot snapshot) {
  if (snapshot.family != 'pi') return false;
  final controls = snapshot.controls;
  if (controls == null || !controls.ready || controls.dialog != null) {
    return false;
  }
  return controls.pendingSteers > 0 ||
      controls.pendingFollowUps > 0 ||
      (controls.piPhase?.trim().isNotEmpty ?? false);
}

/// Localized label for a Pi phase (`retry`, `compacting`, …). Unknown phases
/// are shown verbatim rather than hidden — a new phase name is still news.
String piPhaseLabel(AppLocalizations l10n, String phase) => switch (phase) {
  'starting' => l10n.chatPiPhaseStarting,
  'unconfirmed' => l10n.chatPiPhaseUnconfirmed,
  'retry' => l10n.chatPiPhaseRetry,
  'compacting' => l10n.chatPiPhaseCompacting,
  _ => phase,
};

/// One light line above the composer: queued steers / follow-ups and the
/// running phase. Empty values are never rendered.
class PiQueueStatusStrip extends StatelessWidget {
  const PiQueueStatusStrip({
    super.key,
    required this.controls,
    required this.foreground,
  });

  final ChatControls controls;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final type = ChatTranscriptType.of(context);
    final dim = foreground.withValues(alpha: 0.6);
    final phase = controls.piPhase?.trim();
    final parts = <String>[
      if (controls.pendingSteers > 0)
        '${controls.pendingSteers} ${l.chatPiPendingSteers}',
      if (controls.pendingFollowUps > 0)
        '${controls.pendingFollowUps} ${l.chatPiPendingFollowUps}',
      if (phase != null && phase.isNotEmpty) piPhaseLabel(l, phase),
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(Icons.hourglass_empty, size: 12, color: dim),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            parts.join(' · '),
            style: type.metaIn(dim),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Busy-time steer / follow-up buttons. The draft text is the payload — the
/// pane owns it, so these only report the user's choice.
class PiQueueActionBar extends StatelessWidget {
  const PiQueueActionBar({
    super.key,
    required this.enabled,
    required this.inFlight,
    required this.onSteer,
    required this.onFollowUp,
  });

  /// False while there is no plain-text draft to send, or while another
  /// request (attachment import, send, an earlier queue action) is running.
  final bool enabled;

  /// A steer / follow-up request is in flight; both buttons wait for it.
  final bool inFlight;

  final VoidCallback onSteer;
  final VoidCallback onFollowUp;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final canTap = enabled && !inFlight;
    Widget action({
      required Key key,
      required String label,
      required String hint,
      required VoidCallback onTap,
    }) => Tooltip(
      message: hint,
      child: TpButton(
        key: key,
        variant: TpButtonVariant.outline,
        size: TpControlSize.small,
        onPressed: canTap ? onTap : null,
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (inFlight)
          const Padding(
            padding: EdgeInsets.only(right: 8),
            child: SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        Flexible(
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              action(
                key: piQueueSteerKey,
                label: l.chatPiSteer,
                hint: l.chatPiSteerHint,
                onTap: onSteer,
              ),
              action(
                key: piQueueFollowUpKey,
                label: l.chatPiFollowUp,
                hint: l.chatPiFollowUpHint,
                onTap: onFollowUp,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
