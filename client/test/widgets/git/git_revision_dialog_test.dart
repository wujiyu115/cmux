import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/widgets/git/git_revision_dialog.dart';

import '../../services/git/git_revision_fake.dart';
import '../../support/post_frame_test_harness.dart';

class _RevisionCubit extends GitCubit {
  _RevisionCubit(RevisionRunner runner)
    : super(service: GitService(runner: runner)) {
    debugSetState(const GitState(repoRoot: '/repo'));
  }
  int refreshes = 0;

  @override
  Future<void> refresh() async {
    refreshes++;
  }
}

void main() {
  late AppLocalizations l;
  late RevisionRunner runner;
  late _RevisionCubit cubit;

  setUpAll(() async {
    setUpTestAppStorage();
    l = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDownAll(tearDownTestAppStorage);
  setUp(() {
    runner = RevisionRunner();
    cubit = _RevisionCubit(runner);
  });
  tearDown(() => cubit.close());

  Future<void> open(WidgetTester tester, {String? initial}) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showGitRevisionDialog(context, cubit, initialSha: initial),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String label) async {
    final button = find.text(label);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('search other branches and back out without writing', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(EditableText), 'topic');
    await tester.pumpAndSettle();
    expect(find.text('Current change'), findsNothing);
    await press(tester, 'Side change');
    await press(tester, l.scmRevisionRevert);
    expect(find.text(l.scmRevisionRevertEffect), findsOneWidget);
    expect(find.textContaining('file.txt'), findsOneWidget);
    await press(tester, l.scmRevisionBack);
    expect(runner.writes, isEmpty);
  });

  testWidgets('history SHA requires confirmation, success refreshes cubit', (
    tester,
  ) async {
    await open(tester, initial: revisionOther);
    await press(tester, l.scmRevisionPick);
    expect(runner.writes, isEmpty);
    await press(tester, l.scmRevisionConfirm);
    expect(runner.writes.single.last, revisionOther);
    expect(cubit.refreshes, 1);
    expect(find.text(l.scmRevisionSuccess), findsOneWidget);
  });

  testWidgets('failed pick exposes pending operation and warns before abort', (
    tester,
  ) async {
    runner.conflictOnWrite = true;
    await open(tester, initial: revisionOther);
    await press(tester, l.scmRevisionPick);
    await press(tester, l.scmRevisionConfirm);
    expect(cubit.refreshes, 1);
    expect(find.text(l.scmRevisionConflicts), findsOneWidget);
    expect(find.text('conflict file.txt'), findsOneWidget);
    expect(find.textContaining('sensitive'), findsNothing);
    final resume = tester.widget<TpButton>(
      find.widgetWithText(TpButton, l.scmRevisionResume),
    );
    expect(resume.onPressed, isNull);
    await press(tester, l.scmRevisionAbort);
    expect(find.text(l.scmRevisionAbortEffect), findsOneWidget);
    expect(runner.writes, hasLength(1));
    runner.conflictOnWrite = false;
    await press(tester, l.scmRevisionConfirm);
    expect(runner.writes.last.last, '--abort');
    expect(cubit.refreshes, 2);
  });

  testWidgets(
    'refresh after staging allows confirmed continue on a narrow view',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      runner.marker = 'REVERT_HEAD';
      runner.records = '1 .M N... file.txt\x00';
      await open(tester);
      expect(find.text(l.scmRevisionStage), findsOneWidget);
      runner.records = '1 M. N... file.txt\x00';
      await press(tester, l.scmRevisionRefresh);
      await press(tester, l.scmRevisionResume);
      expect(find.text(l.scmRevisionResumeEffect), findsOneWidget);
      expect(runner.writes, isEmpty);
      await press(tester, l.scmRevisionConfirm);
      expect(runner.writes.single.last, '--continue');
      expect(cubit.refreshes, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('switching repositories invalidates a pending confirmation', (
    tester,
  ) async {
    await open(tester, initial: revisionOther);
    await press(tester, l.scmRevisionPick);
    cubit.debugSetState(const GitState(repoRoot: '/different'));
    await tester.pumpAndSettle();
    expect(find.text(l.scmRevisionStale), findsOneWidget);
    expect(find.text(l.scmRevisionConfirm), findsNothing);
    expect(runner.writes, isEmpty);
  });
}
