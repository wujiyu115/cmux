import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/layout_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/onboarding/onboarding_wizard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('landscape keeps the onboarding footer visible and tappable', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(640, 336));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var completed = false;
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => LayoutCubit(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: OnboardingWizard(onComplete: () => completed = true),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getBottomRight(find.byType(FilledButton)).dy,
      lessThanOrEqualTo(336),
    );
    await tester.tap(find.byType(FilledButton));
    expect(completed, isTrue);
  });

  group('onboardingStepsForPlatform', () {
    test('desktop has the appearance step only', () {
      expect(onboardingStepsForPlatform(), [OnboardingStepKind.appearance]);
    });
  });
}
