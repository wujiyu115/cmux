import '../../../widgets/git/git_graph_layout.dart';
import 'mobile_git_models.dart';

/// Maximum lanes the phone graph column reserves room for. Lane painting is
/// clipped by [GitGraphRowView], so a repository with more parallel branches
/// still keeps the commit subject readable on a 320dp screen.
const int mobileGitGraphMaxLanes = 4;

/// Lane layout for the phone's commit history, built page by page.
///
/// Reuses the desktop [GitGraphLayout] so lanes, merge joins and colours match
/// the desktop review graph exactly. Each `scmHistory` page carries its own
/// `parents`, so a page is laid out from the previous page's
/// [GitGraphLayoutResult.tailLanes] — that is what keeps a lane running across
/// the "load more" boundary instead of restarting at lane 0.
class MobileGitGraphBuilder {
  final _rows = <GitGraphRow>[];
  List<String?> _tailLanes = const [];
  int _laneCount = 1;

  /// Number of commits laid out so far; row `i` belongs to commit `i`.
  int get length => _rows.length;

  /// Widest row seen so far, so every column stays aligned down the list.
  int get laneCount => _laneCount;

  /// Lanes to reserve width for, capped for narrow screens.
  int get visibleLaneCount => _laneCount < 1
      ? 1
      : (_laneCount > mobileGitGraphMaxLanes
            ? mobileGitGraphMaxLanes
            : _laneCount);

  GitGraphRow? rowAt(int index) =>
      index < 0 || index >= _rows.length ? null : _rows[index];

  /// Drops every row and the lanes still awaited at the bottom.
  void reset() {
    _rows.clear();
    _tailLanes = const [];
    _laneCount = 1;
  }

  /// Lays out one more history page, continuing the previous page's lanes.
  ///
  /// Malformed rows (no sha) are skipped by the caller; an empty page keeps the
  /// pending lanes so a later page can still finish them.
  void append(List<MobileGitCommit> commits) {
    if (commits.isEmpty) return;
    final result = GitGraphLayout.build([
      for (final commit in commits) commit.toGraphCommit(),
    ], startLanes: _tailLanes);
    _rows.addAll(result.rows);
    _tailLanes = result.tailLanes;
    if (result.laneCount > _laneCount) _laneCount = result.laneCount;
  }

  /// Lays out [commits] in one pass — used by tests and single-page callers.
  static List<GitGraphRow> layoutOnce(List<MobileGitCommit> commits) =>
      GitGraphLayout.build([
        for (final commit in commits) commit.toGraphCommit(),
      ]).rows;
}
