import 'package:flutter/material.dart';

import 'mobile_layout.dart';

/// Full-width pairing actions grow to accommodate translated labels.
///
/// Colors stay theme-driven: filled paints [ColorScheme.primary] /
/// [ColorScheme.onPrimary]; secondary fills [ColorScheme.surface] with an
/// [ColorScheme.outlineVariant] border.
class PairingBlockButton extends StatelessWidget {
  const PairingBlockButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.variant = PairingButtonVariant.filled,
    this.destructive = false,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final PairingButtonVariant variant;

  /// Fills with the error colour instead of primary — the destructive confirm
  /// in a delete sheet, matching the desktop delete dialog's error FilledButton.
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final quiet = variant == PairingButtonVariant.quiet;
    final height = quiet ? MobileLayout.touch : 52.0;
    final base = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(double.infinity, height)),
      maximumSize: const WidgetStatePropertyAll(Size.infinite),
      visualDensity: VisualDensity.standard,
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: quiet ? 12 : 16, vertical: 10),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: quiet ? 15 : 16,
          fontWeight: quiet ? FontWeight.w500 : FontWeight.w600,
        ),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
    return TextButton(
      onPressed: onPressed,
      style: switch (variant) {
        PairingButtonVariant.filled => base.copyWith(
          backgroundColor: WidgetStatePropertyAll(
            destructive ? cs.error : cs.primary,
          ),
          foregroundColor: WidgetStatePropertyAll(
            destructive ? cs.onError : cs.onPrimary,
          ),
          overlayColor: WidgetStatePropertyAll(
            (destructive ? cs.onError : cs.onPrimary).withValues(alpha: 0.12),
          ),
        ),
        PairingButtonVariant.secondary => base.copyWith(
          backgroundColor: WidgetStatePropertyAll(cs.surface),
          foregroundColor: WidgetStatePropertyAll(cs.onSurface),
          side: WidgetStatePropertyAll(BorderSide(color: cs.outlineVariant)),
          overlayColor: WidgetStatePropertyAll(
            cs.onSurface.withValues(alpha: 0.08),
          ),
        ),
        PairingButtonVariant.outlined => base.copyWith(
          foregroundColor: WidgetStatePropertyAll(cs.onSurface),
          side: WidgetStatePropertyAll(BorderSide(color: cs.outlineVariant)),
          overlayColor: WidgetStatePropertyAll(
            cs.onSurface.withValues(alpha: 0.08),
          ),
        ),
        PairingButtonVariant.quiet => base.copyWith(
          foregroundColor: WidgetStatePropertyAll(cs.onSurfaceVariant),
          overlayColor: WidgetStatePropertyAll(
            cs.onSurface.withValues(alpha: 0.08),
          ),
        ),
      },
      child: child,
    );
  }
}

enum PairingButtonVariant { filled, secondary, outlined, quiet }
