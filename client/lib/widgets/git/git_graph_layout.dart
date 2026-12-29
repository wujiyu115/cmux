// Pure lane layout for the commit history graph.
//
// Takes a page of [GitReviewGraphCommit]s in git's display order (the service
// asks for `--topo-order`, so every parent is listed after its children) and
// assigns each commit a lane column plus the edges drawn inside its row.
//
// The layout is stateless across pages on purpose: the panel re-runs it over
// every commit it has loaded so far, which reproduces the exact lane state of
// an incremental run. [GitGraphLayout.build] also accepts `startLanes` so a
// caller (or a test) can continue a previous page's lanes explicitly, and
// returns the `tailLanes` to hand to the next page.

import '../../services/git/git_review_models.dart';

/// One row of the graph: the commit's node plus the edges crossing the row.
class GitGraphRow {
  const GitGraphRow({
    required this.sha,
    required this.nodeLane,
    required this.laneCount,
    required this.throughLanes,
    required this.incomingLanes,
    required this.outgoingLanes,
    required this.isMerge,
    required this.isTip,
    required this.isHead,
  });

  /// Commit this row belongs to.
  final String sha;

  /// Lane the node dot is drawn in.
  final int nodeLane;

  /// Number of lanes this row spans (at least `nodeLane + 1`).
  final int laneCount;

  /// Lanes that pass straight through the row untouched.
  final List<int> throughLanes;

  /// Lanes entering the row from the top and converging into the node.
  ///
  /// Contains [nodeLane] when the node continues its own lane vertically, and
  /// additional lanes when a branch is merged or two lines meet.
  final List<int> incomingLanes;

  /// Lanes the node's parents continue into below the row.
  ///
  /// One entry per parent: [nodeLane] for the first parent on its own lane,
  /// another lane for a merge parent, or an existing lane when the parent is
  /// already awaited there (merge convergence).
  final List<int> outgoingLanes;

  /// True when the commit has more than one parent.
  final bool isMerge;

  /// True when nothing above the row led into the node (a branch tip).
  final bool isTip;

  /// True when `HEAD` points at this commit.
  final bool isHead;

  @override
  String toString() =>
      'GitGraphRow(${sha.substring(0, sha.length > 8 ? 8 : sha.length)}, '
      'lane: $nodeLane/$laneCount, in: $incomingLanes, out: $outgoingLanes, '
      'through: $throughLanes)';
}

/// Result of laying out one batch of commits.
class GitGraphLayoutResult {
  const GitGraphLayoutResult({required this.rows, required this.tailLanes});

  final List<GitGraphRow> rows;

  /// Lanes still awaiting a commit at the bottom of the batch — pass to the
  /// next page's [GitGraphLayout.build] to keep lanes running across pages.
  final List<String?> tailLanes;

  int get laneCount {
    var max = 1;
    for (final row in rows) {
      if (row.laneCount > max) max = row.laneCount;
    }
    return max;
  }
}

class GitGraphLayout {
  const GitGraphLayout._();

  /// Lays out [commits] (display order: children before parents).
  ///
  /// [startLanes] carries the lanes a previous page left open; each entry is
  /// the sha still awaited in that column (null for a free column).
  static GitGraphLayoutResult build(
    List<GitReviewGraphCommit> commits, {
    List<String?> startLanes = const [],
  }) {
    final lanes = <String?>[...startLanes];
    final rows = <GitGraphRow>[];

    for (final graphCommit in commits) {
      final sha = graphCommit.sha;
      var nodeLane = lanes.indexOf(sha);
      final isTip = nodeLane < 0;
      if (isTip) {
        nodeLane = lanes.indexOf(null);
        if (nodeLane < 0) {
          lanes.add(null);
          nodeLane = lanes.length - 1;
        }
      }

      final before = List<String?>.of(lanes);
      // The node consumes its lane; parents are placed right after so the
      // first parent can stay in the same column.
      lanes[nodeLane] = null;

      final incoming = <int>[];
      for (var lane = 0; lane < before.length; lane++) {
        if (before[lane] == sha) incoming.add(lane);
      }

      final outgoing = <int>[];
      var nodeLaneUsed = false;
      for (final parent in graphCommit.parents) {
        if (parent.isEmpty) continue;
        final existing = lanes.indexOf(parent);
        if (existing >= 0) {
          if (!outgoing.contains(existing)) outgoing.add(existing);
          continue;
        }
        int target;
        if (!nodeLaneUsed) {
          target = nodeLane;
          nodeLaneUsed = true;
        } else {
          target = lanes.indexOf(null);
          if (target < 0) {
            lanes.add(null);
            target = lanes.length - 1;
          }
        }
        lanes[target] = parent;
        if (!outgoing.contains(target)) outgoing.add(target);
      }

      final through = <int>[];
      for (var lane = 0; lane < before.length; lane++) {
        final awaited = before[lane];
        if (awaited == null || awaited == sha) continue;
        if (lanes[lane] == awaited) through.add(lane);
      }

      // Keep the lane count compact: free columns at the end carry no edges.
      while (lanes.isNotEmpty && lanes.last == null) {
        lanes.removeLast();
      }

      var laneCount = before.length > lanes.length
          ? before.length
          : lanes.length;
      for (final lane in [...incoming, ...outgoing, ...through]) {
        if (lane + 1 > laneCount) laneCount = lane + 1;
      }

      rows.add(
        GitGraphRow(
          sha: sha,
          nodeLane: nodeLane,
          laneCount: laneCount,
          throughLanes: List.unmodifiable(through),
          incomingLanes: List.unmodifiable(incoming),
          outgoingLanes: List.unmodifiable(outgoing),
          isMerge: graphCommit.isMerge,
          isTip: isTip,
          isHead: graphCommit.isHead,
        ),
      );
    }

    return GitGraphLayoutResult(
      rows: List.unmodifiable(rows),
      tailLanes: List.unmodifiable(lanes),
    );
  }
}
