import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_review_models.dart';
import 'package:teampilot/widgets/git/git_graph_layout.dart';

GitReviewGraphCommit _c(
  String id, {
  List<String> parents = const [],
  List<GitReviewRef> refs = const [],
  String? subject,
}) {
  final sha = id.padRight(40, '0');
  return GitReviewGraphCommit(
    commit: GitReviewCommit(
      sha: sha,
      subject: subject ?? 'commit $id',
      author: 'dev',
      date: DateTime.utc(2024, 1, 1),
    ),
    parents: [for (final p in parents) p.padRight(40, '0')],
    refs: refs,
  );
}

String _sha(String id) => id.padRight(40, '0');

void main() {
  group('GitGraphLayout.build', () {
    test('a linear history stays in one lane', () {
      final result = GitGraphLayout.build([
        _c(
          'c',
          parents: ['b'],
          refs: const [
            GitReviewRef(name: 'HEAD', kind: GitReviewRefKind.head),
            GitReviewRef(name: 'main', kind: GitReviewRefKind.branch),
          ],
        ),
        _c('b', parents: ['a']),
        _c('a'),
      ]);

      expect(result.laneCount, 1);
      expect(result.tailLanes, isEmpty);
      expect(result.rows.map((r) => r.nodeLane), [0, 0, 0]);
      expect(result.rows[0].isTip, isTrue);
      expect(result.rows[0].isHead, isTrue);
      expect(result.rows[0].incomingLanes, isEmpty);
      expect(result.rows[0].outgoingLanes, [0]);
      expect(result.rows[1].incomingLanes, [0]);
      expect(result.rows[1].outgoingLanes, [0]);
      expect(result.rows[2].outgoingLanes, isEmpty);
      expect(result.rows.every((r) => !r.isMerge), isTrue);
    });

    test('a fork opens a second lane and keeps lanes parallel', () {
      // c (main) -> b (main) -> a ; d (feature) branched from a.
      final result = GitGraphLayout.build([
        _c('d', parents: ['a']),
        _c('c', parents: ['b']),
        _c('b', parents: ['a']),
        _c('a'),
      ]);

      expect(result.rows[0].nodeLane, 0);
      expect(result.rows[1].nodeLane, 1, reason: 'second tip takes lane 1');
      expect(result.rows[1].throughLanes, [0]);
      expect(result.rows[2].nodeLane, 1);
      // Both lanes wait for `a`, so lane 0 runs through untouched.
      expect(result.rows[2].throughLanes, [0]);
      expect(result.rows[2].outgoingLanes, [0], reason: 'merges into lane 0');
      expect(result.rows[3].nodeLane, 0);
      expect(result.rows[3].incomingLanes, [0]);
      expect(result.laneCount, 2);
      expect(result.tailLanes, isEmpty);
    });

    test('a merge commit fans out to both parents', () {
      // m merges f into main; m is a child of p1 (main) and p2 (feature).
      final result = GitGraphLayout.build([
        _c('m', parents: ['p1', 'p2']),
        _c('p1', parents: ['r']),
        _c('p2', parents: ['r']),
        _c('r'),
      ]);

      final merge = result.rows[0];
      expect(merge.isMerge, isTrue);
      expect(merge.nodeLane, 0);
      expect(merge.outgoingLanes, [0, 1], reason: 'one lane per parent');
      expect(merge.laneCount, 2);
      expect(result.rows[1].nodeLane, 0);
      expect(result.rows[1].throughLanes, [1]);
      expect(result.rows[2].nodeLane, 1);
      expect(result.rows[2].throughLanes, [0]);
      expect(result.rows[3].nodeLane, 0);
      expect(result.rows[3].incomingLanes, [0]);
      expect(result.tailLanes, isEmpty);
    });

    test('continuation across pages keeps the open lanes', () {
      final page1 = GitGraphLayout.build([
        _c('m', parents: ['p1', 'p2']),
        _c('p1', parents: ['r']),
      ]);
      // Lanes still awaiting their commit after page 1.
      expect(page1.tailLanes, hasLength(2));
      expect(page1.tailLanes.first, _sha('r'));
      expect(page1.tailLanes[1], _sha('p2'));

      final page2 = GitGraphLayout.build([
        _c('p2', parents: ['r']),
        _c('r'),
      ], startLanes: page1.tailLanes);

      expect(page2.rows[0].nodeLane, 1, reason: 'lane 1 was awaiting p2');
      expect(page2.rows[0].isTip, isFalse, reason: 'continues from page 1');
      expect(page2.rows[0].incomingLanes, [1]);
      expect(page2.rows[0].throughLanes, [0], reason: 'lane 0 still awaits r');
      expect(page2.rows[1].nodeLane, 0);
      expect(page2.rows[1].incomingLanes, [0]);
      expect(page2.tailLanes, isEmpty);
    });

    test('re-running over every loaded commit matches the paged run', () {
      final all = [
        _c('m', parents: ['p1', 'p2']),
        _c('p1', parents: ['r']),
        _c('p2', parents: ['r']),
        _c('r'),
      ];
      final once = GitGraphLayout.build(all);
      final paged = [
        ...GitGraphLayout.build(all.sublist(0, 2)).rows,
        ...GitGraphLayout.build(
          all.sublist(2),
          startLanes: GitGraphLayout.build(all.sublist(0, 2)).tailLanes,
        ).rows,
      ];

      expect(paged.length, once.rows.length);
      for (var i = 0; i < once.rows.length; i++) {
        expect(paged[i].nodeLane, once.rows[i].nodeLane, reason: 'row $i');
        expect(paged[i].laneCount, once.rows[i].laneCount, reason: 'row $i');
        expect(paged[i].incomingLanes, once.rows[i].incomingLanes);
        expect(paged[i].outgoingLanes, once.rows[i].outgoingLanes);
        expect(paged[i].throughLanes, once.rows[i].throughLanes);
      }
    });

    test('empty input yields no rows and keeps start lanes', () {
      final result = GitGraphLayout.build([], startLanes: [_sha('x'), null]);
      expect(result.rows, isEmpty);
      expect(result.tailLanes, [_sha('x'), null]);
      expect(result.laneCount, 1);
    });

    test('tip lanes are reused once freed, keeping the graph dense', () {
      // Three independent tips that all point at the same root commit.
      final result = GitGraphLayout.build([
        _c('t1', parents: ['r']),
        _c('t2', parents: ['r']),
        _c('t3', parents: ['r']),
        _c('r'),
      ]);

      expect(result.rows.map((r) => r.nodeLane), [0, 1, 1, 0]);
      expect(result.rows[1].throughLanes, [0]);
      expect(result.rows[1].outgoingLanes, [0], reason: 'curves into r');
      expect(result.rows[2].isTip, isTrue);
      expect(result.rows[3].incomingLanes, [0]);
      expect(result.laneCount, 2);
      expect(result.tailLanes, isEmpty);
    });
  });
}
