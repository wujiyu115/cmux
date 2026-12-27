import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/pages/system/app_bootstrap_loading_page.dart';
import 'package:teampilot/theme/app_theme.dart';
import 'package:teampilot/theme/app_typography_scale.dart';
import 'package:teampilot/widgets/team_pilot_brand_logo.dart';

SvgPicture _logoMark(WidgetTester tester) {
  return tester.widget<SvgPicture>(
    find.descendant(
      of: find.byType(TeamPilotBrandLogo),
      matching: find.byType(SvgPicture),
    ),
  );
}

ColorMapper? _logoMapper(WidgetTester tester) {
  final loader = _logoMark(tester).bytesLoader as SvgAssetLoader;
  return loader.colorMapper;
}

void main() {
  test('asset shades are the brand palette', () {
    expect(
      TeamPilotBrandLogoColors.assetShadeDark,
      TeamPilotBrandLogoColors.brandBlue,
    );
    expect(
      TeamPilotBrandLogoColors.assetShadeMid,
      TeamPilotBrandLogoColors.brandTeal,
    );
    expect(
      TeamPilotBrandLogoColors.assetShadeLight,
      TeamPilotBrandLogoColors.brandAmber,
    );
    expect(TeamPilotBrandLogoColors.brandMidnight, const Color(0xFF0B1220));
    expect(TeamPilotBrandLogoColors.brandBlue, const Color(0xFF528BFF));
    expect(TeamPilotBrandLogoColors.brandTeal, const Color(0xFF56F2CF));
    expect(TeamPilotBrandLogoColors.brandAmber, const Color(0xFFFFB65C));
  });

  testWidgets('default logo size follows the icon theme scale', (tester) async {
    Future<Size> defaultLogoSize(ThemeData theme) async {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(theme.iconTheme.size),
          theme: theme,
          home: const Scaffold(body: Center(child: TeamPilotBrandLogo())),
        ),
      );
      return tester.getSize(find.byType(TeamPilotBrandLogo));
    }

    final std = buildDarkTheme(null, AppTypographyScale.standard);
    final comfy = buildDarkTheme(null, AppTypographyScale.comfortable);

    final stdSize = await defaultLogoSize(std);
    final comfySize = await defaultLogoSize(comfy);

    expect(stdSize.width, std.iconTheme.size);
    expect(stdSize.height, std.iconTheme.size);
    expect(comfySize.width, greaterThan(stdSize.width));
    expect(comfySize.width, comfy.iconTheme.size);
  });

  testWidgets('default mark uses brand colors on a dark plate in light theme', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: const Scaffold(body: Center(child: TeamPilotBrandLogo(size: 48))),
      ),
    );

    final mapper = _logoMapper(tester)!;
    expect(
      mapper.substitute(
        null,
        'path',
        'fill',
        TeamPilotBrandLogoColors.assetShadeDark,
      ),
      TeamPilotBrandLogoColors.brandBlue,
    );
    expect(
      mapper.substitute(
        null,
        'path',
        'fill',
        TeamPilotBrandLogoColors.assetShadeMid,
      ),
      TeamPilotBrandLogoColors.brandTeal,
    );
    expect(
      mapper.substitute(
        null,
        'path',
        'fill',
        TeamPilotBrandLogoColors.assetShadeLight,
      ),
      TeamPilotBrandLogoColors.brandAmber,
    );
    expect(
      mapper.substitute(null, 'path', 'fill', const Color(0xFF123456)),
      const Color(0xFF123456),
    );

    final container = tester.widget<Container>(
      find.descendant(
        of: find.byType(TeamPilotBrandLogo),
        matching: find.byType(Container),
      ),
    );
    final decoration = container.decoration! as BoxDecoration;
    final gradient = decoration.gradient! as LinearGradient;
    expect(gradient.colors.last, TeamPilotBrandLogoColors.brandMidnight);
    expect(decoration.borderRadius, BorderRadius.circular(48 * 7 / 24));
  });

  testWidgets('partial colors override merges with the brand palette', (
    tester,
  ) async {
    const custom = Color(0xFF00AA88);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: TeamPilotBrandLogo(
              size: 48,
              colors: TeamPilotBrandLogoColors(shadeMid: custom),
            ),
          ),
        ),
      ),
    );

    final mapper = _logoMapper(tester)!;
    expect(
      mapper.substitute(
        null,
        'path',
        'fill',
        TeamPilotBrandLogoColors.assetShadeDark,
      ),
      TeamPilotBrandLogoColors.brandBlue,
    );
    expect(
      mapper.substitute(
        null,
        'path',
        'fill',
        TeamPilotBrandLogoColors.assetShadeMid,
      ),
      custom,
    );
    expect(
      mapper.substitute(
        null,
        'path',
        'fill',
        TeamPilotBrandLogoColors.assetShadeLight,
      ),
      TeamPilotBrandLogoColors.brandAmber,
    );
  });

  testWidgets('monochrome color tints the whole mark without a plate', (
    tester,
  ) async {
    const tint = Color(0xFF8899AA);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: TeamPilotBrandLogo(size: 32, color: tint)),
        ),
      ),
    );

    final mark = _logoMark(tester);
    expect(mark.width, 32);
    expect(mark.colorFilter, const ColorFilter.mode(tint, BlendMode.srcIn));
    expect(_logoMapper(tester), isNull);
    expect(
      find.descendant(
        of: find.byType(TeamPilotBrandLogo),
        matching: find.byType(Container),
      ),
      findsNothing,
    );
  });

  testWidgets('showPlate false renders the bare mark with brand colors', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: TeamPilotBrandLogo(size: 128, showPlate: false)),
        ),
      ),
    );

    expect(_logoMark(tester).width, 128);
    expect(_logoMapper(tester), isNotNull);
    expect(
      find.descendant(
        of: find.byType(TeamPilotBrandLogo),
        matching: find.byType(Container),
      ),
      findsNothing,
    );
  });

  testWidgets('bootstrap loading page mirrors the dark native splash', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AppBootstrapLoadingPage()));

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, TeamPilotBrandLogoColors.brandMidnight);

    final logo = tester.widget<TeamPilotBrandLogo>(
      find.byType(TeamPilotBrandLogo),
    );
    expect(logo.showPlate, isFalse);
    expect(logo.color, isNull);
    expect(logo.colors, isNull);

    await tester.pumpWidget(const SizedBox());
  });
}
