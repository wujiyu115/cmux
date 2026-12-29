import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/pairing_client_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/git/mobile_git_graph.dart';
import 'package:teampilot/pages/pairing/git/mobile_git_models.dart';
import 'package:teampilot/pages/pairing/git/mobile_git_page.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/widgets/git/git_graph_painter.dart';

class _Desktop extends Fake implements PairingClient {}

class _GraphMobile extends PairingClientCubit {
  _GraphMobile() : super(settings: InMemoryPairingSettingsRepository()) {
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
  Map<String, Object?> history = const {'items': [], 'more': false};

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
      'scmHistory' => history,
      _ => const <String, Object?>{},
    };
  }

  List<Map<String, Object?>> argsFor(String action) => [
    for (final call in calls)
      if (call.$1 == action) call.$2,
  ];
}

Map<String, Object?> _snapshot({bool hasGraph = true}) => {
  'repo': true,
  'branch': 'main',
  'ahead': 0,
  'behind': 0,
  'more': false,
  'scmVersion': 1,
  'ticket': 't-1',
  'conflicts': false,
  'stagedCount': 0,
  'unstagedCount': 1,
  'canPatch': true,
  'hasGraph': hasGraph,
  'items': [
    {'path': 'work.txt', 'staged': false, 'badge': 'M'},
  ],
};

Map<String, Object?> _commit(
  String sha, {
  List<String> parents = const [],
  List<Map<String, String>> refs = const [],
}) => {
  'sha': sha,
  'subject': 'Commit $sha',
  'author': 'Dev',
  'date': '2024-05-06T07:08:09Z',
  'parents': parents,
  'refs': refs,
};

MobileGitCommit _model(Map<String, Object?> json) =>
    MobileGitCommit.fromJson(json)!;

Widget _wrap(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  test('graph lanes continue across history pages', () {
    final page1 = [
      _model(
        _commit(
          'a',
          parents: ['c'],
          refs: [
            {'name': 'HEAD', 'kind': 'head'},
            {'name': 'main', 'kind': 'branch'},
          ],
        ),
      ),
      _model(_commit('b', parents: ['c'])),
    ];
    final page2 = [_model(_commit('c'))];

    final builder = MobileGitGraphBuilder();
    builder.append(page1);
    expect(builder.length, 2);
    expect(builder.rowAt(0)!.nodeLane, 0);
    // A second branch tip takes the next free lane instead of reusing lane 0.
    expect(builder.rowAt(1)!.nodeLane, 1);
    expect(builder.rowAt(1)!.throughLanes, [0]);
    expect(builder.laneCount, 2);

    builder.append(page2);
    expect(builder.length, 3);
    // The merge parent lands on the lane the previous page left waiting.
    final merge = builder.rowAt(2)!;
    expect(merge.nodeLane, 0);
    expect(merge.incomingLanes, [0]);
    expect(merge.isTip, isFalse);

    // Laid out on its own the same page knows nothing about the open lane.
    final standalone = MobileGitGraphBuilder.layoutOnce(page2).single;
    expect(standalone.incomingLanes, isEmpty);
    expect(standalone.isTip, isTrue);
  });

  test('graph lane width is capped for a narrow phone column', () {
    final wide = [
      _model(_commit('m', parents: ['p1', 'p2', 'p3', 'p4', 'p5'])),
      for (final parent in ['p1', 'p2', 'p3', 'p4', 'p5'])
        _model(_commit(parent)),
    ];
    final builder = MobileGitGraphBuilder()..append(wide);
    expect(builder.laneCount, greaterThan(mobileGitGraphMaxLanes));
    expect(builder.visibleLaneCount, mobileGitGraphMaxLanes);
  });

  testWidgets('history draws the graph and refs across pages', (tester) async {
    final mobile = _GraphMobile()..git = _snapshot();
    mobile.history = {
      'items': [
        _commit(
          'a',
          parents: ['c'],
          refs: [
            {'name': 'HEAD', 'kind': 'head'},
            {'name': 'main', 'kind': 'branch'},
          ],
        ),
        _commit('b', parents: ['c']),
      ],
      'more': true,
    };
    addTearDown(mobile.close);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(MobileGitPanel(cubit: mobile, catalogId: mobile.catalogId)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(mobile.argsFor('scmHistory').single, {'ticket': 't-1', 'skip': 0});
    expect(find.byType(GitGraphRowView), findsNWidgets(2));
    expect(find.text('HEAD'), findsOneWidget);
    expect(find.text('main'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The next page continues the same lanes instead of starting over.
    mobile.history = {
      'items': [
        _commit(
          'c',
          refs: [
            {'name': 'v1', 'kind': 'tag'},
          ],
        ),
      ],
      'more': false,
    };
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(mobile.argsFor('scmHistory').last, {'ticket': 't-1', 'skip': 2});
    expect(find.byType(GitGraphRowView), findsNWidgets(3));
    expect(find.text('v1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('host without hasGraph keeps the plain history list', (
    tester,
  ) async {
    final mobile = _GraphMobile()..git = _snapshot(hasGraph: false);
    mobile.history = {
      'items': [
        {
          'sha': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          'subject': 'Initial commit',
          'author': 'Dev',
          'date': '2024-05-06T07:08:09Z',
        },
      ],
      'more': false,
    };
    addTearDown(mobile.close);
    await tester.pumpWidget(
      _wrap(MobileGitPanel(cubit: mobile, catalogId: mobile.catalogId)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Initial commit'), findsOneWidget);
    expect(find.byType(GitGraphRowView), findsNothing);
    expect(find.byIcon(Icons.commit), findsOneWidget);
  });
}
