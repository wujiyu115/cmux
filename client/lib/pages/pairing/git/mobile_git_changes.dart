import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../cubits/pairing_client_cubit.dart';
import '../../../l10n/l10n_extensions.dart';
import '../mobile_layout.dart';
import 'mobile_git_client.dart';
import 'mobile_git_confirm.dart';
import 'mobile_git_diff_view.dart';
import 'mobile_git_models.dart';
import 'mobile_git_patch.dart';
import 'mobile_git_widgets.dart';

/// Source-control changes view for a mirrored pane.
///
/// Talks only through [PairingClientCubit.workbench] with the ticket issued by
/// the host's `git` response. Writes are single-flight, confirmed, never
/// retried automatically, and dropped as soon as the pane stops being current
/// (reconnect, pane switch or new connection generation). Older desktops
/// without `scmVersion` fall back to the legacy stage/unstage and whole-file
/// diff actions only.
class MobileGitChangesView extends StatefulWidget {
  const MobileGitChangesView({
    super.key,
    required this.cubit,
    required this.catalogId,
    required this.generation,
    this.onCapabilitiesChanged,
  });

  final PairingClientCubit cubit;
  final String catalogId;
  final int generation;

  /// Reports the modern ticket plus the capabilities the host advertised, so
  /// the parent can offer the graph history and line-level staging. Null for a
  /// legacy host.
  final ValueChanged<MobileGitHostCapabilities?>? onCapabilitiesChanged;

  @override
  State<MobileGitChangesView> createState() => _MobileGitChangesViewState();
}

class _MobileGitChangesViewState extends State<MobileGitChangesView> {
  final _filterController = TextEditingController();
  final _message = TextEditingController();
  late String _draftKey;
  final _selected = <String>{};
  MobileGitSnapshot? _snapshot;
  bool _loading = true;
  bool _busy = false;
  bool _stale = false;
  bool _inactive = false;
  int _epoch = 0;

  MobileGitClient get _client => MobileGitClient(
    cubit: widget.cubit,
    catalogId: widget.catalogId,
    generation: widget.generation,
  );

  bool get _active =>
      mobileGitIsCurrent(widget.cubit, widget.catalogId, widget.generation);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MobileGitChangesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.generation != widget.generation ||
        oldWidget.catalogId != widget.catalogId) {
      _load();
    }
  }

  @override
  void dispose() {
    _filterController.dispose();
    _message.dispose();
    super.dispose();
  }

  void _notify(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Refreshes the snapshot. A stale read is retried once (reads are
  /// side-effect free) to obtain a fresh ticket; a stale write is never retried.
  Future<void> _load({bool autoRefreshStale = true}) async {
    final epoch = ++_epoch;
    if (mounted) {
      setState(() {
        _loading = true;
        _stale = false;
        _inactive = false;
      });
    }
    try {
      final snapshot = await _client.status();
      if (!mounted || epoch != _epoch) return;
      final scope = snapshot.repoKey;
      final draftKey = scope == null
          ? widget.catalogId
          : '${widget.cubit.state.activeHostName}:$scope:${widget.catalogId}';
      if (_snapshot == null || _draftKey != draftKey) {
        _draftKey = draftKey;
        _message.text = MobileGitDrafts.instance.read(draftKey) ?? '';
        _selected.clear();
        _filterController.clear();
      }
      setState(() {
        _snapshot = snapshot;
        _loading = false;
        final keys = {for (final item in snapshot.items) item.key};
        _selected.removeWhere((key) => !keys.contains(key));
      });
      widget.onCapabilitiesChanged?.call(
        snapshot.isModern
            ? MobileGitHostCapabilities(
                ticket: snapshot.ticket!,
                hasGraph: snapshot.hasGraph,
                canPatch: snapshot.canPatch,
              )
            : null,
      );
    } on MobileGitStaleException {
      if (!mounted || epoch != _epoch) return;
      if (autoRefreshStale) return _load(autoRefreshStale: false);
      setState(() => _loading = false);
      if (_snapshot == null) {
        setState(() => _stale = true);
      } else {
        _notify(context.l10n.scmPStale);
      }
    } on MobileGitInactiveException {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _loading = false;
        _inactive = true;
      });
    } on Object {
      if (!mounted || epoch != _epoch) return;
      setState(() => _loading = false);
      if (_snapshot != null) _notify(context.l10n.mobileWorkbenchFailed);
    }
  }

  void _toggle(MobileGitItem item) {
    setState(() {
      if (!_selected.add(item.key)) _selected.remove(item.key);
    });
  }

  void _toggleShown(List<MobileGitItem> shown) {
    final keys = {for (final item in shown) item.key};
    final allSelected = keys.isNotEmpty && keys.every(_selected.contains);
    setState(() {
      if (allSelected) {
        _selected.removeAll(keys);
      } else {
        _selected.addAll(keys);
      }
    });
  }

  List<MobileGitItem> _selectedItems(MobileGitSnapshot snapshot) => [
    for (final item in snapshot.items)
      if (_selected.contains(item.key)) item,
  ];

  String _pathsDetail(List<String> paths) {
    const limit = 20;
    final shown = paths.take(limit).join('\n');
    if (paths.length <= limit) return shown;
    final extra = paths.length - limit;
    return '$shown\n${context.l10n.scmPAndMore} $extra';
  }

  Future<bool> _confirmAndCheck(String title, String detail) async {
    if (_busy || !mounted) return false;
    if (!_active) {
      _notify(context.l10n.mobileRefreshNeeded);
      return false;
    }
    final confirmed = await confirmMobileGit(
      context,
      title: title,
      detail: detail,
    );
    if (!confirmed || !mounted) return false;
    if (!_active) {
      _notify(context.l10n.mobileRefreshNeeded);
      return false;
    }
    return true;
  }

  /// Single-flight write through `scmWrite` with the snapshot's ticket.
  Future<void> _write({
    required String op,
    required String title,
    required String detail,
    List<String>? paths,
    String? message,
  }) async {
    final snapshot = _snapshot;
    final ticket = snapshot?.ticket;
    if (_busy || snapshot == null || !snapshot.isModern || ticket == null) {
      return;
    }
    if (!await _confirmAndCheck(title, detail)) return;
    if (!mounted || _loading || _busy || _snapshot?.ticket != ticket) return;
    final l = context.l10n;
    setState(() => _busy = true);
    try {
      final result = await _client.write(
        ticket: ticket,
        op: op,
        paths: paths,
        message: message,
      );
      if (!mounted) return;
      if (result.ok) {
        if (op == 'commit' && _message.text.trim() == message) {
          _message.clear();
          MobileGitDrafts.instance.clear(_draftKey);
        }
        setState(_selected.clear);
        await _load();
        if (mounted) _notify(l.scmPDone);
        return;
      }
      switch (result.failure!) {
        case MobileGitWriteFailure.stale:
          // Refresh for a new ticket; the failed write is not replayed.
          _notify(l.scmPStale);
          await _load();
        case MobileGitWriteFailure.conflict:
          _notify(l.scmPConflict);
        case MobileGitWriteFailure.rejected:
          _notify(l.scmPRejected);
        case MobileGitWriteFailure.unsupported:
          _notify(l.scmPUnsupported);
        case MobileGitWriteFailure.failed:
          _notify(l.mobileWorkbenchFailed);
      }
    } on MobileGitStaleException {
      if (mounted) {
        _notify(l.scmPStale);
        await _load();
      }
    } on MobileGitInactiveException {
      _notify(l.mobileRefreshNeeded);
    } on Object {
      _notify(l.mobileWorkbenchFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stageItems(
    List<MobileGitItem> items, {
    required bool stage,
  }) async {
    final paths = [for (final item in items) item.path];
    if (paths.isEmpty || paths.length > 500) {
      if (paths.length > 500) _notify(context.l10n.mobileLimited);
      return;
    }
    final l = context.l10n;
    final label = stage ? l.gitStage : l.gitUnstage;
    if (paths.length == 1) {
      await _write(
        op: stage ? 'stage' : 'unstage',
        title: l.mobileGitConfirm(label),
        detail: paths.single,
        paths: paths,
      );
      return;
    }
    await _write(
      op: stage ? 'stage' : 'unstage',
      title: stage ? l.scmPStageSelectedConfirm : l.scmPUnstageSelectedConfirm,
      detail: _pathsDetail(paths),
      paths: paths,
    );
  }

  Future<void> _commit(MobileGitSnapshot snapshot) async {
    final l = context.l10n;
    final message = _message.text.trim();
    if (message.isEmpty) {
      _notify(l.scmPCommitMessageRequired);
      return;
    }
    if (message.length > 4000) {
      _notify(l.scmPCommitTooLong);
      return;
    }
    if (snapshot.stagedCount <= 0 && snapshot.staged.isEmpty) {
      _notify(l.scmPNothingStaged);
      return;
    }
    await _write(
      op: 'commit',
      title: l.scmPCommitConfirm,
      detail:
          '$message\n\n${l.gitStagedChanges} ${snapshot.stagedCount > 0 ? snapshot.stagedCount : snapshot.staged.length}',
      message: message,
    );
  }

  Future<void> _legacyStage(MobileGitItem item) async {
    final l = context.l10n;
    final label = item.staged ? l.gitUnstage : l.gitStage;
    if (!await _confirmAndCheck(l.mobileGitConfirm(label), item.path)) return;
    setState(() => _busy = true);
    try {
      await widget.cubit.workbench(
        widget.catalogId,
        item.staged ? 'unstage' : 'stage',
        {'path': item.path},
      );
      if (mounted) await _load();
    } on Object {
      _notify(l.mobileWorkbenchFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openDiff(MobileGitItem item, MobileGitSnapshot snapshot) {
    final l = context.l10n;
    final title = _basename(item.path);
    if (snapshot.isModern) {
      final client = _client;
      // The snapshot is reloaded after a patch is applied; resolve the ticket
      // at call time so the pushed pages never keep a spent ticket.
      String liveTicket() {
        final current = _snapshot;
        if (!mounted ||
            !_active ||
            current == null ||
            current.ticket == null ||
            current.repoKey != snapshot.repoKey ||
            current.branch != snapshot.branch) {
          throw const MobileGitInactiveException();
        }
        return current.ticket!;
      }

      bool stillListed() =>
          mounted &&
          _snapshot?.repoKey == snapshot.repoKey &&
          _snapshot?.branch == snapshot.branch &&
          (_snapshot?.items.any((entry) => entry.key == item.key) ?? false);
      final patchable =
          snapshot.canPatch && !snapshot.conflicts && item.lineSelectable;
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => MobileGitDiffPage(
            title: title,
            scopeLabel: item.staged
                ? l.scmPStagedDiffScope
                : l.scmPUnstagedDiffScope,
            load: () async {
              final ticket = liveTicket();
              if (!stillListed())
                return const MobileGitDiff(diff: '', truncated: false);
              return client.diff(
                ticket: ticket,
                path: item.path,
                staged: item.staged,
              );
            },
            patch: patchable
                ? MobileGitPatchLaunch(
                    client: client,
                    ticket: liveTicket,
                    stillListed: stillListed,
                    title: title,
                    path: item.path,
                    staged: item.staged,
                  )
                : null,
            onPatched: _load,
          ),
        ),
      );
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MobileGitDiffPage(
          title: title,
          scopeLabel: l.scmPLegacyDiffScope,
          load: () => _loadLegacyDiff(item),
        ),
      ),
    );
  }

  /// Legacy host: `git.diff` is only authorized after a matching
  /// `git.changes` read on this subscription, and it is the whole file vs HEAD.
  Future<MobileGitDiff> _loadLegacyDiff(MobileGitItem item) async {
    final changes = await widget.cubit.gitChanges();
    if (!mounted || !_active) throw const MobileGitInactiveException();
    if (changes == null ||
        !changes.files.any((file) => file.path == item.path)) {
      throw StateError('Diff not authorized');
    }
    final diff = await widget.cubit.gitDiff(item.path);
    if (diff == null) throw StateError('Diff failed');
    return MobileGitDiff(diff: diff, truncated: false);
  }

  static String _basename(String path) {
    final cut = path.lastIndexOf('/');
    return cut < 0 ? path : path.substring(cut + 1);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final snapshot = _snapshot;
    if (snapshot == null) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      if (_inactive)
        return MobileGitMessage(l.mobileRefreshNeeded, onRefresh: _load);
      if (_stale) return MobileGitMessage(l.scmPStaleRead, onRefresh: _load);
      return MobileGitMessage(l.mobileWorkbenchFailed, onRefresh: _load);
    }
    if (!_active && !widget.cubit.state.reconnecting) {
      return MobileGitMessage(l.mobileRefreshNeeded, onRefresh: _load);
    }
    final offline = !_active;
    final modern = snapshot.isModern;
    if (!snapshot.isRepository) {
      return Column(
        children: [
          if (offline) MobileGitBanner(l.mobileOfflineReadOnly),
          Expanded(
            child: MobileGitMessage(l.gitNotARepository, onRefresh: _load),
          ),
        ],
      );
    }
    final filter = _filterController.text.trim().toLowerCase();
    bool matches(MobileGitItem item) =>
        filter.isEmpty || item.path.toLowerCase().contains(filter);
    final staged = snapshot.staged.where(matches).toList();
    final unstaged = snapshot.unstaged.where(matches).toList();
    final selected = _selectedItems(snapshot);
    final writesEnabled =
        modern && _active && !_loading && !_busy && !snapshot.conflicts;
    return Column(
      children: [
        if (_loading || _busy) const LinearProgressIndicator(),
        if (offline) MobileGitBanner(l.mobileOfflineReadOnly),
        if (!modern) MobileGitBanner(l.scmPLegacyNotice),
        if (snapshot.conflicts) MobileGitBanner(l.scmPConflicts),
        if (snapshot.more) MobileGitBanner(l.mobileLimited),
        MobileGitStatusHeader(snapshot: snapshot),
        if (snapshot.items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              MobileLayout.gutter,
              MobileLayout.smallGap,
              MobileLayout.gutter,
              0,
            ),
            child: TpInput(
              controller: _filterController,
              decoration: InputDecoration(
                hintText: l.mobileFindFile,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (_) => setState(_selected.clear),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: MobileLayout.smallGap),
              children: [
                if (snapshot.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(MobileLayout.sectionGap),
                    child: Center(child: Text(l.gitNoChanges)),
                  ),
                if (staged.isNotEmpty) ...[
                  _groupHeader(
                    snapshot,
                    title: l.gitStagedChanges,
                    count: snapshot.stagedCount > 0
                        ? snapshot.stagedCount
                        : snapshot.staged.length,
                    items: staged,
                    stage: false,
                    modern: modern,
                    enabled: writesEnabled,
                  ),
                  for (final item in staged)
                    _row(item, snapshot, modern, writesEnabled),
                ],
                if (unstaged.isNotEmpty) ...[
                  _groupHeader(
                    snapshot,
                    title: l.gitChanges,
                    count: snapshot.unstagedCount > 0
                        ? snapshot.unstagedCount
                        : snapshot.unstaged.length,
                    items: unstaged,
                    stage: true,
                    modern: modern,
                    enabled: writesEnabled,
                  ),
                  for (final item in unstaged)
                    _row(item, snapshot, modern, writesEnabled),
                ],
                if (modern)
                  MobileGitComposer(
                    controller: _message,
                    branch: snapshot.branch.isEmpty ? 'HEAD' : snapshot.branch,
                    upstream: snapshot.upstream,
                    conflicts: snapshot.conflicts,
                    onChanged: (value) {
                      MobileGitDrafts.instance.write(_draftKey, value);
                      setState(() {});
                    },
                    onCommit:
                        writesEnabled &&
                            snapshot.stagedCount <= snapshot.staged.length &&
                            _message.text.trim().isNotEmpty &&
                            (snapshot.stagedCount > 0 ||
                                snapshot.staged.isNotEmpty)
                        ? () => _commit(snapshot)
                        : null,
                    onPush: writesEnabled && snapshot.upstream != null
                        ? () => _write(
                            op: 'push',
                            title: l.gitPush,
                            detail:
                                '${snapshot.upstream}\n${l.scmPPushConfirmBody}',
                          )
                        : null,
                    onPull: writesEnabled && snapshot.upstream != null
                        ? () => _write(
                            op: 'pull',
                            title: l.scmPPullConfirmTitle,
                            detail: l.scmPPullConfirmBody,
                          )
                        : null,
                  ),
                const SizedBox(height: MobileLayout.sectionGap),
              ],
            ),
          ),
        ),
        if (modern && selected.isNotEmpty)
          _selectionBar(selected, writesEnabled),
      ],
    );
  }

  Widget _groupHeader(
    MobileGitSnapshot snapshot, {
    required String title,
    required int count,
    required List<MobileGitItem> items,
    required bool stage,
    required bool modern,
    required bool enabled,
  }) {
    final l = context.l10n;
    final keys = {for (final item in items) item.key};
    final allSelected = keys.isNotEmpty && keys.every(_selected.contains);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MobileLayout.gutter,
        MobileLayout.smallGap,
        MobileLayout.smallGap,
        0,
      ),
      child: Row(
        children: [
          if (modern)
            Checkbox(
              value: allSelected,
              onChanged: enabled ? (_) => _toggleShown(items) : null,
            )
          else
            const SizedBox(width: MobileLayout.smallGap),
          Expanded(
            child: Text(
              '$title $count',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          if (modern && !snapshot.more && _filterController.text.trim().isEmpty)
            IconButton(
              tooltip: stage ? l.gitStageAll : l.gitUnstageAll,
              onPressed: enabled
                  ? () => _stageItems(items, stage: stage)
                  : null,
              icon: Icon(
                stage ? Icons.playlist_add : Icons.remove_done,
                size: 22,
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(
    MobileGitItem item,
    MobileGitSnapshot snapshot,
    bool modern,
    bool enabled,
  ) {
    final l = context.l10n;
    final label = item.staged ? l.gitUnstage : l.gitStage;
    return ListTile(
      minTileHeight: MobileLayout.row,
      contentPadding: const EdgeInsets.only(
        left: MobileLayout.gutter,
        right: MobileLayout.smallGap,
      ),
      leading: modern
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  value: _selected.contains(item.key),
                  onChanged: enabled ? (_) => _toggle(item) : null,
                ),
                Text(item.badge),
              ],
            )
          : Text(item.badge),
      title: Text(item.path, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        item.staged ? l.gitStagedChanges : l.gitChanges,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _openDiff(item, snapshot),
      onLongPress: modern && enabled ? () => _toggle(item) : null,
      trailing: IconButton(
        tooltip: label,
        icon: Icon(
          item.staged ? Icons.remove_circle_outline : Icons.add_circle_outline,
        ),
        onPressed: modern
            ? (enabled ? () => _stageItems([item], stage: !item.staged) : null)
            : (_active && !_busy ? () => _legacyStage(item) : null),
      ),
    );
  }

  Widget _selectionBar(List<MobileGitItem> selected, bool enabled) {
    final l = context.l10n;
    final unstaged = [
      for (final item in selected)
        if (!item.staged) item,
    ];
    final staged = [
      for (final item in selected)
        if (item.staged) item,
    ];
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MobileLayout.gutter,
            vertical: MobileLayout.smallGap,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l.scmPSelected} ${selected.length}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, MobileLayout.touch),
                    ),
                    onPressed: () => setState(_selected.clear),
                    child: Text(l.scmPClearSelection),
                  ),
                ],
              ),
              Wrap(
                spacing: MobileLayout.smallGap,
                runSpacing: MobileLayout.smallGap,
                children: [
                  if (unstaged.isNotEmpty)
                    TpButton(
                      onPressed: enabled
                          ? () => _stageItems(unstaged, stage: true)
                          : null,
                      child: Text(l.scmPStageSelected),
                    ),
                  if (staged.isNotEmpty)
                    TpButton(
                      variant: TpButtonVariant.secondary,
                      onPressed: enabled
                          ? () => _stageItems(staged, stage: false)
                          : null,
                      child: Text(l.scmPUnstageSelected),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
