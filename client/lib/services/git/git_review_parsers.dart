// Pure parsers/validators shared by [GitReviewService].
//
// Kept free of IO so they can be unit-tested against canned git output.

import 'dart:convert';

import '../../models/git_status.dart';
import 'git_review_models.dart';

/// Field separator emitted by the `git log --format` template (`%x1f`).
const String gitReviewFieldSep = '\u001f';

/// Record separator emitted after each commit (`%x1e`).
const String gitReviewRecordSep = '\u001e';

/// `git log` format: full SHA, author name, strict ISO date, subject.
const String gitReviewLogFormat = '%H%x1f%an%x1f%aI%x1f%s%x1e';

/// `git log` format for the history graph: full SHA, space separated parents,
/// author name, strict ISO date, subject, decorations (with
/// `--decorate=full` so ref namespaces can be classified).
const String gitReviewGraphLogFormat = '%H%x1f%P%x1f%an%x1f%aI%x1f%s%x1f%D%x1e';

/// Marker appended when a diff exceeded the requested cap.
const String gitReviewTruncatedMarker = '[diff truncated';

/// Matches a status code from `--name-status` (`M`, `A`, `D`, `R100`, `C75`,
/// `T`, `U`, `X`) — used to skip stray tokens such as a commit id.
final RegExp _statusToken = RegExp(r'^[A-Z][0-9]*$');

final RegExp _numstatLine = RegExp(r'^(\d+|-)\t(\d+|-)\t');

final RegExp _hexSha = RegExp(r'^[0-9a-fA-F]{40}(?:[0-9a-fA-F]{24})?$');

/// True when [value] is a full (40 or 64 char) hex object name.
bool isFullGitSha(String value) => _hexSha.hasMatch(value);

/// True when a diff string was cut by [truncateReviewDiff].
bool gitReviewDiffWasTruncated(String diff) =>
    diff.contains(gitReviewTruncatedMarker);

/// Parses the output produced with [gitReviewLogFormat].
///
/// Tolerates the trailing newline git writes after each record and skips
/// malformed records instead of throwing.
List<GitReviewCommit> parseReviewLog(String stdout) {
  final commits = <GitReviewCommit>[];
  for (final rawRecord in stdout.split(gitReviewRecordSep)) {
    var record = rawRecord;
    while (record.startsWith('\n') || record.startsWith('\r')) {
      record = record.substring(1);
    }
    if (record.isEmpty) continue;

    final shaEnd = record.indexOf(gitReviewFieldSep);
    if (shaEnd <= 0) continue;
    final sha = record.substring(0, shaEnd).trim();
    if (sha.isEmpty) continue;

    final afterSha = record.substring(shaEnd + 1);
    final authorEnd = afterSha.indexOf(gitReviewFieldSep);
    if (authorEnd < 0) continue;
    final author = afterSha.substring(0, authorEnd);

    final afterAuthor = afterSha.substring(authorEnd + 1);
    final dateEnd = afterAuthor.indexOf(gitReviewFieldSep);
    if (dateEnd < 0) continue;
    final dateRaw = afterAuthor.substring(0, dateEnd);
    // Subject is everything left so a stray separator inside it is preserved.
    final subject = afterAuthor.substring(dateEnd + 1);

    commits.add(
      GitReviewCommit(
        sha: sha,
        subject: subject,
        author: author,
        date: parseReviewDate(dateRaw),
      ),
    );
  }
  return commits;
}

/// Parses the output produced with [gitReviewGraphLogFormat].
///
/// Records keep the order git printed them in (the caller asks for
/// `--topo-order`), so the lane layout can rely on parents appearing after
/// their children. Malformed records are skipped instead of throwing.
List<GitReviewGraphCommit> parseReviewGraphLog(String stdout) {
  final commits = <GitReviewGraphCommit>[];
  for (final rawRecord in stdout.split(gitReviewRecordSep)) {
    var record = rawRecord;
    while (record.startsWith('\n') || record.startsWith('\r')) {
      record = record.substring(1);
    }
    if (record.isEmpty) continue;

    final parts = record.split(gitReviewFieldSep);
    if (parts.length < 6) continue;

    final sha = parts[0].trim();
    if (sha.isEmpty) continue;

    final parents = parts[1]
        .trim()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList(growable: false);

    // The subject is everything between the date and the decorations so a
    // stray separator inside the message is preserved.
    final subject = parts.sublist(4, parts.length - 1).join(gitReviewFieldSep);

    commits.add(
      GitReviewGraphCommit(
        commit: GitReviewCommit(
          sha: sha,
          subject: subject,
          author: parts[2],
          date: parseReviewDate(parts[3]),
        ),
        parents: List.unmodifiable(parents),
        refs: List.unmodifiable(parseReviewRefs(parts.last)),
      ),
    );
  }
  return commits;
}

/// Parses a `%D` decoration string produced with `--decorate=full`.
///
/// Entries are comma separated (`HEAD -> refs/heads/main,
/// refs/remotes/origin/main, refs/tags/v1.0`). Unknown namespaces (stash,
/// notes, `refs/remotes/<remote>/HEAD`) are ignored.
List<GitReviewRef> parseReviewRefs(String decoration) {
  if (decoration.trim().isEmpty) return const [];
  final refs = <GitReviewRef>[];
  for (final rawEntry in decoration.split(',')) {
    var entry = rawEntry.trim();
    if (entry.isEmpty) continue;
    var isHead = false;
    if (entry.startsWith('HEAD -> ')) {
      isHead = true;
      entry = entry.substring('HEAD -> '.length).trim();
    } else if (entry == 'HEAD') {
      refs.add(const GitReviewRef(name: 'HEAD', kind: GitReviewRefKind.head));
      continue;
    }
    final classified = _classifyRef(entry);
    if (classified == null) continue;
    if (isHead) {
      refs.add(const GitReviewRef(name: 'HEAD', kind: GitReviewRefKind.head));
    }
    refs.add(classified);
  }
  return refs;
}

GitReviewRef? _classifyRef(String entry) {
  if (entry.startsWith('refs/heads/')) {
    final name = entry.substring('refs/heads/'.length);
    if (name.isEmpty) return null;
    return GitReviewRef(name: name, kind: GitReviewRefKind.branch);
  }
  if (entry.startsWith('refs/remotes/')) {
    final name = entry.substring('refs/remotes/'.length);
    // `origin/HEAD` only mirrors the remote's default branch.
    if (name.isEmpty || name.endsWith('/HEAD')) return null;
    return GitReviewRef(name: name, kind: GitReviewRefKind.remote);
  }
  if (entry.startsWith('refs/tags/')) {
    final name = entry.substring('refs/tags/'.length);
    if (name.isEmpty) return null;
    return GitReviewRef(name: name, kind: GitReviewRefKind.tag);
  }
  // `--decorate=full` never emits short names; accept them defensively so a
  // future flag change does not blank out the ref labels.
  if (entry.startsWith('tag: ')) {
    final name = entry.substring('tag: '.length).trim();
    if (name.isEmpty) return null;
    return GitReviewRef(name: name, kind: GitReviewRefKind.tag);
  }
  if (entry.startsWith('refs/')) return null;
  return GitReviewRef(name: entry, kind: GitReviewRefKind.branch);
}

/// Parses `%aI` strict ISO-8601 (also accepts raw unix seconds); never returns
/// null — unparseable input falls back to the epoch.
DateTime parseReviewDate(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return _epoch;
  final parsed = DateTime.tryParse(value);
  if (parsed != null) return parsed;
  final seconds = int.tryParse(value);
  if (seconds != null) {
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }
  return _epoch;
}

final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

/// Parses `git diff --name-status -z` (also `diff-tree --name-status -z`).
///
/// With `-z` each entry is `STATUS NUL path NUL`; renames/copies are
/// `R100 NUL old NUL new NUL`. Paths therefore keep spaces, quotes, tabs and
/// newlines verbatim and are never C-quoted. Returned entries carry
/// `staged: false` — they describe a commit (or a branch comparison), not the
/// index.
List<GitFileChange> parseNameStatusZ(String stdout) {
  if (stdout.isEmpty) return const [];
  final tokens = stdout.split('\u0000');
  final changes = <GitFileChange>[];
  var i = 0;
  while (i < tokens.length) {
    final status = tokens[i].trim();
    i++;
    if (status.isEmpty) continue;
    // Skip a stray commit-id line (diff-tree without --no-commit-id).
    if (!_statusToken.hasMatch(status)) continue;
    final code = status[0];
    if (code == 'R' || code == 'C') {
      if (i + 1 >= tokens.length) break;
      final oldPath = tokens[i++];
      final newPath = tokens[i++];
      if (newPath.isEmpty && oldPath.isEmpty) continue;
      changes.add(
        GitFileChange(
          path: newPath.isEmpty ? oldPath : newPath,
          originalPath: oldPath.isEmpty ? null : oldPath,
          kind: GitChangeKind.renamed,
          staged: false,
        ),
      );
      continue;
    }
    if (i >= tokens.length) break;
    final path = tokens[i++];
    if (path.isEmpty) continue;
    changes.add(
      GitFileChange(
        path: path,
        kind: gitChangeKindFromStatus(code),
        staged: false,
      ),
    );
  }
  return changes;
}

/// Maps a `--name-status` letter to a [GitChangeKind].
///
/// Copies map to [GitChangeKind.renamed] (the model has no copy kind) and
/// unmerged entries to [GitChangeKind.conflicted]; type changes count as
/// modifications.
GitChangeKind gitChangeKindFromStatus(String code) => switch (code) {
  'A' => GitChangeKind.added,
  'D' => GitChangeKind.deleted,
  'R' || 'C' => GitChangeKind.renamed,
  'U' => GitChangeKind.conflicted,
  _ => GitChangeKind.modified,
};

/// Sums `git diff --numstat` output. Binary entries (`-` `-`) and unparseable
/// lines contribute 0 lines.
({int additions, int deletions}) parseNumstat(String stdout) {
  var additions = 0;
  var deletions = 0;
  for (final line in const LineSplitter().convert(stdout)) {
    final match = _numstatLine.firstMatch(line);
    if (match == null) continue;
    additions += int.tryParse(match.group(1)!) ?? 0;
    deletions += int.tryParse(match.group(2)!) ?? 0;
  }
  return (additions: additions, deletions: deletions);
}

/// Caps a diff at [maxChars] on a line boundary and marks the cut so callers
/// (and users) can tell the body is incomplete. Mirrors
/// `GitService.stagedDiff`'s marker style.
String truncateReviewDiff(String diff, {required int maxChars}) {
  if (maxChars <= 0 || diff.length <= maxChars) return diff;
  var cut = diff.lastIndexOf('\n', maxChars);
  if (cut <= maxChars ~/ 2) cut = maxChars;
  final dropped = diff.length - cut;
  return '${diff.substring(0, cut)}\n\n'
      '$gitReviewTruncatedMarker: $dropped more characters]';
}
