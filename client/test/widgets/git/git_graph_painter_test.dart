import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_review_models.dart';
import 'package:teampilot/widgets/git/git_graph_layout.dart';
import 'package:teampilot/widgets/git/git_graph_painter.dart';
import 'package:teampilot/widgets/git/git_graph_refs.dart';

GitGraphRow _row({
  int nodeLane = 0,
  int laneCount = 1,
  List<int> through = const [],
  List<int> incoming = const [0],
  List<int> outgoing = const [0],
  bool isMerge = false,
  bool isTip = false,
  bool isHead = false,
}) => GitGraphRow(
  sha: 'a' * 40,
  nodeLane: nodeLane,
  laneCount: laneCount,
  throughLanes: through,
  incomingLanes: incoming,
  outgoingLanes: outgoing,
  isMerge: isMerge,
  isTip: isTip,
  isHead: isHead,
);

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: Center(child: SizedBox(width: 240, height: 46, child: child)),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('gitGraphLaneColor', () {
    test('cycles the palette per lane and is stable', () {
      expect(gitGraphLaneColor(0), gitGraphPalette[0]);
      expect(gitGraphLaneColor(1), isNot(gitGraphLaneColor(0)));
      expect(
        gitGraphLaneColor(gitGraphPalette.length),
        gitGraphPalette.first,
        reason: 'wraps around',
      );
      expect(gitGraphLaneColor(-1), isNotNull);
    });
  });

  group('GitGraphRowView', () {
    test('widthFor reserves one lane per column and caps at max lanes', () {
      expect(GitGraphRowView.widthFor(1), gitGraphLaneWidth);
      expect(GitGraphRowView.widthFor(3), gitGraphLaneWidth * 3);
      expect(
        GitGraphRowView.widthFor(gitGraphMaxLanes + 4),
        gitGraphLaneWidth * gitGraphMaxLanes,
      );
      expect(GitGraphRowView.widthFor(0), gitGraphLaneWidth);
    });

    testWidgets('paints through, incoming and outgoing edges', (tester) async {
      await _pump(
        tester,
        GitGraphRowView(
          row: _row(
            nodeLane: 1,
            laneCount: 3,
            through: const [2],
            incoming: const [0, 1],
            outgoing: const [0, 1, 2],
          ),
        ),
      );

      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('merge and head rows paint without errors', (tester) async {
      await _pump(
        tester,
        GitGraphRowView(
          row: _row(isMerge: true, isHead: true, outgoing: const [0, 1]),
          selected: true,
          laneCount: 2,
        ),
      );

      final custom = tester.widgetList<CustomPaint>(find.byType(CustomPaint));
      expect(custom.any((c) => c.painter is GitGraphRowPainter), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('clips lanes beyond the visible cap', (tester) async {
      await _pump(
        tester,
        GitGraphRowView(
          row: _row(nodeLane: 9, laneCount: 10, incoming: const [9]),
        ),
      );

      expect(find.byType(ClipRect), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('GitGraphRowPainter.shouldRepaint', () {
    test('repaints only when the row, selection or surface changes', () {
      const surface = Color(0xFFFFFFFF);
      final row = _row();
      final painter = GitGraphRowPainter(row: row, surfaceColor: surface);

      expect(
        painter.shouldRepaint(
          GitGraphRowPainter(row: row, surfaceColor: surface),
        ),
        isFalse,
      );
      expect(
        painter.shouldRepaint(
          GitGraphRowPainter(row: row, surfaceColor: surface, selected: true),
        ),
        isTrue,
      );
      expect(
        painter.shouldRepaint(
          GitGraphRowPainter(
            row: _row(nodeLane: 1, laneCount: 2),
            surfaceColor: surface,
          ),
        ),
        isTrue,
      );
    });
  });

  group('GitGraphRefChips', () {
    testWidgets('renders branch, remote, tag and head labels', (tester) async {
      await _pump(
        tester,
        const GitGraphRefChips(
          maxVisible: 4,
          refs: [
            GitReviewRef(name: 'HEAD', kind: GitReviewRefKind.head),
            GitReviewRef(name: 'main', kind: GitReviewRefKind.branch),
            GitReviewRef(name: 'origin/main', kind: GitReviewRefKind.remote),
            GitReviewRef(name: 'v1.2.0', kind: GitReviewRefKind.tag),
          ],
        ),
      );

      expect(find.text('HEAD'), findsOneWidget);
      expect(find.text('main'), findsOneWidget);
      expect(find.text('origin/main'), findsOneWidget);
      expect(find.text('v1.2.0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('collapses overflowing refs into a counter', (tester) async {
      await _pump(
        tester,
        const GitGraphRefChips(
          refs: [
            GitReviewRef(name: 'main', kind: GitReviewRefKind.branch),
            GitReviewRef(name: 'origin/main', kind: GitReviewRefKind.remote),
            GitReviewRef(name: 'v1.2.0', kind: GitReviewRefKind.tag),
          ],
        ),
      );

      expect(find.text('main'), findsOneWidget);
      expect(find.text('origin/main'), findsOneWidget);
      expect(find.text('v1.2.0'), findsNothing);
      expect(find.text('+1'), findsOneWidget);
    });

    testWidgets('renders nothing when there are no refs', (tester) async {
      await _pump(tester, const GitGraphRefChips(refs: []));

      expect(find.byType(Text), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
