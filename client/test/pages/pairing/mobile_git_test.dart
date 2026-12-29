import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/pairing_client_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/git/mobile_git_confirm.dart';
import 'package:teampilot/pages/pairing/git/mobile_git_page.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/theme/app_theme.dart';
import 'package:teampilot/theme/mobile_control_theme.dart';

class _Desktop extends Fake implements PairingClient {}

class _ScmMobile extends PairingClientCubit {
  _ScmMobile({this.catalogId = 'ws:1'})
    : super(settings: InMemoryPairingSettingsRepository()) {
    emit(
      PairingClientState(
        phase: PairingClientPhase.mirroring,
        activeCatalogId: catalogId,
      ),
    );
  }

  final String catalogId;

  @override
  final PairingClient client = _Desktop();

  final calls = <(String, Map<String, Object?>)>[];
  Map<String, Object?> git = const {};
  Map<String, Object?> history = const {'items': [], 'more': false};
  Map<String, Object?> commitFiles = const {'items': [], 'more': false};
  Map<String, Object?> commitDiff = const {'diff': '', 'truncated': false};
  Map<String, Object?> diff = const {'diff': '', 'truncated': false};
  Map<String, Object?> Function(Map<String, Object?> args)? onWrite;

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
      'scmHistory' => history,
      'scmCommitFiles' => commitFiles,
      'scmCommitDiff' => commitDiff,
      'scmWrite' => onWrite?.call(args) ?? {'ok': true},
      _ => const <String, Object?>{},
    };
  }

  List<Map<String, Object?>> argsFor(String action) => [
    for (final call in calls)
      if (call.$1 == action) call.$2,
  ];
}

Map<String, Object?> _modernGit({String? upstream}) => {
  'repo': true,
  'branch': 'main',
  'ahead': 1,
  'behind': 0,
  'more': false,
  'scmVersion': 1,
  'ticket': 't-1',
  'upstream': upstream,
  'conflicts': false,
  'stagedCount': 1,
  'unstagedCount': 2,
  'items': [
    {'path': 'staged.txt', 'staged': true, 'badge': 'M'},
    {'path': 'work.txt', 'staged': false, 'badge': 'A'},
    {'path': 'work2.txt', 'staged': false, 'badge': 'D'},
  ],
};

Widget _wrap(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

Future<void> _pump(WidgetTester tester, _ScmMobile mobile) async {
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

/// Lets a success snack bar expire so it cannot cover the next tap target.
Future<void> _dismissSnack(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Finder _rowIcon(String path, IconData icon) => find.descendant(
  of: find.ancestor(of: find.text(path), matching: find.byType(ListTile)),
  matching: find.byIcon(icon),
);

void main() {
  tearDown(() => MobileGitDrafts.instance.clear('ws:1'));

  testWidgets(
    'mobile theme keeps a long branch usable in a narrow panel with keyboard open',
    (tester) async {
      final mobile = _ScmMobile()
        ..git = {
          ..._modernGit(upstream: 'origin/topic'),
          'branch': 'feature/mobile-source-control-long-title',
        };
      addTearDown(mobile.close);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final theme = mobileControlTheme(buildDarkTheme());
      final cs = theme.colorScheme;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: TpTheme(
            data: mobileTpTheme(
              cs,
              TpToastTheme.fromColorScheme(cs, backgroundColor: cs.surface),
            ),
            child: MobileGitPage(cubit: mobile, catalogId: mobile.catalogId),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('work.txt'), findsOneWidget);
      await tester.longPress(find.text('work.txt'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 290);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('modern panel searches, diffs, batches, drafts and commits', (
    tester,
  ) async {
    final mobile = _ScmMobile()..git = _modernGit();
    mobile.diff = const {'diff': '@@ -1 +1 @@\n-old\n+new', 'truncated': false};
    addTearDown(mobile.close);
    await _pump(tester, mobile);

    expect(find.text('staged.txt'), findsOneWidget);
    expect(find.text('work.txt'), findsOneWidget);
    expect(find.text('work2.txt'), findsOneWidget);
    expect(find.textContaining('No upstream'), findsOneWidget);

    // Staged and unstaged scopes each request their own diff range.
    await tester.tap(find.text('work.txt'));
    await tester.pumpAndSettle();
    expect(find.text('Working tree changes (vs staged index)'), findsOneWidget);
    expect(find.textContaining('+new'), findsOneWidget);
    expect(mobile.argsFor('scmDiff').single, {
      'ticket': 't-1',
      'path': 'work.txt',
      'staged': false,
    });
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Search narrows the list without losing the commit composer.
    await tester.enterText(find.byType(TextField).first, 'work2');
    await tester.pumpAndSettle();
    expect(find.text('work2.txt'), findsOneWidget);
    expect(find.text('work.txt'), findsNothing);
    expect(find.text('staged.txt'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();

    // Multi-select stages only the selected files, after confirmation.
    await tester.longPress(find.text('work.txt'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('work2.txt'));
    await tester.pumpAndSettle();
    expect(find.text('Selected 2'), findsOneWidget);
    await _tapText(tester, 'Stage selected');
    expect(find.text('Stage selected files?'), findsOneWidget);
    await _tapText(tester, 'Confirm');
    final stage = mobile.argsFor('scmWrite').single;
    expect(stage['op'], 'stage');
    expect(stage['ticket'], 't-1');
    expect(stage['paths'], ['work.txt', 'work2.txt']);
    expect(stage.containsKey('message'), isFalse);

    // The commit draft lives in a store independent from the panel state.
    await tester.enterText(find.byType(TextField).last, 'feat: ship it');
    await tester.pumpAndSettle();
    expect(MobileGitDrafts.instance.read('ws:1'), 'feat: ship it');
    await tester.pumpWidget(
      _wrap(
        MobileGitPanel(
          key: const ValueKey('remount'),
          cubit: mobile,
          catalogId: 'ws:1',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('feat: ship it'), findsOneWidget);

    // Commit is confirmed, sent once, then clears the draft.
    await _tapButton(tester, 'Commit');
    expect(find.text('Commit staged changes?'), findsOneWidget);
    await _tapText(tester, 'Confirm');
    final commit = mobile
        .argsFor('scmWrite')
        .where((args) => args['op'] == 'commit')
        .single;
    expect(commit['message'], 'feat: ship it');
    expect(MobileGitDrafts.instance.read('ws:1'), isNull);
    expect(
      tester
          .widget<TpButton>(find.widgetWithText(TpButton, 'Commit'))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('push needs an upstream and pull is fast-forward only', (
    tester,
  ) async {
    final mobile = _ScmMobile()..git = _modernGit(upstream: 'origin/main');
    addTearDown(mobile.close);
    await _pump(tester, mobile);

    await _tapButton(tester, 'Push');
    expect(find.textContaining('origin/main'), findsWidgets);
    await _tapText(tester, 'Confirm');
    expect(mobile.argsFor('scmWrite').single['op'], 'push');
    await _dismissSnack(tester);

    await _tapButton(tester, 'Pull');
    expect(find.text('Pull (fast-forward only)?'), findsOneWidget);
    await _tapText(tester, 'Confirm');
    final pull = mobile
        .argsFor('scmWrite')
        .where((args) => args['op'] == 'pull')
        .single;
    expect(pull['ticket'], 't-1');

    // No upstream: push is disabled and explained.
    final noUpstream = _ScmMobile(catalogId: 'ws:2')..git = _modernGit();
    addTearDown(noUpstream.close);
    await tester.pumpWidget(
      _wrap(MobileGitPanel(cubit: noUpstream, catalogId: 'ws:2')),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<TpButton>(find.widgetWithText(TpButton, 'Push')).onPressed,
      isNull,
    );
    expect(
      find.text('Push needs an upstream branch; set one on the desktop.'),
      findsOneWidget,
    );
  });

  testWidgets('stale writes refresh the snapshot without replaying', (
    tester,
  ) async {
    final mobile = _ScmMobile()..git = _modernGit();
    mobile.onWrite = (_) => const {'ok': false, 'error': 'stale'};
    addTearDown(mobile.close);
    await _pump(tester, mobile);
    final gitCallsBefore = mobile.argsFor('git').length;

    await tester.tap(_rowIcon('work.txt', Icons.add_circle_outline));
    await tester.pumpAndSettle();
    await _tapText(tester, 'Confirm');

    expect(mobile.argsFor('scmWrite'), hasLength(1));
    expect(mobile.argsFor('git').length, greaterThan(gitCallsBefore));
    expect(
      find.text('State expired. Refreshed — review and try again.'),
      findsOneWidget,
    );
    await _dismissSnack(tester);
  });

  testWidgets(
    'legacy host keeps stage/unstage and a labelled whole-file diff',
    (tester) async {
      final mobile = _ScmMobile()
        ..git = const {
          'repo': true,
          'branch': 'main',
          'ahead': 0,
          'behind': 0,
          'more': false,
          'items': [
            {'path': 'a.txt', 'staged': false, 'badge': 'M'},
          ],
        };
      addTearDown(mobile.close);
      await _pump(tester, mobile);

      expect(
        find.text(
          'This desktop version only supports staging files and whole-file diffs against HEAD.',
        ),
        findsOneWidget,
      );
      expect(find.text('History'), findsNothing);
      expect(find.text('Push'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);

      await tester.tap(find.byIcon(Icons.add_circle_outline));
      await tester.pumpAndSettle();
      expect(
        find.text('Stage changes on the desktop for this file?'),
        findsOneWidget,
      );
      await _tapText(tester, 'Confirm');
      expect(mobile.argsFor('stage'), [
        {'path': 'a.txt'},
      ]);
      expect(mobile.argsFor('scmWrite'), isEmpty);

      await tester.tap(find.text('a.txt'));
      await tester.pumpAndSettle();
      expect(find.text('Whole file vs HEAD (older desktop)'), findsOneWidget);
      expect(find.text('Could not load the diff.'), findsOneWidget);
    },
  );

  testWidgets('reconnect makes the panel read-only', (tester) async {
    final mobile = _ScmMobile()..git = _modernGit();
    addTearDown(mobile.close);
    await _pump(tester, mobile);

    mobile.emit(mobile.state.copyWith(reconnecting: true));
    await tester.pumpAndSettle();
    expect(find.text('Offline · Read only'), findsOneWidget);
    final button = tester.widget<IconButton>(
      find.ancestor(
        of: _rowIcon('work.txt', Icons.add_circle_outline),
        matching: find.byType(IconButton),
      ),
    );
    expect(button.onPressed, isNull);
    expect(mobile.argsFor('scmWrite'), isEmpty);
  });

  testWidgets('commit history opens its file list and per-commit diff', (
    tester,
  ) async {
    final mobile = _ScmMobile()..git = _modernGit();
    const sha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
    mobile.history = const {
      'items': [
        {
          'sha': sha,
          'subject': 'Initial commit',
          'author': 'Dev',
          'date': '2024-05-06T07:08:09Z',
        },
      ],
      'more': false,
    };
    mobile.commitFiles = const {
      'items': [
        {'path': 'lib/main.dart', 'badge': 'M'},
      ],
      'more': false,
    };
    mobile.commitDiff = const {
      'diff': '@@ -1 +1 @@\n-old\n+added line',
      'truncated': true,
    };
    addTearDown(mobile.close);
    await _pump(tester, mobile);

    await _tapText(tester, 'History');
    expect(mobile.argsFor('scmHistory').single, {'ticket': 't-1', 'skip': 0});
    expect(find.text('Initial commit'), findsOneWidget);

    await tester.tap(find.text('Initial commit'));
    await tester.pumpAndSettle();
    expect(mobile.argsFor('scmCommitFiles').single, {
      'ticket': 't-1',
      'sha': sha,
    });
    expect(find.text('Changed files'), findsOneWidget);

    await tester.tap(find.text('lib/main.dart'));
    await tester.pumpAndSettle();
    expect(mobile.argsFor('scmCommitDiff').single, {
      'ticket': 't-1',
      'sha': sha,
      'path': 'lib/main.dart',
    });
    expect(find.text('Changes introduced by this commit'), findsOneWidget);
    expect(find.textContaining('+added line'), findsOneWidget);
    expect(find.text('Diff is truncated.'), findsOneWidget);
  });
}
