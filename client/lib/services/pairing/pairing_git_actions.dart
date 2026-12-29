import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../models/git_status.dart';
import '../git/git_patch_service.dart';
import '../git/git_review_service.dart' show GitReviewGraphCommit;
import 'pairing_git_actions_backend.dart';
import 'pairing_git_actions_tickets.dart';

part 'pairing_git_review_actions.dart';

/// Version advertised as `scmVersion` on the `git` action. The phone only
/// enables the `scm*` actions when it sees this, so older hosts keep working.
const int pairingScmVersion = 1;

/// Longest diff the phone is sent; the payload says when it was cut.
const int scmMaxDiffChars = 120000;

/// Most paths one `stage`/`unstage` call may carry.
const int scmMaxPaths = 500;

/// Longest commit message accepted from the phone.
const int scmMaxCommitMessage = 4000;

/// Commits returned per `scmHistory` page.
const int scmHistoryPageSize = 20;

/// Highest `skip` a page request may ask for.
const int scmMaxHistorySkip = 2000;

/// Most files listed for one commit.
const int scmMaxCommitFiles = 500;

/// Full commit id: SHA-1 (40) or SHA-256 (64) repositories. Anything shorter,
/// longer or non-hex is refused before it reaches git, so a revision can never
/// be an option, a range or a ref name.
final RegExp _commitShaPattern = RegExp(r'^(?:[0-9a-f]{40}|[0-9a-f]{64})$');

const Map<String, Object?> _stale = {'error': 'stale'};
const Map<String, Object?> _writeStale = {'ok': false, 'error': 'stale'};
const Map<String, Object?> _writeRejected = {'ok': false, 'error': 'rejected'};
const Map<String, Object?> _writeConflict = {'ok': false, 'error': 'conflict'};
const Map<String, Object?> _writeUnsupported = {
  'ok': false,
  'error': 'unsupported',
};
const Map<String, Object?> _writeFailed = {'ok': false, 'error': 'failed'};
const Map<String, Object?> _writeOk = {'ok': true};

/// One path the phone was shown, in one area.
class PairingScmItem {
  const PairingScmItem({
    required this.path,
    required this.badge,
    required this.staged,
    required this.untracked,
  });

  final String path;
  final String badge;
  final bool staged;
  final bool untracked;

  Map<String, Object?> toJson() => {
    'path': path,
    'badge': badge,
    'staged': staged,
  };
}

/// Source-control actions of the paired host for one subscribed pane.
///
/// Every argument the phone sends is untrusted: it names no repository, no
/// command and no directory. It presents a [ticket] this class minted for the
/// subscribed pane's work tree, plus paths and revisions that ticket already
/// advertised. Anything else is refused — see [write] and [read].
class PairingGitActions {
  PairingGitActions({
    required this.backend,
    required this.tickets,
    required this.paneId,
    required this.valid,
    this.targetId = 'local',
  });

  final String targetId;
  final PairingGitBackend backend;
  final PairingScmTicketStore tickets;

  PairingGitReviewBackend? get _review => switch (backend) {
    final PairingGitReviewBackend review => review,
    _ => null,
  };

  /// Pane this call belongs to; a ticket minted for another pane is refused.
  final String paneId;

  /// True while the subscription still points at the same pane, runtime target
  /// and directory. Re-checked around every wait.
  final bool Function() valid;

  /// Result of the `git` action: the legacy fields plus the `scmVersion`
  /// handshake, a fresh ticket and the counters the phone needs.
  Future<Map<String, Object?>> snapshot(String root) async {
    final status = await backend.status(root);
    if (!valid()) throw StateError('Inactive pane');
    final staged = status.staged;
    final unstaged = status.unstaged;
    final all = [...staged, ...unstaged];
    final conflicts = _hasConflicts(status);
    final shown = all.take(scmMaxPaths).toList();
    final fingerprint = await _fingerprint(root, status, all);
    if (!valid()) throw StateError('Inactive pane');
    final ticket = tickets.issue(
      root: root,
      paneId: jsonEncode([targetId, paneId]),
      fingerprint: fingerprint ?? _unverifiableToken(),
      historyHead: status.headOid ?? '',
      stagedPaths: {
        for (final c in shown)
          if (c.staged) c.path,
      },
      unstagedPaths: {
        for (final c in shown)
          if (!c.staged) c.path,
      },
      untrackedPaths: {
        for (final c in shown)
          if (c.kind == GitChangeKind.untracked) c.path,
      },
    );
    return {
      'repo': status.isRepository,
      'branch': status.branch,
      'ahead': status.ahead,
      'behind': status.behind,
      'more': all.length > scmMaxPaths,
      'scmVersion': pairingScmVersion,
      'canPatch': !conflicts && fingerprint != null && _review?.patches != null,
      'hasGraph': _review != null,
      'repoKey': sha256
          .convert(utf8.encode(jsonEncode([targetId, root, status.branch])))
          .toString(),
      'ticket': ticket,
      'upstream': status.upstream,
      'conflicts': conflicts,
      'stagedCount': staged.length,
      'unstagedCount': unstaged.length,
      'items': [
        for (final change in shown)
          PairingScmItem(
            path: change.path,
            badge: change.badge,
            staged: change.staged,
            untracked: change.kind == GitChangeKind.untracked,
          ).toJson(),
      ],
    };
  }

  /// Read-only `scm*` actions. Every failure to authorize the request answers
  /// `{'error': 'stale'}` so the phone re-reads `git` instead of retrying.
  Future<Map<String, Object?>> read(
    String action,
    Map<String, Object?> params,
    String root,
  ) async {
    if (!valid()) return _stale;
    final rawTicket = params['ticket'];
    final ticket = rawTicket is String ? tickets.find(rawTicket) : null;
    if (ticket == null ||
        ticket.root != root ||
        ticket.paneId != jsonEncode([targetId, paneId])) {
      return _stale;
    }
    switch (action) {
      case 'scmPatch':
        return _openPatch(ticket, params);
      case 'scmDiff':
        final path = params['path'];
        final staged = params['staged'];
        if (path is! String || staged is! bool) return _stale;
        if (!_advertised(ticket, path, staged)) return _stale;
        final current = await backend.status(root);
        final expected = await _fingerprint(root, current, [
          ...current.staged,
          ...current.unstaged,
        ]);
        if (!valid() ||
            expected != ticket.fingerprint ||
            tickets.find(ticket.id) == null)
          return _stale;
        final untracked = !staged && ticket.untrackedPaths.contains(path);
        final diff = await backend.diffFile(
          root,
          path: path,
          staged: staged,
          untracked: untracked,
        );
        if (!valid()) return _stale;
        return _diffPayload(diff);
      case 'scmHistory':
        final skip = params['skip'] ?? 0;
        if (skip is! int || skip < 0 || skip > scmMaxHistorySkip) {
          return _stale;
        }
        return _historyPage(ticket, skip);
      case 'scmCommitFiles':
        final sha = params['sha'];
        if (sha is! String ||
            !_commitShaPattern.hasMatch(sha) ||
            !ticket.advertisedCommits.contains(sha))
          return _stale;
        final changes = await backend.commitFiles(root, revision: sha);
        if (!valid()) return _stale;
        ticket.openCommit = sha;
        ticket.commitPaths = changes
            .take(scmMaxCommitFiles)
            .map((c) => c.path)
            .toSet();
        return {
          'items': [
            for (final change in changes.take(scmMaxCommitFiles))
              {'path': change.path, 'badge': change.badge},
          ],
          'more': changes.length > scmMaxCommitFiles,
        };
      case 'scmCommitDiff':
        final sha = params['sha'];
        final path = params['path'];
        if (sha is! String || !_commitShaPattern.hasMatch(sha)) return _stale;
        if (path is! String || path.isEmpty) return _stale;
        if (ticket.openCommit != sha ||
            !ticket.advertisedCommits.contains(sha) ||
            !ticket.commitPaths.contains(path))
          return _stale;
        final diff = await backend.commitDiff(root, revision: sha, path: path);
        if (!valid()) return _stale;
        return _diffPayload(diff);
      default:
        return _stale;
    }
  }

  /// `scmWrite`: the only action that changes the repository.
  ///
  /// A ticket is single-use: it is validated against the live repository inside
  /// the write lock, then every ticket of the subscription is dropped, so a
  /// replayed or superseded request can only ever answer `stale`.
  Future<Map<String, Object?>> write(
    Map<String, Object?> params,
    String root,
  ) async {
    final op = params['op'];
    if (op is! String) return _writeRejected;
    if (op != 'stage' &&
        op != 'unstage' &&
        op != 'commit' &&
        op != 'push' &&
        op != 'pull') {
      return _writeUnsupported;
    }
    if (!valid()) return _writeStale;
    final ticketId = params['ticket'];
    final ticket = ticketId is String ? tickets.find(ticketId) : null;
    if (ticket == null ||
        ticket.root != root ||
        ticket.paneId != jsonEncode([targetId, paneId])) {
      return _writeStale;
    }

    // Argument shape first: nothing reaches git before this passes.
    final rawPaths = params['paths'];
    final rawMessage = params['message'];
    final List<String> paths;
    if (op == 'stage' || op == 'unstage') {
      if (rawPaths is! List || rawPaths.isEmpty) return _writeRejected;
      if (rawPaths.length > scmMaxPaths) return _writeRejected;
      final area = op == 'stage' ? ticket.unstagedPaths : ticket.stagedPaths;
      final seen = <String>{};
      paths = [];
      for (final raw in rawPaths) {
        if (raw is! String ||
            raw.isEmpty ||
            raw.length > 4096 ||
            raw.contains('\u0000')) {
          return _writeRejected;
        }
        // Only a path this ticket advertised in that area may be written;
        // anything else rejects the whole request rather than applying part.
        if (!area.contains(raw)) return _writeRejected;
        if (seen.add(raw)) paths.add(':(literal)$raw');
      }
      if (paths.isEmpty) return _writeRejected;
    } else {
      if (rawPaths != null) return _writeRejected;
      paths = const [];
    }
    String? message;
    if (op == 'commit') {
      if (rawMessage is! String) return _writeRejected;
      final trimmed = rawMessage.trim();
      if (trimmed.isEmpty ||
          trimmed.length > scmMaxCommitMessage ||
          trimmed.contains('\u0000')) {
        return _writeRejected;
      }
      message = trimmed;
    } else if (rawMessage != null) {
      return _writeRejected;
    }
    if (!valid()) return _writeStale;

    try {
      return await backend.withWriteLock(root, () async {
        if (!valid()) return _writeStale;
        // Replay check inside the lock: the store drops tickets on any write.
        if (tickets.find(ticket.id) == null) return _writeStale;
        final status = await backend.status(root);
        if (!valid()) return _writeStale;
        final fingerprint = await _fingerprint(root, status, [
          ...status.staged,
          ...status.unstaged,
        ]);
        if (fingerprint == null || fingerprint != ticket.fingerprint) {
          // The repository moved on since this list was rendered.
          return _writeStale;
        }
        if (_hasConflicts(status)) return _writeConflict;
        final state = op == 'stage' || op == 'unstage'
            ? null
            : await backend.operationState(root);
        if (!valid() || tickets.find(ticket.id) == null) return _writeStale;

        switch (op) {
          case 'stage':
          case 'unstage':
            tickets.invalidateAll();
            if (op == 'stage') {
              await backend.stage(root, paths);
            } else {
              final sources = {
                for (final c in status.staged)
                  if (c.kind == GitChangeKind.renamed &&
                      c.originalPath != null &&
                      paths.contains(':(literal)${c.path}'))
                    ':(literal)${c.originalPath}',
              };
              await backend.unstage(root, {...paths, ...sources}.toList());
            }
            return _writeOk;
          case 'commit':
            if (status.staged.length != ticket.stagedPaths.length)
              return _writeRejected;
            if (state != null) return _writeRejected;
            // Commit publishes exactly the staged index the phone reviewed;
            // the fingerprint above proves both sides and HEAD are unchanged.
            if (status.staged.isEmpty) return _writeRejected;
            tickets.invalidateAll();
            await backend.commit(root, message!);
            return _writeOk;
          case 'push':
          case 'pull':
            if (state != null) return _writeRejected;
            if (status.branch == null || status.upstream == null) {
              return _writeRejected;
            }
            tickets.invalidateAll();
            if (op == 'push') {
              await backend.push(root);
            } else {
              await backend.pull(root);
            }
            return _writeOk;
        }
        return _writeUnsupported;
      });
    } on Object {
      return _writeFailed;
    }
  }

  /// Drops every live ticket of this subscription. The legacy `stage`/`unstage`
  /// actions call this after writing, for the same single-use reason.
  void invalidateTickets() => tickets.invalidateAll();

  /// Digest of everything the phone was shown, or null when HEAD or the staged
  /// index could not be read (in which case the ticket can never be validated).
  static String _unverifiableToken() {
    // A fresh token per snapshot: two "unreadable" snapshots never match.
    return 'unverifiable:${DateTime.now().microsecondsSinceEpoch}:'
        '${identityHashCode(Object())}';
  }

  Future<String?> _fingerprint(
    String root,
    GitRepoStatus status,
    List<GitFileChange> items,
  ) async {
    final String head;
    final String digest;
    try {
      head = await backend.headRevision(root);
      digest = await backend.stagedDigest(root);
    } on Object {
      return null;
    }
    final buffer = StringBuffer()
      ..writeln(jsonEncode([status.headOid, status.indexEntries]))
      ..writeln(head)
      ..writeln(digest)
      ..writeln(status.branch ?? '')
      ..writeln(status.upstream ?? '')
      ..writeln('${status.ahead}:${status.behind}')
      ..writeln(_hasConflicts(status) ? 'conflicted' : 'clean');
    for (final item in items) {
      buffer.writeln(
        jsonEncode([item.staged, item.kind.name, item.path, item.originalPath]),
      );
    }
    return sha256.convert(utf8.encode(buffer.toString())).toString();
  }

  static bool _hasConflicts(GitRepoStatus status) => status.hasConflicts;

  static bool _advertised(PairingScmTicket ticket, String path, bool staged) =>
      staged
      ? ticket.stagedPaths.contains(path)
      : ticket.unstagedPaths.contains(path);

  static Map<String, Object?> _diffPayload(String diff) {
    if (diff.length <= scmMaxDiffChars) {
      return {'diff': diff, 'truncated': false};
    }
    return {'diff': diff.substring(0, scmMaxDiffChars), 'truncated': true};
  }
}
