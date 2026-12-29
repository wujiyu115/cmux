import '../../../services/git/git_review_models.dart';

/// Wire models for the paired-phone source control view.
///
/// The host answers `workbench('git')` with the legacy shape plus, on newer
/// desktops, `scmVersion`, `ticket` and status counters. Everything that needs
/// a ticket is gated behind [MobileGitSnapshot.isModern] so an older desktop
/// keeps working read-only-ish (legacy stage/unstage + whole-file diff).
class MobileGitItem {
  const MobileGitItem({
    required this.path,
    required this.staged,
    required this.badge,
  });

  final String path;
  final bool staged;
  final String badge;

  /// Key used for selection state: staged and unstaged entries for the same
  /// path are distinct rows the host has to address separately.
  String get key => '${staged ? 's' : 'u'}:$path';

  /// Only a tracked, modified file can be staged line by line. Untracked,
  /// added, deleted and renamed rows keep the whole-file actions, matching the
  /// host, which refuses anything but `M`.
  bool get lineSelectable => badge == 'M';

  static MobileGitItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final path = raw['path'];
    if (path is! String || path.isEmpty) return null;
    final badge = raw['badge'];
    return MobileGitItem(
      path: path,
      staged: raw['staged'] == true,
      badge: badge is String && badge.isNotEmpty ? badge : '?',
    );
  }
}

class MobileGitSnapshot {
  const MobileGitSnapshot({
    required this.isRepository,
    this.repoKey,
    required this.branch,
    required this.ahead,
    required this.behind,
    required this.more,
    required this.scmVersion,
    required this.ticket,
    required this.upstream,
    required this.conflicts,
    required this.stagedCount,
    required this.unstagedCount,
    required this.canPatch,
    required this.hasGraph,
    required this.items,
  });

  final bool isRepository;
  final String? repoKey;
  final String branch;
  final int ahead;
  final int behind;

  /// The host capped the file list; counts may exceed [items].
  final bool more;
  final int? scmVersion;
  final String? ticket;
  final String? upstream;
  final bool conflicts;
  final int stagedCount;
  final int unstagedCount;

  /// The host answers `scmPatch` / `scmApplyPatch`, so a single file diff can
  /// be staged line by line. Absent on older hosts, where it stays false.
  final bool canPatch;

  /// `scmHistory` rows carry `parents` / `refs`, so the phone can draw the
  /// commit graph. Absent on older hosts, where it stays false.
  final bool hasGraph;

  final List<MobileGitItem> items;

  /// True only when the desktop speaks the first SCM protocol version and
  /// handed us a ticket. Anything else is treated as the legacy host.
  bool get isModern =>
      scmVersion != null &&
      scmVersion! >= 1 &&
      ticket != null &&
      ticket!.isNotEmpty;

  List<MobileGitItem> get staged => [
    for (final item in items)
      if (item.staged) item,
  ];

  List<MobileGitItem> get unstaged => [
    for (final item in items)
      if (!item.staged) item,
  ];

  static int _int(Object? raw) =>
      raw is int ? raw : (raw is num ? raw.toInt() : 0);

  static MobileGitSnapshot fromJson(Map<String, Object?> raw) {
    final ticket = raw['ticket'];
    final upstream = raw['upstream'];
    final version = raw['scmVersion'];
    return MobileGitSnapshot(
      isRepository: raw['repo'] == true,
      repoKey: raw['repoKey'] as String?,
      branch: raw['branch'] is String ? raw['branch'] as String : '',
      ahead: _int(raw['ahead']),
      behind: _int(raw['behind']),
      more: raw['more'] == true,
      scmVersion: version is int
          ? version
          : (version is num ? version.toInt() : null),
      ticket: ticket is String && ticket.isNotEmpty ? ticket : null,
      upstream: upstream is String && upstream.isNotEmpty ? upstream : null,
      conflicts: raw['conflicts'] == true,
      stagedCount: _int(raw['stagedCount']),
      unstagedCount: _int(raw['unstagedCount']),
      canPatch: raw['canPatch'] == true,
      hasGraph: raw['hasGraph'] == true,
      items: [
        if (raw['items'] is List)
          for (final entry in raw['items'] as List)
            if (MobileGitItem.fromJson(entry) case final item?) item,
      ],
    );
  }
}

class MobileGitDiff {
  const MobileGitDiff({required this.diff, required this.truncated});

  final String diff;
  final bool truncated;

  static MobileGitDiff fromJson(Map<String, Object?> raw) => MobileGitDiff(
    diff: raw['diff'] is String ? raw['diff'] as String : '',
    truncated: raw['truncated'] == true,
  );
}

class MobileGitCommit {
  const MobileGitCommit({
    required this.sha,
    required this.subject,
    required this.author,
    required this.date,
    this.parents = const [],
    this.refs = const [],
  });

  final String sha;
  final String subject;
  final String author;
  final DateTime? date;

  /// Ordered parents (first parent first); empty for a root commit and for
  /// history from an older host without `hasGraph`.
  final List<String> parents;

  /// Ref decorations (`HEAD`, branches, remotes, tags) of this commit.
  final List<GitReviewRef> refs;

  String get shortSha => sha.length > 7 ? sha.substring(0, 7) : sha;

  /// Desktop graph model for [GitGraphLayout] / [GitGraphRowView].
  GitReviewGraphCommit toGraphCommit() => GitReviewGraphCommit(
    commit: GitReviewCommit(
      sha: sha,
      subject: subject,
      author: author,
      date: date ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    ),
    parents: parents,
    refs: refs,
  );

  static MobileGitCommit? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final sha = raw['sha'];
    if (sha is! String || sha.isEmpty) return null;
    final subject = raw['subject'];
    final author = raw['author'];
    final date = raw['date'];
    final rawParents = raw['parents'];
    final rawRefs = raw['refs'];
    return MobileGitCommit(
      sha: sha,
      subject: subject is String && subject.isNotEmpty ? subject : sha,
      author: author is String ? author : '',
      date: date is String ? DateTime.tryParse(date) : null,
      parents: [
        if (rawParents is List)
          for (final entry in rawParents)
            if (entry is String && entry.isNotEmpty) entry,
      ],
      refs: [
        if (rawRefs is List)
          for (final entry in rawRefs)
            if (mobileGitRefFromJson(entry) case final ref?) ref,
      ],
    );
  }
}

/// Parses one `{name, kind}` decoration; unknown kinds are dropped instead of
/// failing the whole page.
GitReviewRef? mobileGitRefFromJson(Object? raw) {
  if (raw is! Map) return null;
  final name = raw['name'];
  if (name is! String || name.isEmpty) return null;
  final kind = switch (raw['kind']) {
    'head' => GitReviewRefKind.head,
    'branch' => GitReviewRefKind.branch,
    'remote' => GitReviewRefKind.remote,
    'tag' => GitReviewRefKind.tag,
    _ => null,
  };
  if (kind == null) return null;
  return GitReviewRef(name: name, kind: kind);
}

class MobileGitHistoryPage {
  const MobileGitHistoryPage({required this.items, required this.more});

  final List<MobileGitCommit> items;
  final bool more;

  static MobileGitHistoryPage fromJson(Map<String, Object?> raw) =>
      MobileGitHistoryPage(
        more: raw['more'] == true,
        items: [
          if (raw['items'] is List)
            for (final entry in raw['items'] as List)
              if (MobileGitCommit.fromJson(entry) case final commit?) commit,
        ],
      );
}

class MobileGitCommitFile {
  const MobileGitCommitFile({required this.path, required this.badge});

  final String path;
  final String badge;

  static MobileGitCommitFile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final path = raw['path'];
    if (path is! String || path.isEmpty) return null;
    final badge = raw['badge'];
    return MobileGitCommitFile(
      path: path,
      badge: badge is String && badge.isNotEmpty ? badge : '?',
    );
  }
}

class MobileGitCommitFilesPage {
  const MobileGitCommitFilesPage({required this.items, required this.more});

  final List<MobileGitCommitFile> items;
  final bool more;

  static MobileGitCommitFilesPage fromJson(Map<String, Object?> raw) =>
      MobileGitCommitFilesPage(
        more: raw['more'] == true,
        items: [
          if (raw['items'] is List)
            for (final entry in raw['items'] as List)
              if (MobileGitCommitFile.fromJson(entry) case final file?) file,
        ],
      );
}

enum MobileGitWriteFailure { stale, rejected, failed, conflict, unsupported }

class MobileGitWriteResult {
  const MobileGitWriteResult.ok() : ok = true, failure = null;

  const MobileGitWriteResult.failed(this.failure) : ok = false;

  final bool ok;
  final MobileGitWriteFailure? failure;

  static MobileGitWriteResult fromJson(Map<String, Object?> raw) {
    if (raw['ok'] == true) return const MobileGitWriteResult.ok();
    final code = raw['error'] is String ? raw['error'] as String : '';
    return MobileGitWriteResult.failed(_failureFor(code));
  }

  /// Failure of an answer that carries `error` without always carrying `ok`
  /// (the `scmPatch` read shares the write error vocabulary). Returns null when
  /// the answer reported neither `ok: false` nor an error code.
  static MobileGitWriteFailure? failureOf(Map<String, Object?> raw) {
    if (raw['ok'] == true) return null;
    final code = raw['error'];
    if (code is! String || code.isEmpty) {
      return raw['ok'] == false ? MobileGitWriteFailure.failed : null;
    }
    return _failureFor(code);
  }

  static MobileGitWriteFailure _failureFor(String code) => switch (code) {
    'stale' => MobileGitWriteFailure.stale,
    'rejected' => MobileGitWriteFailure.rejected,
    'conflict' => MobileGitWriteFailure.conflict,
    'unsupported' => MobileGitWriteFailure.unsupported,
    _ => MobileGitWriteFailure.failed,
  };
}

/// One single-file diff plus the host-side id that authorises applying a line
/// selection to it. The host remembers exactly one `patchId`, so requesting
/// another patch invalidates every earlier selection.
class MobileGitPatch {
  const MobileGitPatch({required this.diff, required this.patchId});

  /// Raw `git diff` text for the file scope; [GitPatch.parse] turns it into
  /// selectable lines.
  final String diff;

  final String patchId;
}

/// `scmPatch` / `scmApplyPatch` refused the request with a host failure code.
class MobileGitPatchException implements Exception {
  const MobileGitPatchException(this.failure);

  final MobileGitWriteFailure failure;
}

/// Capabilities the host advertised alongside the current ticket.
class MobileGitHostCapabilities {
  const MobileGitHostCapabilities({
    required this.ticket,
    required this.hasGraph,
    required this.canPatch,
  });

  final String ticket;
  final bool hasGraph;
  final bool canPatch;

  bool sameAs(MobileGitHostCapabilities? other) =>
      other != null &&
      other.ticket == ticket &&
      other.hasGraph == hasGraph &&
      other.canPatch == canPatch;
}

/// A read came back `{error: 'stale'}`: the ticket no longer matches the
/// working tree, index, HEAD or subscription. Refresh the snapshot.
class MobileGitStaleException implements Exception {
  const MobileGitStaleException();
}

/// The panel is no longer bound to the active mirrored pane (reconnecting,
/// another pane selected, or a new generation). Nothing may be sent.
class MobileGitInactiveException implements Exception {
  const MobileGitInactiveException();
}
