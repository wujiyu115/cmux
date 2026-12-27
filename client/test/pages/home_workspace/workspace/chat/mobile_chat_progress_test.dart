import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/mobile_chat_progress.dart';

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('shows activity ahead of the elapsed clock', (tester) async {
    await tester.pumpWidget(
      _host(
        MobileChatProgress(
          started: DateTime.utc(2026),
          now: () => DateTime.utc(2026, 1, 1, 0, 1, 5),
          foreground: const Color(0xFFE6E6E6),
          activity: 'Running Bash',
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.bolt_outlined), findsOneWidget);
    expect(find.textContaining('Running Bash'), findsOneWidget);
    expect(find.textContaining('Working for 65s'), findsOneWidget);
    expect(find.byIcon(Icons.monitor_heart_outlined), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('keeps the heart icon when no activity is running', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        MobileChatProgress(started: null, foreground: const Color(0xFFE6E6E6)),
      ),
    );
    expect(find.byIcon(Icons.monitor_heart_outlined), findsOneWidget);
    expect(find.text('Working…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
