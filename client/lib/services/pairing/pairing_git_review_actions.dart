part of 'pairing_git_actions.dart';

/// The client can identify a displayed patch and a set of line numbers only.
/// In particular no patch bytes, filenames or direction are accepted on write.
extension PairingGitReviewActions on PairingGitActions {
  bool _live(PairingScmTicket ticket) =>
      valid() &&
      identical(tickets.find(ticket.id), ticket) &&
      ticket.paneId == jsonEncode([targetId, paneId]);

  Future<Map<String, Object?>> _openPatch(
    PairingScmTicket ticket,
    Map<String, Object?> params,
  ) async {
    final service = _review?.patches;
    if (service == null) return _writeUnsupported;
    final path = params['path'];
    final staged = params['staged'];
    if (path is! String ||
        staged is! bool ||
        !PairingGitActions._advertised(ticket, path, staged))
      return _writeStale;
    if (ticket.untrackedPaths.contains(path)) return _writeUnsupported;
    final root = ticket.root;
    final id = ticket.startPreview();
    try {
      final change = GitFileChange(
        path: path,
        staged: staged,
        kind: GitChangeKind.modified,
      );
      final snapshot = await service.load(root, change);
      if (!_live(ticket)) return _writeStale;
      if (!snapshot.patch.supported ||
          snapshot.diff.length > scmMaxDiffChars ||
          snapshot.patch.selectableIds.length > 5000)
        return _writeUnsupported;
      final status = snapshot.status;
      final fingerprint = await _fingerprint(root, status, [
        ...status.staged,
        ...status.unstaged,
      ]);
      if (!_live(ticket) ||
          fingerprint != ticket.fingerprint ||
          !ticket.finishPreview(id, snapshot))
        return _writeStale;
      return {'diff': snapshot.diff, 'patchId': id};
    } on GitPatchStaleException {
      return _writeStale;
    } on FormatException {
      return _writeUnsupported;
    } on Object {
      return _writeFailed;
    }
  }

  Future<Map<String, Object?>> applyPatch(
    Map<String, Object?> params,
    String root,
  ) async {
    final service = _review?.patches;
    if (service == null) return _writeUnsupported;
    final token = params['ticket'];
    final id = params['patchId'];
    if (token is! String || id is! String) return _writeStale;
    final ticket = tickets.find(token);
    if (ticket == null || ticket.root != root || !_live(ticket))
      return _writeStale;
    final snapshot = ticket.preview(id);
    if (snapshot == null) return _writeStale;
    final raw = params['lines'];
    if (raw is! List ||
        raw.isEmpty ||
        raw.length > 5000 ||
        params.keys.any(
          (k) => !const {
            'sub',
            'action',
            'ticket',
            'patchId',
            'lines',
          }.contains(k),
        )) {
      return _writeRejected;
    }
    final allowed = snapshot.patch.selectableIds;
    final selected = <int>{};
    for (final line in raw) {
      if (line is! int || !allowed.contains(line) || !selected.add(line))
        return _writeRejected;
    }
    try {
      // GitPatchService owns the same lock as the desktop panel. Re-entering
      // it here would deadlock. Consume the ticket immediately before apply.
      await service.apply(
        snapshot,
        selected,
        active: () => _live(ticket) && identical(ticket.preview(id), snapshot),
        beforeWrite: tickets.invalidateAll,
      );
      return _writeOk;
    } on GitPatchStaleException {
      return _writeStale;
    } on FormatException {
      return _writeRejected;
    } on Object {
      return _writeFailed;
    }
  }

  Future<Map<String, Object?>> _historyPage(
    PairingScmTicket ticket,
    int skip,
  ) async {
    final root = ticket.root;
    final review = _review;
    const limit = scmHistoryPageSize + 1;
    final rows = review == null
        ? [
            for (final commit in await backend.history(
              root,
              skip: skip,
              limit: limit,
            ))
              GitReviewGraphCommit(commit: commit),
          ]
        : await review.historyGraph(root, skip: skip, limit: limit);
    if (!_live(ticket)) return _stale;
    if (review != null &&
        (await backend.headRevision(root) != ticket.historyHead ||
            !_live(ticket)))
      return _stale;
    if (skip == 0) {
      ticket.advertisedCommits.clear();
      ticket.openCommit = null;
      ticket.commitPaths = const {};
    }
    final page = rows.take(scmHistoryPageSize);
    ticket.advertisedCommits.addAll(page.map((row) => row.sha));
    return {
      'items': [
        for (final row in page)
          {
            'sha': row.sha,
            'subject': row.commit.subject,
            'author': row.commit.author,
            'date': row.commit.date.toUtc().toIso8601String(),
            if (review != null) ...{
              'parents': row.parents,
              'refs': [
                for (final ref in row.refs)
                  {'name': ref.name, 'kind': ref.kind.name},
              ],
            },
          },
      ],
      'more':
          skip + scmHistoryPageSize <= scmMaxHistorySkip &&
          rows.length > scmHistoryPageSize,
    };
  }
}
