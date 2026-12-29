import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_command_runner.dart' show LocalGitCommandRunner;
import '../../services/git/git_revision_service.dart';
import 'git_conflict_dialog.dart';

Future<void> showGitRevisionDialog(
  BuildContext context,
  GitCubit cubit, {
  String? initialSha,
}) async {
  if (cubit.isClosed || cubit.state.repoRoot.isEmpty) return;
  final root = cubit.state.repoRoot;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _RevisionDialog(
      cubit: cubit,
      root: root,
      initialSha: initialSha,
      hostMounted: () => context.mounted,
    ),
  );
}

class _RevisionDialog extends StatefulWidget {
  const _RevisionDialog({
    required this.cubit,
    required this.root,
    required this.initialSha,
    required this.hostMounted,
  });

  final GitCubit cubit;
  final String root;
  final String? initialSha;
  final bool Function() hostMounted;

  @override
  State<_RevisionDialog> createState() => _RevisionDialogState();
}

class _RevisionDialogState extends State<_RevisionDialog> {
  late final GitRevisionService _service;
  late final StreamSubscription<GitState> _subscription;
  GitRevisionState? _state;
  GitRevisionCommit? _selected;
  GitRevisionPreview? _preview;
  GitRevisionError? _error;
  List<GitRevisionCommit> _commits = const [];
  String _search = '';
  bool _busy = false;
  bool _writing = false;
  bool _expired = false;
  bool _success = false;

  bool _sameRepo() =>
      !widget.cubit.isClosed && widget.cubit.state.repoRoot == widget.root;
  bool _active() => mounted && !_expired && widget.hostMounted() && _sameRepo();

  @override
  void initState() {
    super.initState();
    _service = GitRevisionService(widget.cubit.service, widget.root, _active);
    _subscription = widget.cubit.stream.listen((state) {
      if (state.repoRoot != widget.root) _expire();
    }, onDone: _expire);
    unawaited(_load(initialSha: widget.initialSha));
  }

  void _expire() {
    if (mounted && !_expired) setState(() => _expired = true);
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  GitRevisionError _failure(Object error) =>
      error is GitRevisionError ? error : GitRevisionError.failed;

  Future<void> _load({
    String? initialSha,
    GitRevisionError? failure,
    bool done = false,
  }) async {
    if (!_active()) {
      _expire();
      return;
    }
    setState(() {
      _busy = true;
      _state = null;
      _preview = null;
      _selected = null;
      _commits = const [];
      _search = '';
      _error = failure;
      _success = done;
    });
    try {
      final state = await _service.inspect();
      _state = state;
      if (state.pendingSha != null) {
        _selected = await _service.history.lookup(state.pendingSha!);
      } else if (!state.blocked) {
        if (initialSha != null) {
          try {
            _selected = await _service.history.lookup(initialSha);
          } catch (error) {
            _error = _failure(error);
          }
        }
        _commits = await _service.history.recent(state.head);
      }
    } catch (error) {
      _error = _failure(error);
    } finally {
      if (_active()) {
        setState(() => _busy = false);
      } else {
        _expire();
      }
    }
  }

  Future<void> _refresh() async {
    if (_busy || !_active()) return;
    setState(() => _busy = true);
    GitRevisionError? failure;
    try {
      await widget.cubit.refresh();
    } catch (_) {
      failure = GitRevisionError.failed;
    }
    if (mounted) await _load(failure: failure);
  }

  Future<void> _review(GitRevisionAction action) async {
    if (_busy || !_active()) return;
    final state = _state!;
    setState(() {
      _busy = true;
      _success = false;
      _error = null;
    });
    try {
      _preview = await _service.preview(
        state,
        action,
        sha: state.pending == null ? _selected?.sha : null,
      );
    } catch (error) {
      _error = _failure(error);
    } finally {
      if (_active()) {
        setState(() => _busy = false);
      } else {
        _expire();
      }
    }
  }

  Future<void> _execute() async {
    if (_busy || !_active() || _preview == null) return;
    final confirmed = _preview!;
    final cubit = widget.cubit;
    final root = widget.root;
    setState(() {
      _writing = true;
      _busy = true;
    });
    GitRevisionError? failure;
    try {
      await _service.execute(confirmed);
    } catch (error) {
      failure = _failure(error);
    } finally {
      try {
        if (!cubit.isClosed && cubit.state.repoRoot == root) {
          await cubit.refresh();
        }
      } catch (_) {
        failure ??= GitRevisionError.refresh;
      } finally {
        if (mounted) setState(() => _writing = false);
      }
    }
    if (!mounted) return;
    await _load(failure: failure, done: failure == null);
  }

  String _label(GitRevisionAction action) {
    final l = context.l10n;
    return switch (action) {
      GitRevisionAction.pick => l.scmRevisionPick,
      GitRevisionAction.revert => l.scmRevisionRevert,
      GitRevisionAction.resume => l.scmRevisionResume,
      GitRevisionAction.abort => l.scmRevisionAbort,
    };
  }

  String _message(GitRevisionError error) {
    final l = context.l10n;
    return switch (error) {
      GitRevisionError.invalid => l.scmRevisionInvalid,
      GitRevisionError.merge => l.scmRevisionMerge,
      GitRevisionError.stale => l.scmRevisionStale,
      GitRevisionError.blocked => l.scmRevisionBlocked,
      GitRevisionError.failed => l.scmRevisionFailed,
      GitRevisionError.refresh => l.scmRevisionRefreshFailed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final styles = TpTextStyles.of(context);
    final expired = !_active();
    final state = _state;
    final preview = _preview;
    return PopScope(
      canPop: !_writing,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 720,
          height: 590,
          child: Padding(
            padding: EdgeInsets.all(context.tpSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.scmRevisionTitle,
                        style: styles.lgSemiboldSnug,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!expired && preview == null)
                      _button(l.scmRevisionRefresh, _busy ? null : _refresh),
                    _button(
                      l.scmRevisionClose,
                      _writing ? null : () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: expired
                      ? Text(l.scmRevisionStale)
                      : _busy
                      ? const Center(child: CircularProgressIndicator())
                      : SingleChildScrollView(
                          key: ValueKey(preview?.action),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_error != null) _warning(_message(_error!)),
                              if (_success) Text(l.scmRevisionSuccess),
                              if (state != null) ...[
                                Text(l.scmRevisionTarget, style: styles.sm),
                                Text(widget.root),
                                Text(
                                  '${state.branch == '(detached)' ? l.scmRevisionDetached : state.branch}'
                                  ' · ${state.head.substring(0, 12)}',
                                ),
                                const Divider(),
                                if (state.pending != null)
                                  Text(
                                    '${l.scmRevisionPending} · ${_label(state.pending!)}',
                                    style: styles.lgSemiboldSnug,
                                  ),
                                if (preview != null)
                                  ..._confirmation(preview)
                                else
                                  ..._body(state),
                              ],
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _warning(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _button(
    String title,
    VoidCallback? call, {
    TpButtonVariant variant = TpButtonVariant.ghost,
  }) => TpButton(
    size: TpControlSize.small,
    onPressed: call,
    variant: variant,
    child: Text(title, overflow: TextOverflow.ellipsis),
  );

  Widget _action(GitRevisionAction action, bool enabled) => _button(
    _label(action),
    enabled ? () => _review(action) : null,
    variant: action == GitRevisionAction.abort
        ? TpButtonVariant.destructive
        : TpButtonVariant.outline,
  );

  List<Widget> _body(GitRevisionState state) {
    final l = context.l10n;
    final selected = _selected;
    final canStart = state.canStart && selected != null && !selected.merge;
    final matches = _commits.where((c) => c.matches(_search)).toList();
    return [
      if (selected != null) ...[
        Text(l.scmRevisionSelected, style: TpTextStyles.of(context).sm),
        _details(selected),
        if (selected.merge) _warning(l.scmRevisionMerge),
      ],
      if (state.blocked)
        _warning(l.scmRevisionBlocked)
      else if (state.pending != null) ...[
        if (state.conflicts) ...[
          _warning(l.scmRevisionConflicts),
          SelectableText(state.conflictPaths.join('\n')),
          if (widget.cubit.service.runner is LocalGitCommandRunner)
            Align(
              alignment: Alignment.centerLeft,
              child: _button(l.scmOpenConflicts, () async {
                if (!_active()) return;
                await showGitConflictDialog(context, widget.cubit);
                if (mounted && _active()) await _refresh();
              }),
            ),
          const SizedBox(height: 8),
        ] else if (!state.canResume)
          _warning(l.scmRevisionStage),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _action(
              GitRevisionAction.resume,
              state.canResume && selected?.merge == false,
            ),
            _action(
              GitRevisionAction.abort,
              state.canAbort && selected?.merge == false,
            ),
          ],
        ),
      ] else ...[
        if (!state.clean) _warning(l.scmRevisionDirty),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _action(GitRevisionAction.pick, canStart),
            _action(GitRevisionAction.revert, canStart),
          ],
        ),
        const SizedBox(height: 12),
        Text(l.scmRevisionRecent),
        const SizedBox(height: 6),
        TpInput(
          initialValue: _search,
          decoration: InputDecoration(hintText: l.scmRevisionSearch),
          onChanged: (text) => setState(() => _search = text),
        ),
        if (matches.isEmpty)
          Text(l.scmRevisionEmpty)
        else
          SizedBox(
            height: 280,
            child: ListView.builder(
              primary: false,
              itemCount: matches.length,
              itemBuilder: (context, i) {
                final item = matches[i];
                return ListTile(
                  key: ValueKey(item.sha),
                  selectedTileColor: Theme.of(context)
                      .colorScheme
                      .secondaryContainer,
                  dense: true,
                  selected: item.sha == selected?.sha,
                  title: Text(
                    item.subject,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${item.shortSha} · ${item.author} · ${item.date} · ${item.branches}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => setState(() {
                    _selected = item;
                    _error = null;
                    _success = false;
                  }),
                );
              },
            ),
          ),
      ],
    ];
  }

  Widget _details(GitRevisionCommit item) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: SelectableText(
      '${item.subject}\n${item.sha}\n${item.author} · ${item.date}',
    ),
  );

  List<Widget> _confirmation(GitRevisionPreview preview) {
    final l = context.l10n;
    final action = preview.action;
    final effect = switch (action) {
      GitRevisionAction.pick => l.scmRevisionPickEffect,
      GitRevisionAction.revert => l.scmRevisionRevertEffect,
      GitRevisionAction.resume => l.scmRevisionResumeEffect,
      GitRevisionAction.abort => l.scmRevisionAbortEffect,
    };
    return [
      Text(_label(action), style: TpTextStyles.of(context).lgSemiboldSnug),
      _details(preview.commit),
      if (action == GitRevisionAction.abort) _warning(effect) else Text(effect),
      const Divider(),
      Text(l.scmRevisionImpact),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText(
          preview.stat.isEmpty ? l.scmRevisionNoDiff : preview.stat,
          style: const TextStyle(fontFamily: 'monospace'),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 6,
        children: [
          _button(l.scmRevisionBack, () => setState(() => _preview = null)),
          _button(
            l.scmRevisionConfirm,
            _execute,
            variant: action == GitRevisionAction.abort
                ? TpButtonVariant.destructive
                : TpButtonVariant.primary,
          ),
        ],
      ),
    ];
  }
}
