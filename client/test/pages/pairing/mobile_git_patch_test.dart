import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/pairing_client_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/git/mobile_git_page.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/services/git/git_patch.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/theme/app_theme.dart';
import 'package:teampilot/theme/mobile_control_theme.dart';

class _Desktop extends Fake implements PairingClient {}

class _PatchMobile extends PairingClientCubit {
  _PatchMobile() : super(settings: InMemoryPairingSettingsRepository()) {
    emit(
      PairingClientState(
        phase: PairingClientPhase.mirroring,
        activeCatalogId: 'ws:1',
      ),
    );
  }

  final String catalogId = 'ws:1';

  @override
  final PairingClient client = _Desktop();

  final calls = <(String, Map<String, Object?>)>[];
  Map<String, Object?> git = const {};
  Map<String, Object?> diff = const {'diff': '', 'truncated': false};
  Map<String, Object?> patch = const {};
  Map<String, Object?> Function(Map<String, Object?> args)? onApplyPatch;

  @override
  Future<Map<String, Object?>> workbench(
    String catalogId,
    String action, [
    Map<String, Object?> args = const {},
  ]) async {
    expect(catalogId, this.catalogId);
    calls.add((action, Map<String, Object?>.from(args)));
    return switch (action) {
      'git' => git,
      'scmDiff' => diff,
      'scmPatch' => patch,
      'scmApplyPatch' => onApplyPatch?.call(args) ?? {'ok': true},
      _ => const <String, Object?>{},
    };
  }

  List<Map<String, Object?>> argsFor(String action) => [
    for (final call in calls)
      if (call.$1 == action) call.$2,
  ];
}

const String _diffText =
    'diff --git a/work.txt b/work.txt\n'
    'index 1111111..2222222 100644\n'
    '--- a/work.txt\n'
    '+++ b/work.txt\n'
    '@@ -1,2 +1,3 @@\n'
    ' line one\n'
    '-old line\n'
    '+new line\n'
    '+added\n';

const String _binaryDiff =
    'diff --git a/work.txt b/work.txt\n'
    'index 1111111..2222222 100644\n'
    'Binary files a/work.txt and b/work.txt differ\n';

Map<String, Object?> _snapshot({
  bool canPatch = true,
  List<Map<String, Object?>>? items,
}) => {
  'repo': true,
  'branch': 'main',
  'ahead': 0,
  'behind': 0,
  'more': false,
  'scmVersion': 1,
  'ticket': 't-1',
  'conflicts': false,
  'stagedCount': 0,
  'unstagedCount': 2,
  'canPatch': canPatch,
  'hasGraph': false,
  'items':
      items ??
      [
        {'path': 'work.txt', 'staged': false, 'badge': 'M'},
        {'path': 'new.txt', 'staged': false, 'badge': 'A'},
      ],
};

Widget _wrap(Widget child) {
  final theme = mobileControlTheme(buildDarkTheme());
  final scheme = theme.colorScheme;
  return TpTheme(
    data: mobileTpTheme(
      scheme,
      TpToastTheme.fromColorScheme(scheme, backgroundColor: scheme.surface),
    ),
    child: MaterialApp(
      theme: theme,
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

Future<void> _pump(WidgetTester tester, _PatchMobile mobile) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _wrap(MobileGitPanel(cubit: mobile, catalogId: mobile.catalogId)),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _tapButton(WidgetTester tester, String label) async {
  final finder = find.widgetWithText(TpButton, label);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Opens work.txt's diff, then the line-selection page.
Future<void> _openPatchPage(
  WidgetTester tester, {
  String path = 'work.txt',
}) async {
  await tester.tap(find.text(path));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.fact_check_outlined));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('selects lines, previews and applies after confirmation', (
    tester,
  ) async {
    final mobile = _PatchMobile()
      ..git = _snapshot()
      ..patch = const {'diff': _diffText, 'patchId': 'p-1'};
    addTearDown(mobile.close);
    await _pump(tester, mobile);

    await _openPatchPage(tester);
    expect(mobile.argsFor('scmPatch').single, {
      'ticket': 't-1',
      'path': 'work.txt',
      'staged': false,
    });
    // One block checkbox plus the three selectable lines.
    final boxes = find.byType(Checkbox);
    expect(boxes, findsNWidgets(4));
    expect(find.text('Selected lines 0'), findsOneWidget);

    final ids = GitPatch.parse(_diffText).hunks.first.selectableLines
        .map((line) => line.id)
        .toList();
    await tester.tap(boxes.at(1));
    await tester.pumpAndSettle();
    expect(find.text('Selected lines 1'), findsOneWidget);

    // Preview rebuilds the patch locally, so nothing is written yet.
    await _tapButton(tester, 'Preview');
    expect(find.text('Patch preview'), findsOneWidget);
    expect(
      find.textContaining('@@ -1,2 +1,1 @@\n line one\n-old line'),
      findsOneWidget,
    );
    await _tapText(tester, 'Close');
    expect(mobile.argsFor('scmApplyPatch'), isEmpty);

    // Whole file is selected through the block checkbox.
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('Selected lines 3'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Selected lines 1'), findsOneWidget);

    await _tapButton(tester, 'Stage selected lines');
    expect(find.text('Stage the selected lines of this file?'), findsOneWidget);
    await _tapText(tester, 'Confirm');

    expect(mobile.argsFor('scmApplyPatch').single, {
      'ticket': 't-1',
      'patchId': 'p-1',
      'lines': [ids.first],
    });
    // Success refreshes: parent snapshot, diff and a fresh patch id.
    expect(mobile.argsFor('scmPatch'), hasLength(2));
    expect(mobile.argsFor('scmDiff'), hasLength(2));
    expect(find.text('Selected lines applied.'), findsOneWidget);
    expect(mobile.argsFor('scmApplyPatch'), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('applying the last hunk leaves no patch to reopen', (
    tester,
  ) async {
    final mobile = _PatchMobile()
      ..git = _snapshot()
      ..patch = const {'diff': _diffText, 'patchId': 'p-1'};
    mobile.onApplyPatch = (_) {
      mobile.git = {
        ..._snapshot(items: []),
        'ticket': 'next',
        'unstagedCount': 0,
      };
      return const {'ok': true};
    };
    addTearDown(mobile.close);
    await _pump(tester, mobile);
    await _openPatchPage(tester);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await _tapButton(tester, 'Stage selected lines');
    await _tapText(tester, 'Confirm');
    expect(mobile.argsFor('scmPatch'), hasLength(1));
    expect(mobile.argsFor('scmApplyPatch'), hasLength(1));
    expect(find.byIcon(Icons.fact_check_outlined), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
  });

  testWidgets('stale apply refreshes and clears the selection', (tester) async {
    final mobile = _PatchMobile()
      ..git = _snapshot()
      ..patch = const {'diff': _diffText, 'patchId': 'p-1'};
    mobile.onApplyPatch = (_) => const {'ok': false, 'error': 'stale'};
    addTearDown(mobile.close);
    await _pump(tester, mobile);

    await _openPatchPage(tester);
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pumpAndSettle();
    await _tapButton(tester, 'Stage selected lines');
    await _tapText(tester, 'Confirm');

    expect(mobile.argsFor('scmApplyPatch'), hasLength(1));
    expect(
      find.text(
        'Selection expired. The diff was reloaded — select the lines again.',
      ),
      findsOneWidget,
    );
    expect(mobile.argsFor('scmPatch'), hasLength(2));
    expect(find.text('Selected lines 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unsupported and unmodified files hide line selection', (
    tester,
  ) async {
    final mobile = _PatchMobile()
      ..git = _snapshot()
      ..patch = const {'diff': _diffText, 'patchId': 'p-1'};
    addTearDown(mobile.close);
    await _pump(tester, mobile);

    // An added file is not line-selectable: the diff page has no action.
    await tester.tap(find.text('new.txt'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.fact_check_outlined), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // A binary diff parses as unsupported, so no checkbox is offered.
    mobile.patch = const {'diff': _binaryDiff, 'patchId': 'p-2'};
    await _openPatchPage(tester);
    expect(
      find.text('This file cannot be staged line by line.'),
      findsOneWidget,
    );
    expect(find.byType(Checkbox), findsNothing);
    expect(find.widgetWithText(TpButton, 'Stage selected lines'), findsNothing);
    expect(mobile.argsFor('scmApplyPatch'), isEmpty);
  });

  testWidgets('host without canPatch keeps the whole-file diff only', (
    tester,
  ) async {
    final mobile = _PatchMobile()..git = _snapshot(canPatch: false);
    addTearDown(mobile.close);
    await _pump(tester, mobile);

    await tester.tap(find.text('work.txt'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.fact_check_outlined), findsNothing);
    expect(mobile.argsFor('scmPatch'), isEmpty);
  });
}
