import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/widgets/git/git_stash_dialog.dart';

import '../../services/git/git_stash_fake.dart';

void main() {
  late StashFakeRunner runner;
  late GitCubit cubit;
  final confirm = find.byKey(const ValueKey('stash-confirm'));

  Future<void> open(WidgetTester tester) async {
    runner = StashFakeRunner();
    cubit = GitCubit(service: GitService(runner: runner));
    addTearDown(cubit.close);
    await cubit.setRepoRoot('/repo');
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: ThemeData(
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              maximumSize: const Size(double.infinity, 26),
            ),
          ),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 24)),
              onPressed: () => showGitStashDialog(context, cubit),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('On main: draft'), findsOneWidget);
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('narrow layout and multi-line preview are read-only', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 540));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await open(tester);
    await tap(tester, find.text('View diff'));
    expect(find.text('+new'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(runner.writes, isEmpty);
  });

  testWidgets('save options survive confirmation and reset on success', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'local draft');
    await tap(tester, find.byType(Checkbox));
    await tap(tester, find.text('Save stash'));
    expect(runner.writes, isEmpty);
    await tap(tester, confirm);
    expect(runner.writes.single, [
      'stash',
      'push',
      '--include-untracked',
      '-m',
      'local draft',
      '--',
    ]);
    expect(find.text('Stash saved'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
  });

  testWidgets('delete shows the selected item and cancels safely', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text('Delete stash'));
    expect(find.textContaining('cannot be undone'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(runner.writes, isEmpty);
    expect(find.text('On main: draft'), findsOneWidget);
  });

  testWidgets('same-path edit during confirmation blocks the write', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text('Apply'));
    runner.tracked = '+changed';
    await tap(tester, confirm);
    expect(runner.writes, isEmpty);
    expect(find.textContaining('Review the current state'), findsOneWidget);
  });

  testWidgets('conflicted pop refreshes both cubit and list', (tester) async {
    await open(tester);
    runner.failApply = true;
    await tap(tester, find.text('Pop'));
    final reads = runner.listReads;
    await tap(tester, confirm);
    expect(runner.listReads, greaterThan(reads + 1));
    expect(cubit.state.status.hasConflicts, isTrue);
    expect(runner.writes.single[1], 'apply');
    expect(find.textContaining('The stash was kept'), findsOneWidget);
    expect(find.textContaining('private-diagnostic'), findsNothing);
    expect(find.text('On main: draft'), findsOneWidget);
  });

  testWidgets('switching repositories cancels pending confirmation', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, find.text('Delete stash'));
    await cubit.setRepoRoot('/other');
    await tester.pumpAndSettle();
    await tap(tester, confirm);
    expect(runner.writes, isEmpty);
    expect(find.textContaining('Review the current state'), findsOneWidget);
  });
}
