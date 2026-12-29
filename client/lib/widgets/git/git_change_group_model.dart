// Pure model for the grouped git change list (conflicts → staged → unstaged →
// untracked), including search filtering, row flattening, selection keys and
// folder descendant resolution.
//
// Kept widget-free so large lists can be flattened and filtered cheaply in a
// single pass and unit-tested without a widget tree.

import 'package:path/path.dart' as p;

import '../../models/git_status.dart';
import '../../services/git/git_changes_visible_rows.dart';

/// Section order in the grouped changes list: conflicts first so unresolved
/// merges are never buried under ordinary edits.
enum GitChangeGroupId { conflicts, staged, unstaged, untracked }

/// One group's changes: [all] drives counts and selection validity, [visible]
/// is the search-filtered subset shown (and acted on) in the list.
class GitChangeGroupChanges {
  const GitChangeGroupChanges({
    required this.id,
    required this.all,
    required this.visible,
  });

  final GitChangeGroupId id;
  final List<GitFileChange> all;
  final List<GitFileChange> visible;

  bool get isEmpty => all.isEmpty;
  bool get isFiltered => visible.length != all.length;
}

/// Split [status] into the four collapsible groups, applying [query] as a
/// case-insensitive match on the repo-relative path (which also matches the
/// basename) or a rename's original path.
///
/// A path present in both the index and the worktree (partial staging) stays in
/// both [GitChangeGroupId.staged] and [GitChangeGroupId.unstaged] — the two
/// entries are independent rows with distinct selection keys.
List<GitChangeGroupChanges> buildGitChangeGroups({
  required GitRepoStatus status,
  String query = '',
}) {
  final conflicts = <String, GitFileChange>{};
  // Worktree-side unmerged entries win: they are the row the user resolves.
  for (final change in status.unstaged) {
    if (change.kind == GitChangeKind.conflicted) {
      conflicts.putIfAbsent(change.path, () => change);
    }
  }
  for (final change in status.staged) {
    if (change.kind == GitChangeKind.conflicted) {
      conflicts.putIfAbsent(change.path, () => change);
    }
  }
  final conflictChanges = conflicts.values.toList();
  final conflictPaths = conflicts.keys.toSet();

  final staged = status.staged;
  final unstaged = [
    for (final change in status.unstaged)
      if (change.kind != GitChangeKind.conflicted &&
          change.kind != GitChangeKind.untracked &&
          !conflictPaths.contains(change.path))
        change,
  ];
  final untracked = [
    for (final change in status.unstaged)
      if (change.kind == GitChangeKind.untracked &&
          !conflictPaths.contains(change.path))
        change,
  ];

  final needle = query.trim().toLowerCase();
  List<GitFileChange> filter(List<GitFileChange> changes) {
    if (needle.isEmpty) return changes;
    return [
      for (final change in changes)
        if (_matches(change, needle)) change,
    ];
  }

  return [
    for (final entry in <GitChangeGroupId, List<GitFileChange>>{
      GitChangeGroupId.conflicts: conflictChanges,
      GitChangeGroupId.staged: staged,
      GitChangeGroupId.unstaged: unstaged,
      GitChangeGroupId.untracked: untracked,
    }.entries)
      GitChangeGroupChanges(
        id: entry.key,
        all: entry.value,
        visible: filter(entry.value),
      ),
  ];
}

bool _matches(GitFileChange change, String needle) {
  if (p.posix.normalize(change.path).toLowerCase().contains(needle)) {
    return true;
  }
  final original = change.originalPath;
  return original != null && original.toLowerCase().contains(needle);
}

/// Stable selection key: group + area + path. The group prefix keeps the same
/// path selectable in both the staged and unstaged groups (partial staging)
/// and in the conflicts group.
String gitChangeSelectionKey(GitChangeGroupId groupId, GitFileChange change) =>
    '${groupId.name}:${change.staged ? 's' : 'u'}:${change.path}';

/// One selectable entry resolved back to its change and group.
class GitChangeSelectionEntry {
  const GitChangeSelectionEntry({required this.groupId, required this.change});

  final GitChangeGroupId groupId;
  final GitFileChange change;

  String get key => gitChangeSelectionKey(groupId, change);
}

/// Selection key → entry index over every group's unfiltered changes.
Map<String, GitChangeSelectionEntry> gitChangeSelectionIndex(
  List<GitChangeGroupChanges> groups,
) {
  final index = <String, GitChangeSelectionEntry>{};
  for (final group in groups) {
    for (final change in group.all) {
      final entry = GitChangeSelectionEntry(groupId: group.id, change: change);
      index.putIfAbsent(entry.key, () => entry);
    }
  }
  return index;
}

/// Every key that still exists in [groups] — used to drop stale selections
/// after a refresh, discard, stage or repo switch.
Set<String> gitChangeValidSelectionKeys(List<GitChangeGroupChanges> groups) {
  return {
    for (final group in groups)
      for (final change in group.all) gitChangeSelectionKey(group.id, change),
  };
}

/// Changes whose path lives under [folderPath] (visible subset only, so a
/// folder action never touches files hidden by the search filter).
List<GitFileChange> gitChangeFolderChanges(
  String folderPath,
  List<GitFileChange> changes,
) {
  final prefix = '${p.posix.normalize(folderPath)}/';
  return [
    for (final change in changes)
      if (p.posix.normalize(change.path).startsWith(prefix)) change,
  ];
}

/// One flattened row of the grouped list. Headers, folders and files all share
/// the fixed row extent so the list stays a uniform `SliverFixedExtentList`.
sealed class GitChangeGroupRow {
  const GitChangeGroupRow();
}

/// Collapsible group header row.
final class GitChangeGroupHeaderRow extends GitChangeGroupRow {
  const GitChangeGroupHeaderRow({
    required this.groupId,
    required this.visibleCount,
    required this.totalCount,
    required this.collapsed,
    required this.changes,
  });

  final GitChangeGroupId groupId;
  final int visibleCount;
  final int totalCount;
  final bool collapsed;

  /// Displayed (filtered) changes the header's batch action operates on.
  final List<GitFileChange> changes;
}

/// Folder row in tree mode.
final class GitChangeFolderRow extends GitChangeGroupRow {
  const GitChangeFolderRow({
    required this.groupId,
    required this.folderPath,
    required this.name,
    required this.depth,
    required this.changes,
    required this.selectionKeys,
  });

  final GitChangeGroupId groupId;
  final String folderPath;
  final String name;
  final int depth;

  /// Displayed descendant changes (explicit path list for folder actions).
  final List<GitFileChange> changes;

  /// Selection keys of the descendant file rows.
  final Set<String> selectionKeys;
}

/// File row (a change in one group).
final class GitChangeFileRow extends GitChangeGroupRow {
  const GitChangeFileRow({
    required this.groupId,
    required this.change,
    required this.depth,
  });

  final GitChangeGroupId groupId;
  final GitFileChange change;
  final int depth;

  String get key => gitChangeSelectionKey(groupId, change);
}

/// Flattened rows plus the file/folder rows used to measure content width.
class GitChangeGroupViewData {
  const GitChangeGroupViewData({required this.rows, required this.measureRows});

  final List<GitChangeGroupRow> rows;
  final List<GitChangesVisibleRow> measureRows;
}

/// Flatten [groups] into renderable rows, skipping empty groups and the
/// children of [collapsedGroups]. In tree mode ([tree] true) folders come from
/// [expandedFolderPaths]; in flat mode every change is a depth-0 full-path row.
GitChangeGroupViewData buildGitChangeGroupRows({
  required List<GitChangeGroupChanges> groups,
  required bool tree,
  required Set<String> expandedFolderPaths,
  required Set<GitChangeGroupId> collapsedGroups,
}) {
  final rows = <GitChangeGroupRow>[];
  final measureRows = <GitChangesVisibleRow>[];

  for (final group in groups) {
    // Groups with nothing to show are skipped: empty groups, and groups whose
    // changes are all filtered out by a search query.
    if (group.visible.isEmpty) continue;
    final collapsed = collapsedGroups.contains(group.id);
    rows.add(
      GitChangeGroupHeaderRow(
        groupId: group.id,
        visibleCount: group.visible.length,
        totalCount: group.all.length,
        collapsed: collapsed,
        changes: group.visible,
      ),
    );
    if (collapsed) continue;

    final visibleRows = tree
        ? visibleGitChangesRows(
            changes: group.visible,
            expandedFolderPaths: expandedFolderPaths,
          )
        : _flatVisibleRows(group.visible);
    measureRows.addAll(visibleRows);
    for (final visibleRow in visibleRows) {
      if (visibleRow.isFolder) {
        final folderPath = visibleRow.folderPath!;
        final descendants = gitChangeFolderChanges(folderPath, group.visible);
        rows.add(
          GitChangeFolderRow(
            groupId: group.id,
            folderPath: folderPath,
            name: visibleRow.name!,
            depth: visibleRow.depth,
            changes: descendants,
            selectionKeys: {
              for (final change in descendants)
                gitChangeSelectionKey(group.id, change),
            },
          ),
        );
        continue;
      }
      rows.add(
        GitChangeFileRow(
          groupId: group.id,
          change: visibleRow.change!,
          depth: visibleRow.depth,
        ),
      );
    }
  }

  return GitChangeGroupViewData(rows: rows, measureRows: measureRows);
}

List<GitChangesVisibleRow> _flatVisibleRows(List<GitFileChange> changes) {
  final sorted = changes.toList()
    ..sort(
      (a, b) => p.posix.normalize(a.path).compareTo(p.posix.normalize(b.path)),
    );
  return [
    for (final change in sorted)
      GitChangesVisibleRow.file(change: change, depth: 0),
  ];
}

/// Ordered selection keys of the file rows currently displayed.
List<String> gitChangeFileRowKeys(List<GitChangeGroupRow> rows) => [
  for (final row in rows)
    if (row is GitChangeFileRow) row.key,
];

/// Inclusive selection range between [anchorKey] and [targetKey] over the
/// displayed rows; falls back to [targetKey] when the anchor is not displayed.
List<String> gitChangeRangeSelectionKeys(
  List<GitChangeGroupRow> rows, {
  required String anchorKey,
  required String targetKey,
}) {
  final keys = gitChangeFileRowKeys(rows);
  final from = keys.indexOf(anchorKey);
  final to = keys.indexOf(targetKey);
  if (to < 0) return const [];
  if (from < 0) return [targetKey];
  final start = from <= to ? from : to;
  final end = from <= to ? to : from;
  return keys.sublist(start, end + 1);
}
