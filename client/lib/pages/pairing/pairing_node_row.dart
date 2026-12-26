import 'package:flutter/material.dart';

import '../../l10n/l10n_extensions.dart';
import '../../models/session_inbox_item.dart';
import '../../services/pairing/pairing_client.dart';
import '../../theme/app_fonts.dart';
import '../../utils/ui/app_keys.dart';
import '../../widgets/notification/session_signal_badge.dart';
import 'mobile_chrome.dart';

/// One live terminal nested under an expanded workspace: indented under the
/// workspace with a hierarchy rail, a compact glyph chip, the title with its
/// command / cwd line, the pane's inbox signal badge and the grid size at the
/// trailing edge.
///
/// While the host is waking a dormant node the trailing block becomes the
/// progress affordance and the row stops accepting taps.
///
/// Long-press offers the destructive action (close the pane host-side); taps
/// keep their open-mirror meaning.
class PairingNodeRow extends StatelessWidget {
  const PairingNodeRow({
    super.key,
    required this.node,
    required this.busy,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
    this.signal,
  });

  final PairingSessionNode node;
  final bool busy;

  /// This row's terminal is the one the tablet sidebar's right pane mirrors.
  /// Always false on a phone, where the list is not on screen while mirroring.
  final bool selected;
  final SessionSignal? signal;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final muted = cs.onSurfaceVariant;
    final signal = this.signal;
    final geometry = node.live && node.cols > 0 && node.rows > 0
        ? '${node.cols}×${node.rows}'
        : null;
    final titleStyle = TextStyle(
      fontSize: 13.5,
      height: 1.2,
      fontWeight: FontWeight.w500,
      color: busy ? muted : cs.onSurface,
    );
    return Material(
      // A tinted Material rather than a painted box, so the row's ink splash
      // still lands *above* the tint instead of underneath it.
      color: selected ? cs.primary.withValues(alpha: 0.12) : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: AppKeys.pairingSessionNode(node.nodeKey),
        onTap: busy ? null : onTap,
        onLongPress: busy ? null : onLongPress,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.only(left: 19, right: 6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: mobileHairlineColor(context),
                    width: 1.5,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 6, 2, 6),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        selected
                            ? Icons.play_circle_outline
                            : node.isChat
                            ? Icons.forum_outlined
                            : Icons.terminal_rounded,
                        semanticLabel: node.isChat
                            ? l10n.newPaneModeChat
                            : l10n.newPaneModeTerminal,
                        size: 15,
                        color: !node.live
                            ? muted
                            : node.isChat
                            ? cs.primary
                            : mobileOnlineColor(context),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            node.title.isEmpty ? node.nodeKey : node.title,
                            style: titleStyle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (node.subtitle.isNotEmpty) ...[
                            const SizedBox(height: 1),
                            Text(
                              node.subtitle,
                              style: appMonoTextStyle(
                                context,
                                fontSize: 11,
                                height: 1.25,
                                color: muted.withValues(alpha: 0.85),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (signal != null || busy || geometry != null) ...[
                      const SizedBox(width: 6),
                      // Counters and badges, not reading text: clamped so a 2–3×
                      // system scale cannot push the pane title out of a 250dp
                      // row. The title and command line still scale and
                      // ellipsize.
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (signal != null)
                              SessionSignalBadge(signal, compact: true),
                            if (busy) ...[
                              if (signal != null) const SizedBox(width: 6),
                              SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: l10n.pairingActivating,
                                ),
                              ),
                            ] else if (geometry != null) ...[
                              if (signal != null) const SizedBox(width: 6),
                              Text(
                                geometry,
                                maxLines: 1,
                                style: appMonoTextStyle(
                                  context,
                                  fontSize: 11,
                                  height: 1.15,
                                  color: muted.withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
