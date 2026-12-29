// Models shared by the GitHub pull-request service and dialog.
//
// Nothing here touches the network or spawns a process: the service turns `gh`
// JSON into these immutable snapshots, and the dialog renders them.

import 'package:equatable/equatable.dart';

/// Failure codes a caller maps to localized text.
enum GitPrError {
  invalidRoot,
  notRepository,
  ghUnavailable,
  noGithubRepo,
  invalidNumber,
  invalidBranch,
  notPushed,
  emptyTitle,
  emptyReviewBody,
  prNotOpen,
  invalidHeadOid,
}

/// Validation failure; [detail] is for diagnostics, never localized prose.
class GitPrValidationException implements Exception {
  const GitPrValidationException(this.error, [this.detail]);

  final GitPrError error;
  final String? detail;

  @override
  String toString() =>
      'GitPrValidationException(${error.name}'
      '${detail == null ? '' : ': $detail'})';
}

/// The repository, branch or PR head moved since the confirmed snapshot.
class GitPrStaleException implements Exception {
  const GitPrStaleException();

  @override
  String toString() => 'GitPrStaleException';
}

/// The caller went away (`active()` returned false) around the write.
class GitPrAbortedException implements Exception {
  const GitPrAbortedException();

  @override
  String toString() => 'GitPrAbortedException';
}

/// One pull request row from `gh pr list`.
class GitPrSummary extends Equatable {
  const GitPrSummary({
    required this.number,
    required this.title,
    required this.headRefName,
    required this.baseRefName,
    required this.state,
    required this.isDraft,
    required this.headRefOid,
    this.author = '',
    this.url = '',
    this.updatedAt = '',
  });

  final int number;
  final String title;
  final String headRefName;
  final String baseRefName;
  final String state;
  final bool isDraft;
  final String headRefOid;
  final String author;
  final String url;
  final String updatedAt;

  bool get isOpen => state.toUpperCase() == 'OPEN';

  @override
  List<Object?> get props => [
    number,
    title,
    headRefName,
    baseRefName,
    state,
    isDraft,
    headRefOid,
    author,
    url,
  ];
}

/// One local branch that already has an upstream (i.e. was pushed).
class GitPrPushedBranch extends Equatable {
  const GitPrPushedBranch({
    required this.name,
    required this.oid,
    required this.upstreamRef,
  });

  final String name;
  final String oid;
  final String upstreamRef;

  @override
  List<Object?> get props => [name, oid, upstreamRef];
}

/// Everything the dialog shows before any write: repository identity, local
/// branch state and the open pull-request list.
class GitPrSnapshot extends Equatable {
  const GitPrSnapshot({
    required this.root,
    required this.slug,
    required this.token,
    required this.branches,
    required this.pullRequests,
    this.currentBranch,
    this.headOid,
  });

  final String root;

  /// `owner/name` reported by `gh repo view`.
  final String slug;

  /// Digest over slug, branch/HEAD state and pushed branches; a mismatch means
  /// the repository changed since the user confirmed.
  final String token;

  /// Local branches with an upstream configured.
  final List<GitPrPushedBranch> branches;
  final List<GitPrSummary> pullRequests;
  final String? currentBranch;
  final String? headOid;

  GitPrPushedBranch? branchNamed(String name) {
    for (final branch in branches) {
      if (branch.name == name) return branch;
    }
    return null;
  }

  GitPrSummary? prNumbered(int number) {
    for (final pr in pullRequests) {
      if (pr.number == number) return pr;
    }
    return null;
  }

  @override
  List<Object?> get props => [root, slug, token, currentBranch, headOid];
}

/// Full pull-request detail from `gh pr view`.
class GitPrDetail extends Equatable {
  const GitPrDetail({
    required this.number,
    required this.title,
    required this.state,
    required this.isDraft,
    required this.headRefName,
    required this.baseRefName,
    required this.headRefOid,
    this.body = '',
    this.author = '',
    this.url = '',
    this.reviewDecision = '',
    this.mergeable = '',
    this.additions = 0,
    this.deletions = 0,
    this.changedFiles = 0,
  });

  final int number;
  final String title;
  final String body;
  final String state;
  final bool isDraft;
  final String headRefName;
  final String baseRefName;
  final String headRefOid;
  final String author;
  final String url;
  final String reviewDecision;
  final String mergeable;
  final int additions;
  final int deletions;
  final int changedFiles;

  bool get isOpen => state.toUpperCase() == 'OPEN';

  @override
  List<Object?> get props => [
    number,
    title,
    state,
    isDraft,
    headRefName,
    baseRefName,
    headRefOid,
  ];
}

/// Detail plus its unified diff (`gh pr diff`).
class GitPrDetailView {
  const GitPrDetailView({required this.detail, required this.diff});

  final GitPrDetail detail;
  final String diff;
}

/// Review action submitted through `gh pr review`.
enum GitPrReviewEvent { comment, approve, requestChanges }

/// Merge strategy for `gh pr merge`.
enum GitPrMergeMethod { merge, squash, rebase }
