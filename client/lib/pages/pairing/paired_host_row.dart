import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../repositories/pairing_settings_repository.dart';
import '../../theme/app_fonts.dart';
import '../../utils/ui/app_keys.dart';
import '../../utils/ui/coarse_relative_time.dart';
import 'mobile_chrome.dart';
import 'mobile_layout.dart';

/// One paired desktop inside the home card, in the reference's row shape: a
/// rounded glyph tile, a bold name, a dot-led status line, and the address that
/// last worked in mono below it. The chevron belongs to the row; the remove
/// affordance sits just before it so the destructive action never owns the
/// trailing edge on its own.
class PairedHostRow extends StatelessWidget {
  const PairedHostRow({
    super.key,
    required this.desktop,
    required this.onTap,
    required this.onRemove,
  });

  final PairedDesktop desktop;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final showGlyph = MediaQuery.sizeOf(context).width >= 350;
    final lastConnected = desktop.lastConnectedAt;
    final statusLine = lastConnected == null
        ? '${l10n.pairingDesktopFallback} · ${l10n.pairingLanLabel}'
        : l10n.pairingLastConnected(
            formatCoarseRelativeTime(l10n, lastConnected),
          );

    return InkWell(
      key: AppKeys.pairedHostRow(desktop.id),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(MobileLayout.inset, 16, 8, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (showGlyph) ...[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: mobileGlyphTileColor(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.desktop_windows_outlined,
                      size: 22,
                      color: cs.onSurface.withValues(alpha: 0.9),
                    ),
                  ),
                  const SizedBox(width: MobileLayout.gap),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        desktop.name,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 14,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              statusLine,
                              style: TextStyle(
                                fontSize: 13,
                                color: cs.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                TpIconButton(
                  icon: Icons.delete_outline,
                  tooltip: l10n.pairingRemove,
                  size: MobileLayout.touch,
                  iconSize: 20,
                  color: cs.onSurfaceVariant,
                  onTap: onRemove,
                ),
                Tooltip(
                  message: l10n.pairingConnect,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 21,
                      color: cs.primary,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: showGlyph ? 40 + MobileLayout.gap : 0,
                top: 4,
                end: 8,
              ),
              child: Tooltip(
                message: desktop.displayUrl,
                child: Text(
                  desktop.displayUrl,
                  style: appMonoTextStyle(
                    context,
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
