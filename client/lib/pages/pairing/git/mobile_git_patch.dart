import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../l10n/l10n_extensions.dart';
import '../../../services/git/git_patch.dart';
import '../../../theme/app_fonts.dart';
import '../../../theme/app_typography_scale.dart';
import '../mobile_layout.dart';
import 'mobile_git_client.dart';
import 'mobile_git_confirm.dart';
import 'mobile_git_models.dart';
import 'mobile_git_patch_rows.dart';
import 'mobile_git_widgets.dart';

/// Host-side cap on the number of line ids one `scmApplyPatch` may carry.
const int mobileGitMaxPatchLines = 5000;

/// Entry point for staging lines of one file scope. [ticket] is resolved on
/// every call because an apply can move the host's ticket on: the parent
/// snapshot is refreshed before the page re-reads its patch.
class MobileGitPatchLaunch {
  const MobileGitPatchLaunch({
    required this.client,
    required this.ticket,
    this.stillListed,
    required this.title,
    required this.path,
    required this.staged,
  });

  final MobileGitClient client;
  final String Function() ticket;
  final bool Function()? stillListed;
  final String title;
  final String path;

  /// True when the diff is the staged scope (HEAD → index), so applying the
  /// selection unstages those lines; false stages worktree lines.
  final bool staged;
}

/// Line- and hunk-level staging for one file.
///
/// Reads the raw single-file diff with `scmPatch`, parses it with the desktop
/// [GitPatch] model, previews the rebuilt patch locally and only writes through
/// `scmApplyPatch` after an explicit confirmation. Nothing is retried
/// automatically: a stale answer or ticket reloads the diff and clears the
/// selection so the user decides again.
class MobileGitPatchPage extends StatefulWidget {
  const MobileGitPatchPage({super.key, required this.launch, this.onPatched});

  final MobileGitPatchLaunch launch;

  /// Awaited after a successful or expired apply so the parent can reload the
  /// diff and the snapshot (which may hand out a fresh ticket) before this page
  /// re-reads its patch.
  final Future<void> Function()? onPatched;

  @override
  State<MobileGitPatchPage> createState() => _MobileGitPatchPageState();
}

class _MobileGitPatchPageState extends State<MobileGitPatchPage> {
  final _selected = <int>{};
  GitPatch? _patch;
  String? _patchId;
  List<Object> _entries = const [];
  MobileGitWriteFailure? _failure;
  bool _loading = true;
  bool _busy = false;
  bool _stale = false;
  bool _inactive = false;
  int _epoch = 0;

  bool get _active => mobileGitIsCurrent(
    widget.launch.client.cubit,
    widget.launch.client.catalogId,
    widget.launch.client.generation,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _notify(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  static List<Object> _flatten(GitPatch patch) => [
    for (final hunk in patch.hunks) ...[hunk, ...hunk.lines],
  ];

  Future<void> _load({bool retryStale = true}) async {
    final epoch = ++_epoch;
    setState(() {
      _loading = true;
      _patchId = null;
      _selected.clear();
      _stale = false;
      _failure = null;
      _inactive = false;
    });
    try {
      final patch = await widget.launch.client.patch(
        ticket: widget.launch.ticket(),
        path: widget.launch.path,
        staged: widget.launch.staged,
      );
      if (!mounted || epoch != _epoch) return;
      final parsed = GitPatch.parse(patch.diff);
      setState(() {
        _patch = parsed;
        _patchId = patch.patchId;
        _entries = _flatten(parsed);
        _selected.clear();
        _loading = false;
      });
    } on MobileGitStaleException {
      if (!mounted || epoch != _epoch) return;
      if (retryStale) {
        // Reads are side-effect free: refresh the parent for a fresh ticket and
        // re-read the patch once. Writes are never replayed this way.
        await widget.onPatched?.call();
        if (!mounted) return;
        return _load(retryStale: false);
      }
      setState(() {
        _loading = false;
        _stale = true;
      });
    } on MobileGitPatchException catch (error) {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _loading = false;
        _failure = error.failure;
      });
    } on MobileGitInactiveException {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _loading = false;
        _inactive = true;
      });
    } on Object {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _loading = false;
        _failure = MobileGitWriteFailure.failed;
      });
    }
  }

  bool get _editable =>
      _active &&
      !_loading &&
      !_busy &&
      _patch != null &&
      _patchId != null &&
      _patch!.supported;

  void _toggleLine(int id) => setState(() {
    if (!_selected.add(id)) _selected.remove(id);
  });

  void _toggleHunk(GitPatchHunk hunk) {
    final ids = {
      for (final line in hunk.lines)
        if (line.selectable) line.id,
    };
    if (ids.isEmpty) return;
    setState(() {
      if (ids.every(_selected.contains)) {
        _selected.removeAll(ids);
      } else {
        _selected.addAll(ids);
      }
    });
  }

  Future<void> _preview() async {
    final patch = _patch;
    if (patch == null || _selected.isEmpty) return;
    final l = context.l10n;
    final String text;
    try {
      text = patch.build(_selected, unstage: widget.launch.staged);
    } on FormatException {
      _notify(l.scmPhonePreviewFailed);
      return;
    }
    if (!mounted) return;
    await showTpDialog<void>(
      context: context,
      builder: (context) {
        final style = appMonoTextStyle(
          context,
          fontSize: context.appTypography.bodySmall,
        );
        return TpDialog(
          maxWidth: 640,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TpDialogHeader(title: l.scmPhonePreviewTitle),
              Flexible(
                child: SingleChildScrollView(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Text(text, style: style),
                  ),
                ),
              ),
              const SizedBox(height: MobileLayout.inset),
              Align(
                alignment: Alignment.centerRight,
                child: TpButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(l.close),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _apply() async {
    final l = context.l10n;
    final patch = _patch;
    final patchId = _patchId;
    if (_busy || patch == null || patchId == null || !patch.supported) return;
    if (!_active) {
      _notify(l.mobileRefreshNeeded);
      return;
    }
    final lines = _selected.toList()..sort();
    if (lines.isEmpty) {
      _notify(l.scmPhoneNoLines);
      return;
    }
    if (lines.length > mobileGitMaxPatchLines) {
      _notify(l.scmPhoneTooManyLines);
      return;
    }
    try {
      patch.build(lines.toSet(), unstage: widget.launch.staged);
    } on FormatException {
      _notify(l.scmPhonePreviewFailed);
      return;
    }
    final stage = !widget.launch.staged;
    final confirmed = await confirmMobileGit(
      context,
      title: stage
          ? l.scmPhoneConfirmStageLines
          : l.scmPhoneConfirmUnstageLines,
      detail:
          '${widget.launch.path}\n${l.scmPhoneSelectedLines} ${lines.length}',
    );
    if (!confirmed || !mounted || _busy) return;
    if (!_active) {
      _notify(l.mobileRefreshNeeded);
      return;
    }
    // A newer patch invalidated this selection while the dialog was open.
    if (_patchId != patchId) {
      _notify(l.scmPhonePatchStale);
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await widget.launch.client.applyPatch(
        ticket: widget.launch.ticket(),
        patchId: patchId,
        lines: lines,
      );
      if (!mounted) return;
      if (result.ok) {
        _notify(l.scmPhonePatchApplied);
        await _refreshAfterWrite();
        return;
      }
      switch (result.failure!) {
        case MobileGitWriteFailure.stale:
          _notify(l.scmPhonePatchStale);
          await _refreshAfterWrite();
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
        _notify(l.scmPhonePatchStale);
        await _refreshAfterWrite();
      }
    } on MobileGitInactiveException {
      _notify(l.mobileRefreshNeeded);
    } on Object {
      _notify(l.mobileWorkbenchFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Reloads the parent (diff + snapshot) and then re-reads the patch so the
  /// page holds the host's current `patchId`; the old selection is dropped.
  Future<void> _refreshAfterWrite() async {
    await widget.onPatched?.call();
    if (!mounted) return;
    if (widget.launch.stillListed?.call() == false) {
      if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
      return;
    }
    await _load(retryStale: false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final launch = widget.launch;
    final body = _body(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(launch.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: l.gitRefresh,
            icon: const Icon(Icons.refresh),
            onPressed: _loading || _busy ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_loading || _busy) const LinearProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MobileLayout.gutter,
                    MobileLayout.smallGap,
                    MobileLayout.gutter,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        launch.staged
                            ? l.scmPStagedDiffScope
                            : l.scmPUnstagedDiffScope,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        launch.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (_patch?.supported == false)
                  MobileGitBanner(l.scmPhonePatchUnsupported),
                Expanded(child: body),
                if (_patch?.supported == true) _selectionBar(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final l = context.l10n;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_inactive) return MobileGitMessage(l.mobileRefreshNeeded);
    if (_stale) return MobileGitMessage(l.scmPStaleRead, onRefresh: _load);
    if (_failure != null) {
      return MobileGitMessage(_failureText(l, _failure!), onRefresh: _load);
    }
    final patch = _patch;
    if (patch == null || patch.hunks.isEmpty) {
      return MobileGitMessage(l.scmPhonePatchEmpty, onRefresh: _load);
    }
    if (!patch.supported) return const SizedBox.shrink();
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: MobileLayout.smallGap),
      itemCount: _entries.length,
      itemBuilder: (context, index) {
        final entry = _entries[index];
        if (entry is GitPatchHunk) return _hunkRow(entry);
        return _lineRow(entry as GitPatchLine);
      },
    );
  }

  String _failureText(AppLocalizations l, MobileGitWriteFailure failure) =>
      switch (failure) {
        MobileGitWriteFailure.stale => l.scmPStaleRead,
        MobileGitWriteFailure.conflict => l.scmPConflict,
        MobileGitWriteFailure.rejected => l.scmPRejected,
        MobileGitWriteFailure.unsupported => l.scmPUnsupported,
        MobileGitWriteFailure.failed => l.mobileWorkbenchFailed,
      };

  Widget _hunkRow(GitPatchHunk hunk) {
    final ids = {
      for (final line in hunk.lines)
        if (line.selectable) line.id,
    };
    return MobileGitPatchHunkRow(
      hunk: hunk,
      selected: ids.isNotEmpty && ids.every(_selected.contains),
      enabled: _editable,
      onToggle: () => _toggleHunk(hunk),
    );
  }

  Widget _lineRow(GitPatchLine line) => MobileGitPatchLineRow(
    line: line,
    selected: line.selectable && _selected.contains(line.id),
    enabled: _editable,
    onToggle: () => _toggleLine(line.id),
  );

  Widget _selectionBar(BuildContext context) {
    final l = context.l10n;
    final stage = !widget.launch.staged;
    final count = _selected.length;
    final hasSelection = count > 0 && count <= mobileGitMaxPatchLines;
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
                      '${l.scmPhoneSelectedLines} $count',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, MobileLayout.touch),
                    ),
                    onPressed: count == 0 || _busy
                        ? null
                        : () => setState(_selected.clear),
                    child: Text(l.scmPClearSelection),
                  ),
                ],
              ),
              Wrap(
                spacing: MobileLayout.smallGap,
                runSpacing: MobileLayout.smallGap,
                children: [
                  TpButton(
                    variant: TpButtonVariant.secondary,
                    onPressed: _editable && hasSelection && !_busy
                        ? _preview
                        : null,
                    child: Text(l.scmPhonePreview),
                  ),
                  TpButton(
                    onPressed: _editable && hasSelection && !_busy
                        ? _apply
                        : null,
                    child: Text(
                      stage ? l.scmPhoneStageLines : l.scmPhoneUnstageLines,
                    ),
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
