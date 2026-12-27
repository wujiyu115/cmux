import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/layout_cubit.dart';
import 'package:teampilot/cubits/voice_input_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/mobile_settings_page.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/repositories/voice_input_repository.dart';
import 'package:teampilot/theme/app_typography_scale.dart';
import 'package:teampilot/utils/ui/app_keys.dart';

import '../../support/fake_stt_provider.dart';

Widget _wrap(LayoutCubit layout, {required Widget child}) {
  final theme = ThemeData(useMaterial3: true);
  return BlocProvider<LayoutCubit>.value(
    value: layout,
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme,
      home: TpTheme(
        data: TpThemeData.fromColorScheme(
          theme.colorScheme,
          scale: 1.0,
          controlScale: AppTypographyScale.standard.multiplier,
        ),
        child: child,
      ),
    ),
  );
}

Future<BuildContext> _pumpEntry(WidgetTester tester, LayoutCubit layout) async {
  late BuildContext ctx;
  await tester.pumpWidget(
    _wrap(
      layout,
      child: Scaffold(
        body: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox.shrink();
          },
        ),
      ),
    ),
  );
  return ctx;
}

void main() {
  testWidgets(
    'phone appearance controls have full rows below their descriptions',
    (tester) async {
      final layout = LayoutCubit();
      addTearDown(layout.close);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final width in [320.0, 390.0]) {
        await tester.binding.setSurfaceSize(Size(width, 900));
        await tester.pumpWidget(
          _wrap(layout, child: const MobileSettingsPage()),
        );
        await tester.pumpAndSettle();
        final language = tester.getRect(
          find.byType(TpCompactSelect<String>).last,
        );
        final title = tester.getRect(find.text('Language'));
        expect(language.top, greaterThan(title.bottom));
        expect(language.left, closeTo(title.left, 1));
        expect(language.width, greaterThanOrEqualTo(width - 68));
        expect(language.height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('the page exposes the appearance controls and pops back', (
    tester,
  ) async {
    final layout = LayoutCubit();
    addTearDown(layout.close);
    final voice = VoiceInputCubit(
      repository: InMemoryVoiceInputRepository(),
      providerFactory: (_, _) => FakeSttProvider(),
    );
    addTearDown(voice.close);
    await voice.load();

    final ctx = await _pumpEntry(tester, layout);

    Navigator.of(ctx).push(MobileSettingsPage.route(voice));
    await tester.pumpAndSettle();

    // The page renders and reuses the language control from onboarding.
    expect(find.byKey(AppKeys.mobileSettingsPage), findsOneWidget);
    expect(find.byKey(AppKeys.languageSystemButton), findsOneWidget);

    // The app bar back button dismisses it.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.mobileSettingsPage), findsNothing);
  });

  testWidgets('the voice row opens voice settings', (tester) async {
    // The page mounts in the root navigator, above the shell's voice cubit, so
    // the entry point can only work if the route re-provides it.
    final layout = LayoutCubit();
    addTearDown(layout.close);
    final voice = VoiceInputCubit(
      repository: InMemoryVoiceInputRepository(),
      providerFactory: (_, _) => FakeSttProvider(),
    );
    addTearDown(voice.close);
    await voice.load();

    final ctx = await _pumpEntry(tester, layout);

    Navigator.of(ctx).push(MobileSettingsPage.route(voice));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.mobileSettingsVoiceRow), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.mobileSettingsVoiceRow));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.voiceSettingsPage), findsOneWidget);
  });

  testWidgets('a paired desktop gets a row into its own window defaults', (
    tester,
  ) async {
    // These values live on the desktop, so the phone can only reach them per
    // host; without a paired desktop the section is not shown at all.
    final layout = LayoutCubit();
    addTearDown(layout.close);
    final voice = VoiceInputCubit(
      repository: InMemoryVoiceInputRepository(),
      providerFactory: (_, _) => FakeSttProvider(),
    );
    addTearDown(voice.close);
    await voice.load();

    const desktop = PairedDesktop(
      id: 'desk-1',
      name: 'Studio PC',
      wsUrls: ['ws://127.0.0.1:47821/pair/ws'],
      hostPublicKeyB64: 'pk',
      deviceToken: 'token',
    );
    await tester.pumpWidget(
      _wrap(
        layout,
        child: MobileSettingsPage(embedded: true, desktops: const [desktop]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Desktop settings'), findsOneWidget);
    expect(find.byKey(AppKeys.mobileSettingsHostRow('desk-1')), findsOneWidget);
  });
}
