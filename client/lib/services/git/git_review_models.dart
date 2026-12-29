// Read-only commit history / branch comparison models for the review panel.
//
// Produced by [GitReviewService] (`git_review_service.dart`). All fields are
// non-nullable so callers (desktop review panel, phone snapshot payloads) can
// serialize them without null checks.

import 'package:equatable/equatable.dart';

import '../../models/git_status.dart';

/// One commit row in the history list.
class GitReviewCommit extends Equatable {
  const GitReviewCommit({
    required this.sha,
    required this.subject,
    required this.author,
    required this.date,
  });

  /// Full commit SHA (40 or 64 hex chars).
  final String sha;

  /// First line of the commit message (`%s`).
  final String subject;

  /// Author name (`%an`).
  final String author;

  /// Author date (`%aI`), parsed to a [DateTime]; falls back to the epoch when
  /// git reports something unparseable.
  final DateTime date;

  /// ISO-8601 author date for wire payloads.
  String get dateIso8601 => date.toIso8601String();

  @override
  List<Object?> get props => [sha, subject, author, date];
}

/// Where a decoration printed by `git log --decorate=full` came from.
enum GitReviewRefKind {
  /// `HEAD` (and the branch it points at).
  head,

  /// A local branch (`refs/heads/*`).
  branch,

  /// A remote-tracking ref (`refs/remotes/*`).
  remote,

  /// An annotated or lightweight tag (`refs/tags/*`).
  tag,
}

/// One ref name decorating a commit in the history graph.
class GitReviewRef extends Equatable {
  const GitReviewRef({required this.name, required this.kind});

  /// Display name with the `refs/heads/`, `refs/remotes/` or `refs/tags/`
  /// prefix stripped (`main`, `origin/main`, `v1.2.0`).
  final String name;

  final GitReviewRefKind kind;

  @override
  List<Object?> get props => [name, kind];
}

/// One commit of the history graph: the commit row plus its parents and refs.
///
/// [parents] is ordered (first parent first) and may be empty for a root
/// commit. [refs] holds the decorations git reported for the commit.
class GitReviewGraphCommit extends Equatable {
  const GitReviewGraphCommit({
    required this.commit,
    this.parents = const [],
    this.refs = const [],
  });

  final GitReviewCommit commit;

  final List<String> parents;

  final List<GitReviewRef> refs;

  String get sha => commit.sha;

  /// True when the commit joins two or more parents.
  bool get isMerge => parents.length > 1;

  /// True when `HEAD` points at this commit.
  bool get isHead => refs.any((ref) => ref.kind == GitReviewRefKind.head);

  @override
  List<Object?> get props => [commit, ...parents, ...refs];
}

/// Result of comparing `HEAD` against the merge-base with a base ref.
///
/// [files] / [additions] / [deletions] describe the changes on the current
/// branch *since it diverged from [base]* — never the base tip itself, so
/// commits the base gained later are not attributed to this branch.
class GitBranchComparison extends Equatable {
  const GitBranchComparison({
    required this.mergeBase,
    required this.files,
    this.additions = 0,
    this.deletions = 0,
  });

  /// Full SHA of `git merge-base <base> HEAD`.
  final String mergeBase;

  /// Changed paths between [mergeBase] and `HEAD`.
  final List<GitFileChange> files;

  /// Total added lines (binary files contribute 0).
  final int additions;

  /// Total deleted lines (binary files contribute 0).
  final int deletions;

  bool get hasChanges => files.isNotEmpty;

  @override
  List<Object?> get props => [mergeBase, additions, deletions, ...files];
}
