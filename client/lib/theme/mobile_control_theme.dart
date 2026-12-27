import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

/// Shared UI controls read TpControlMetrics directly, including in popup routes.
TpThemeData mobileTpTheme(ColorScheme scheme, TpToastTheme toast) {
  const button = TpControlSizeMetrics(
    height: kMinInteractiveDimension,
    minWidth: 72,
    horizontalPadding: 16,
    verticalPadding: 10,
  );
  return TpThemeData(
    colorScheme: scheme,
    spacing: TpSpacing.fromScale(1),
    iconSizes: TpIconSizes.fromScale(1),
    typography: TpTypography(scale: 1),
    toast: toast,
    control: const TpControlMetrics(
      scale: 1,
      radius: 12,
      small: button,
      medium: button,
      large: TpControlSizeMetrics(
        height: 52,
        minWidth: 88,
        horizontalPadding: 16,
        verticalPadding: 12,
      ),
      input: TpControlSizeMetrics(
        height: kMinInteractiveDimension,
        minWidth: 0,
        horizontalPadding: 16,
        verticalPadding: 12,
      ),
    ),
  );
}

/// The pairing client has its own navigator, including dialogs and sheets.
/// Let controls grow with their labels and keep the desktop theme compact.
ThemeData mobileControlTheme(ThemeData base) {
  ButtonStyle touchStyle(ButtonStyle? style) =>
      (style ?? const ButtonStyle()).copyWith(
        minimumSize: const WidgetStatePropertyAll(
          Size.square(kMinInteractiveDimension),
        ),
        maximumSize: const WidgetStatePropertyAll(Size.infinite),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        ),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );

  return base.copyWith(
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    iconTheme: base.iconTheme.copyWith(size: 22),
    appBarTheme: base.appBarTheme.copyWith(
      iconTheme: (base.appBarTheme.iconTheme ?? base.iconTheme).copyWith(
        size: 22,
      ),
      actionsIconTheme: (base.appBarTheme.actionsIconTheme ?? base.iconTheme)
          .copyWith(size: 22),
      titleSpacing: 8,
    ),
    listTileTheme: base.listTileTheme.copyWith(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minVerticalPadding: 10,
      minLeadingWidth: 24,
      horizontalTitleGap: 12,
      titleTextStyle: base.listTileTheme.titleTextStyle?.copyWith(fontSize: 15),
      subtitleTextStyle: base.listTileTheme.subtitleTextStyle?.copyWith(
        fontSize: 13,
        height: 1.4,
      ),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      visualDensity: VisualDensity.standard,
      constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: touchStyle(base.filledButtonTheme.style).copyWith(
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? base.colorScheme.onSurface.withValues(alpha: 0.38)
              : base.colorScheme.onPrimary,
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: touchStyle(base.elevatedButtonTheme.style),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: touchStyle(base.outlinedButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: touchStyle(base.textButtonTheme.style).copyWith(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
    ),
  );
}
