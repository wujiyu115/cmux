import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/widgets/git/git_conflict_editor.dart';

void main() {
  const block = '<<<<<<< HEAD\nA\n=======\nB\n>>>>>>> topic\n';
  const original = '${block}between\n$block';

  Future<TextEditingController> showEditor(
    WidgetTester tester,
    double width,
  ) async {
    final controller = TextEditingController(text: original);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      TpTheme(
        data: TpThemeData.fallback(),
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: GitConflictEditor(
                controller: controller,
                original: original,
                base: 'base file',
                ours: 'current file',
                theirs: 'incoming file',
                onEdited: () {},
              ),
            ),
          ),
        ),
      ),
    );
    return controller;
  }

  testWidgets('manual changes survive block navigation and three-way views', (
    tester,
  ) async {
    final controller = await showEditor(tester, 780);
    await tester.enterText(find.byType(TextField), 'manual\n$original');
    await tester.pump();
    await tester.tap(find.byTooltip('Next conflict'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take incoming'));
    await tester.pumpAndSettle();
    expect(controller.text, 'manual\n${block}between\nB\n');
    await tester.tap(find.text('Keep both'));
    await tester.pumpAndSettle();
    expect(controller.text, 'manual\nA\nB\nbetween\nB\n');
    for (final pair in [
      ('Base', 'base file'),
      ('Current (ours)', 'current file'),
      ('Incoming (theirs)', 'incoming file'),
      ('Original working file', original),
    ]) {
      await tester.ensureVisible(find.text(pair.$1));
      await tester.pumpAndSettle();
      await tester.tap(find.text(pair.$1));
      await tester.pumpAndSettle();
      expect(find.text(pair.$2), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Edit result'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit result'));
    await tester.pumpAndSettle();
    expect(controller.text, 'manual\nA\nB\nbetween\nB\n');
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow editor scrolls choices and preserves remaining blocks', (
    tester,
  ) async {
    final controller = await showEditor(tester, 280);
    final choice = find.text('Keep current');
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(controller.text, 'A\nbetween\n$block');
    expect(tester.takeException(), isNull);
  });
}
