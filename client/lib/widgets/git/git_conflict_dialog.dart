import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_conflict_service.dart';
import '../../services/git/git_conflict_text.dart';
import 'git_conflict_editor.dart';

Future<void> showGitConflictDialog(BuildContext context, GitCubit cubit) async {
  if (cubit.isClosed) return;
  final service = GitConflictService(cubit.service, cubit.state.repoRoot);
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ConflictDialog(cubit: cubit, service: service),
  );
}

class _ConflictDialog extends StatefulWidget {
  const _ConflictDialog({required this.cubit, required this.service});

  final GitCubit cubit;
  final GitConflictService service;

  @override
  State<_ConflictDialog> createState() => _ConflictDialogState();
}

class _ConflictDialogState extends State<_ConflictDialog> {
  final _draft = TextEditingController();
  List<String> _files = const [];
  String? _path;
  GitConflictSnapshot? _snapshot;
  GitConflictFailure? _error;
  bool _busy = false;
  bool _confirming = false;
  String? _savedPath;

  bool _active() =>
      mounted &&
      !widget.cubit.isClosed &&
      widget.cubit.state.repoRoot == widget.service.root;
  bool get _dirty => _snapshot != null && _draft.text != _snapshot!.original;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _load({String? path, String? savedPath}) async {
    setState(() {
      _busy = true;
      _savedPath = savedPath;
      _snapshot = null;
      _error = null;
      _path = path;
      if (path == null) _files = const [];
    });
    try {
      if (!_active()) throw GitConflictFailure.stale;
      if (path == null) {
        final files = await widget.service.files();
        if (!_active()) throw GitConflictFailure.stale;
        _files = files;
        _path = files.firstOrNull;
      }
      if (_path == null) return;
      final snapshot = await widget.service.load(_path!);
      if (!_active()) throw GitConflictFailure.stale;
      _draft.text = snapshot.original;
      _snapshot = snapshot;
    } catch (error) {
      _error = error is GitConflictFailure
          ? error
          : GitConflictFailure.unsupported;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _discard() async {
    if (_busy || _confirming) return false;
    if (!_dirty) return true;
    _confirming = true;
    final l = context.l10n;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.scmConflictDiscardTitle),
        actions: [
          TextButton(
            style: gitConflictButtonStyle,
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.scmConflictCancel),
          ),
          TextButton(
            style: gitConflictButtonStyle,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.scmConflictDiscard),
          ),
        ],
      ),
    );
    _confirming = false;
    return discard == true;
  }

  Future<void> _close() async {
    if (await _discard() && mounted) Navigator.pop(context);
  }

  Future<void> _select([String? path]) async {
    if (path != null && path == _path) return;
    if (await _discard() && mounted) await _load(path: path);
  }

  Future<void> _preview() async {
    final snapshot = _snapshot;
    if (snapshot == null || _busy || _confirming) return;
    final draft = _draft.text;
    final GitConflictPreview preview;
    try {
      if (!_active()) throw GitConflictFailure.stale;
      preview = snapshot.preview(draft);
    } on GitConflictFailure catch (error) {
      setState(() => _error = error);
      return;
    }
    _confirming = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _PreviewDialog(preview),
    );
    _confirming = false;
    if (!mounted || confirmed != true) return;
    if (!_active() || snapshot != _snapshot || draft != _draft.text) {
      setState(() => _error = GitConflictFailure.stale);
      return;
    }
    setState(() => _busy = true);
    GitConflictFailure? failure;
    try {
      await widget.service.save(preview, active: _active);
    } catch (error) {
      failure = error is GitConflictFailure ? error : GitConflictFailure.stale;
    } finally {
      if (_active()) {
        try {
          await widget.cubit.refresh();
        } catch (_) {
          // A refresh error cannot change the verified write outcome.
        }
      }
    }
    if (!mounted) return;
    if (failure == null) {
      await _load(savedPath: snapshot.path);
    } else {
      setState(() {
        _busy = false;
        _error = failure;
      });
    }
  }

  String _message() {
    final l = context.l10n;
    return switch (_error) {
      GitConflictFailure.stale => l.scmConflictStale,
      GitConflictFailure.savedUnverified => l.scmConflictUnverified,
      GitConflictFailure.unsupported => l.scmConflictUnsupported,
      GitConflictFailure.markers => l.scmConflictMarkers,
      GitConflictFailure.invalidText => l.scmConflictInvalid,
      null =>
        _savedPath == null
            ? l.scmConflictNone
            : '${l.scmConflictSaved}\n$_savedPath',
    };
  }

  Widget _header() {
    final l = context.l10n;
    return Row(
      children: [
        Expanded(
          child: Text(
            l.scmConflictTitle,
            style: TpTextStyles.of(context).mdSemibold,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton(
          tooltip: l.scmConflictReload,
          onPressed: _busy ? null : () => _select(),
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: l.scmConflictClose,
          onPressed: _busy ? null : _close,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }

  Widget _body() {
    final snapshot = _snapshot;
    final l = context.l10n;
    if (_busy) return const Center(child: CircularProgressIndicator());
    if (snapshot == null) {
      return Center(child: SingleChildScrollView(child: Text(_message())));
    }
    final markers = hasGitConflictMarkers(_draft.text);
    final blocked =
        _error == GitConflictFailure.savedUnverified ||
        _error == GitConflictFailure.stale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GitConflictEditor(
            key: ObjectKey(snapshot),
            controller: _draft,
            original: snapshot.original,
            base: snapshot.base,
            ours: snapshot.ours,
            theirs: snapshot.theirs,
            onEdited: () => setState(() {
              _savedPath = null;
              if (!blocked) _error = null;
            }),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 62),
                child: SingleChildScrollView(
                  child: Text(
                    _error != null || _savedPath != null
                        ? _message()
                        : markers
                        ? l.scmConflictMarkers
                        : l.scmConflictReady,
                    style: _error == null
                        ? null
                        : TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            FilledButton(
              style: gitConflictButtonStyle,
              onPressed: markers || blocked ? null : _preview,
              child: Text(l.scmConflictPreview),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _close();
    },
    child: Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox(
        width: 1000,
        height: 760,
        child: Padding(
          padding: EdgeInsets.all(context.tpSpacing.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final content = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  if (_files.isNotEmpty)
                    DropdownButton<String>(
                      isExpanded: true,
                      value: _path,
                      onChanged: _busy ? null : _select,
                      items: [
                        for (final path in _files)
                          DropdownMenuItem(
                            value: path,
                            child: Tooltip(
                              message: path,
                              child: Text(
                                path,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                    ),
                  Expanded(child: _body()),
                ],
              );
              if (constraints.maxHeight >= 360) return content;
              return SingleChildScrollView(
                child: SizedBox(height: 420, child: content),
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _PreviewDialog extends StatelessWidget {
  const _PreviewDialog(this.preview);
  final GitConflictPreview preview;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: SizedBox(
        width: 860,
        height: 620,
        child: Padding(
          padding: EdgeInsets.all(context.tpSpacing.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final content = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.scmConflictPreview,
                    style: TpTextStyles.of(context).mdSemibold,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 64),
                    child: SingleChildScrollView(
                      child: SelectableText(preview.snapshot.path),
                    ),
                  ),
                  const Divider(),
                  Expanded(child: GitConflictReadOnly(preview.text)),
                  const Divider(),
                  Text(
                    preview.text.isEmpty
                        ? l.scmConflictEmptyWarning
                        : l.scmConflictConfirmHint,
                  ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    children: [
                      TextButton(
                        style: gitConflictButtonStyle,
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(l.scmConflictCancel),
                      ),
                      FilledButton(
                        style: gitConflictButtonStyle,
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(l.scmConflictConfirm),
                      ),
                    ],
                  ),
                ],
              );
              if (constraints.maxHeight >= 360) return content;
              return SingleChildScrollView(
                child: SizedBox(height: 420, child: content),
              );
            },
          ),
        ),
      ),
    );
  }
}
