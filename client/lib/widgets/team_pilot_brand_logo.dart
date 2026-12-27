import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_ui/shared_ui.dart';

/// Palette for the three fills in [TeamPilotBrandLogo.assetPath].
///
/// The asset ships with three flat fills. By default they render in the brand
/// palette (blue / teal / amber) on a deep-night plate. Omitted shades fall
/// back to [TeamPilotBrandLogoColors.brand].
class TeamPilotBrandLogoColors {
  const TeamPilotBrandLogoColors({
    this.shadeDark,
    this.shadeMid,
    this.shadeLight,
  });

  /// Deep-night navy plate behind the mark.
  static const Color brandMidnight = Color(0xFF0B1220);

  /// Lifted top of the plate gradient.
  static const Color plateTop = Color(0xFF15233B);

  /// Brand blue (`#528BFF`), also the darkest ribbon segment.
  static const Color brandBlue = Color(0xFF528BFF);

  /// Brand teal (`#56F2CF`), also the middle ribbon segment.
  static const Color brandTeal = Color(0xFF56F2CF);

  /// Brand amber (`#FFB65C`), also the lightest ribbon segment.
  static const Color brandAmber = Color(0xFFFFB65C);

  /// Darkest ribbon segment (`#528BFF` in the asset).
  final Color? shadeDark;

  /// Middle segment (`#56F2CF`).
  final Color? shadeMid;

  /// Lightest segment (`#FFB65C`).
  final Color? shadeLight;

  static const Color assetShadeDark = brandBlue;
  static const Color assetShadeMid = brandTeal;
  static const Color assetShadeLight = brandAmber;

  /// Default three-tone brand palette.
  static const TeamPilotBrandLogoColors brand = TeamPilotBrandLogoColors(
    shadeDark: brandBlue,
    shadeMid: brandTeal,
    shadeLight: brandAmber,
  );

  /// Opt-in theme-aligned three-tone palette
  /// ([ColorScheme.primary] / blend / [secondary]).
  factory TeamPilotBrandLogoColors.fromColorScheme(ColorScheme scheme) {
    return TeamPilotBrandLogoColors(
      shadeDark: scheme.primary,
      shadeMid: Color.lerp(scheme.primary, scheme.secondary, 0.5)!,
      shadeLight: scheme.secondary,
    );
  }

  TeamPilotBrandLogoColors mergeWith(TeamPilotBrandLogoColors base) {
    return TeamPilotBrandLogoColors(
      shadeDark: shadeDark ?? base.shadeDark,
      shadeMid: shadeMid ?? base.shadeMid,
      shadeLight: shadeLight ?? base.shadeLight,
    );
  }

  TeamPilotBrandLogoColors requireAll() {
    assert(
      shadeDark != null && shadeMid != null && shadeLight != null,
      'All logo shades must be resolved before rendering',
    );
    return TeamPilotBrandLogoColors(
      shadeDark: shadeDark,
      shadeMid: shadeMid,
      shadeLight: shadeLight,
    );
  }
}

/// KiteTerm brand mark (title bar, rails, welcome, splash) from [assetPath].
///
/// By default the mark renders in the brand palette on a deep-night rounded
/// plate, so it stays legible on both light and dark themes. Pass [color] for
/// a flat monochrome mark without the plate, or [colors] to override individual
/// shades. Pass `showPlate: false` when the mark sits on its own dark surface
/// (the bootstrap splash paints `#0B1220` itself).
class TeamPilotBrandLogo extends StatelessWidget {
  const TeamPilotBrandLogo({
    this.size,
    this.color,
    this.colors,
    this.gradientStart,
    this.gradientEnd,
    this.showPlate = true,
    super.key,
  });

  static const String assetPath = 'assets/icons/icon.svg';

  /// When null, uses [IconTheme] size or [BuildContext.tpIconSizes] `md`
  /// (follows the app's text-size / icon theme scale).
  final double? size;

  /// Tints the whole mark to one color (draws no plate unless a gradient is
  /// also given).
  final Color? color;

  /// Per-shade overrides; omitted shades use [TeamPilotBrandLogoColors.brand].
  final TeamPilotBrandLogoColors? colors;

  /// When set (with [gradientEnd]), draws a rounded gradient plate behind the
  /// mark instead of the default deep-night plate.
  final Color? gradientStart;
  final Color? gradientEnd;

  /// Whether the rounded plate is drawn behind the mark.
  final bool showPlate;

  @override
  Widget build(BuildContext context) {
    final resolvedSize =
        size ?? IconTheme.of(context).size ?? context.tpIconSizes.md;
    final start = gradientStart;
    final end = gradientEnd;
    final drawPlate =
        showPlate && (color == null || start != null || end != null);
    if (!drawPlate) {
      return _buildMark(resolvedSize);
    }

    final cornerRadius = resolvedSize * 7 / 24;
    final insetRatio = resolvedSize < 28 ? 0.125 : 4 / 24;
    final inset = resolvedSize * insetRatio;
    final borderWidth = resolvedSize >= 48 ? 1.0 : 0.75;

    return Container(
      width: resolvedSize,
      height: resolvedSize,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            start ?? TeamPilotBrandLogoColors.plateTop,
            end ?? TeamPilotBrandLogoColors.brandMidnight,
          ],
        ),
        borderRadius: BorderRadius.circular(cornerRadius),
        border: Border.all(
          color: TeamPilotBrandLogoColors.brandBlue.withValues(alpha: 0.32),
          width: borderWidth,
        ),
      ),
      padding: EdgeInsets.all(inset),
      child: _buildMark(resolvedSize - inset * 2 - borderWidth),
    );
  }

  Widget _buildMark(double markSize) {
    if (color != null) {
      return SvgPicture.asset(
        assetPath,
        width: markSize,
        height: markSize,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(color!, BlendMode.srcIn),
      );
    }

    final palette = (colors ?? const TeamPilotBrandLogoColors())
        .mergeWith(TeamPilotBrandLogoColors.brand)
        .requireAll();

    return SvgPicture.asset(
      assetPath,
      width: markSize,
      height: markSize,
      fit: BoxFit.contain,
      colorMapper: _TeamPilotBrandLogoColorMapper(palette),
    );
  }
}

final class _TeamPilotBrandLogoColorMapper extends ColorMapper {
  const _TeamPilotBrandLogoColorMapper(this.palette);

  final TeamPilotBrandLogoColors palette;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    if (color == TeamPilotBrandLogoColors.assetShadeDark) {
      return palette.shadeDark!;
    }
    if (color == TeamPilotBrandLogoColors.assetShadeMid) {
      return palette.shadeMid!;
    }
    if (color == TeamPilotBrandLogoColors.assetShadeLight) {
      return palette.shadeLight!;
    }
    return color;
  }
}
