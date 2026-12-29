import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_stash_service.dart';
import 'git_stash_confirmation.dart';

Future<void> showGitStashDialog(BuildContext context, GitCubit cubit) {
  final root = cubit.state.repoRoot;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _StashDialog(cubit: cubit, root: root),
  );
}

class _StashDialog extends StatefulWidget {
  const _StashDialog({required this.cubit, required this.root});

  final GitCubit cubit;
  final String root;

  @override
  State<_StashDialog> createState() => _StashDialogState();
}

class _StashDialogState extends State<_StashDialog> {
  late final _service = GitStashService(widget.cubit.service);
  late final StreamSubscription<GitState> _subscription;
  final _message = TextEditingController();
  final _listScroll = ScrollController();
  GitStashShelf? _shelf;
  GitStashProblem? _problem;
  GitStashAction? _success;
  GitStashEntry? _preview;
  List<String> _lines = const [];
  bool _include = false;
  bool _busy = true;
  bool _writing = false;
  bool _confirming = false;
  bool _invalidated = false;

  bool _sameRoot() =>
      !widget.cubit.isClosed &&
      widget.root.isNotEmpty &&
      widget.cubit.state.repoRoot == widget.root;

  bool _active() => mounted && !_invalidated && _sameRoot();

  @override
  void initState() {
    super.initState();
    _subscription = widget.cubit.stream.listen((state) {
      if (state.repoRoot != widget.root) _invalidate();
    }, onDone: _invalidate);
    unawaited(_load());
  }

  void _invalidate() {
    if (!mounted || _invalidated) return;
    setState(() {
      _invalidated = true;
      _shelf = null;
      _preview = null;
      _problem = GitStashProblem.stale;
      _busy = false;
      _writing = false;
    });
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    _message.dispose();
    _listScroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    final cubit = widget.cubit;
    final root = widget.root;
    if (refresh && _sameRoot()) await cubit.refresh();
    if (!_active()) {
      _invalidate();
      return;
    }
    GitStashShelf? next;
    try {
      next = await _service.load(root);
    } catch (_) {
      _problem ??= GitStashProblem.failed;
    }
    if (!_active()) {
      _invalidate();
      return;
    }
    if (_listScroll.hasClients && (_problem != null || _success != null)) {
      _listScroll.jumpTo(0);
    }
    setState(() {
      _shelf = next;
      _preview = null;
      _lines = const [];
      _busy = false;
      _writing = false;
    });
  }

  void _start({bool writing = false}) {
    setState(() {
      _busy = true;
      _writing = writing;
      _problem = null;
      _success = null;
    });
  }

  Future<void> _showDiff(GitStashEntry entry) async {
    if (_busy || !_active()) return;
    _start();
    try {
      final text = await _service.diff(_shelf!, entry);
      if (!_active()) return;
      _lines = const LineSplitter().convert(text);
      _preview = entry;
    } catch (_) {
      _problem = GitStashProblem.failed;
    }
    if (_problem != null && mounted && _listScroll.hasClients) {
      _listScroll.jumpTo(0);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _write(GitStashAction action, [GitStashEntry? entry]) async {
    if (_busy || !_active()) return;
    final cubit = widget.cubit;
    final root = widget.root;
    final shelf = _shelf!;
    _start(writing: true);
    bool active() =>
        _active() &&
        !cubit.state.busy &&
        cubit.state.status.branch == shelf.status.branch &&
        cubit.state.status.headOid == shelf.status.headOid;
    try {
      final plan = await _service.prepare(
        shelf,
        action,
        entry: entry,
        message: _message.text,
        includeUntracked: _include,
        active: active,
      );
      if (!mounted || !active()) throw GitStashProblem.stale;
      setState(() => _confirming = true);
      final confirmed = await confirmGitStash(context, plan);
      if (!mounted) return;
      setState(() => _confirming = false);
      if (!confirmed) {
        if (mounted) {
          setState(() {
            _busy = false;
            _writing = false;
          });
        }
        return;
      }
      await _service.execute(plan, active: active);
      if (_active()) {
        _success = action;
        if (action == GitStashAction.save) {
          _message.clear();
          _include = false;
        }
      }
    } on GitStashProblem catch (problem) {
      _problem = problem;
    } catch (_) {
      _problem = GitStashProblem.failed;
    }
    // A failed apply can have changed both the index and the working tree.
    if (!cubit.isClosed && cubit.state.repoRoot == root) await cubit.refresh();
    if (_active()) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final preview = _preview;
    return PopScope(
      canPop: !_writing,
      child: Dialog(
        insetPadding: const EdgeInsets.all(12),
        backgroundColor: colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 840,
          height: 640,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    if (preview != null)
                      TpIconButton(
                        icon: Icons.arrow_back_rounded,
                        tooltip: l.scmStashBack,
                        compact: true,
                        enabled: !_busy,
                        onTap: () => setState(() {
                          _preview = null;
                          _lines = const [];
                        }),
                      ),
                    Expanded(
                      child: Text(
                        preview == null
                            ? l.scmStashTitle
                            : stashEntryLabel(preview),
                        style: TpTextStyles.of(context).lgSemiboldSnug,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TpIconButton(
                      icon: Icons.refresh_rounded,
                      tooltip: l.scmStashRefresh,
                      compact: true,
                      enabled: !_busy && !_invalidated,
                      onTap: () {
                        _start();
                        unawaited(_load(refresh: true));
                      },
                    ),
                    TpIconButton(
                      icon: Icons.close_rounded,
                      tooltip: l.scmStashClose,
                      compact: true,
                      enabled: !_writing,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
              ),
              if (_busy && !_confirming)
                const LinearProgressIndicator(minHeight: 2)
              else
                const Divider(height: 2),
              Expanded(
                child: preview == null ? _list(context) : _diff(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final shelf = _shelf;
    final l = context.l10n;
    final problem = _problem;
    final success = _success;
    final styles = TpTextStyles.of(context);
    return CustomScrollView(
      key: const PageStorageKey('stash-list'),
      controller: _listScroll,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (problem != null)
                  Text(
                    stashProblemText(context, problem),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  )
                else if (success != null)
                  Text(switch (success) {
                    GitStashAction.save => l.scmStashSaved,
                    GitStashAction.apply => l.scmStashApplied,
                    GitStashAction.pop => l.scmStashPopped,
                    GitStashAction.drop => l.scmStashDropped,
                  }),
                if (shelf != null) ...[
                  Text(stashWorkspaceLabel(context, shelf), style: styles.md),
                  const SizedBox(height: 8),
                  TpInput(
                    controller: _message,
                    enabled: !_busy,
                    decoration: InputDecoration(hintText: l.scmStashMessage),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: _include,
                            onChanged: _busy
                                ? null
                                : (v) => setState(() => _include = v!),
                          ),
                          Flexible(
                            child: Text(
                              '${l.scmStashUntracked} (${shelf.untracked})',
                            ),
                          ),
                        ],
                      ),
                      TpButton(
                        size: TpControlSize.small,
                        onPressed: _busy
                            ? null
                            : () => _write(GitStashAction.save),
                        child: Text(l.scmStashSave),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  if (shelf.entries.isEmpty) Text(l.scmStashEmpty),
                ],
              ],
            ),
          ),
        ),
        if (shelf != null)
          SliverList.builder(
            itemCount: shelf.entries.length,
            itemBuilder: (context, index) {
              final entry = shelf.entries[index];
              return Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stashEntryLabel(entry), style: styles.mutedSm),
                    Text(entry.subject, style: styles.md),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        TpButton(
                          size: TpControlSize.small,
                          variant: TpButtonVariant.outline,
                          onPressed: _busy ? null : () => _showDiff(entry),
                          child: Text(l.scmStashDiff),
                        ),
                        for (final action in const [
                          GitStashAction.apply,
                          GitStashAction.pop,
                          GitStashAction.drop,
                        ])
                          TpButton(
                            size: TpControlSize.small,
                            variant: action == GitStashAction.drop
                                ? TpButtonVariant.destructive
                                : TpButtonVariant.outline,
                            onPressed: _busy
                                ? null
                                : () => _write(action, entry),
                            child: Text(stashActionLabel(context, action)),
                          ),
                      ],
                    ),
                    const Divider(height: 16),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _diff(BuildContext context) {
    if (_lines.isEmpty)
      return Center(child: Text(context.l10n.scmStashEmptyDiff));
    final colors = Theme.of(context).colorScheme;
    return SelectionArea(
      child: ListView.builder(
        key: ValueKey(_preview!.oid),
        padding: const EdgeInsets.all(12),
        itemCount: _lines.length,
        itemBuilder: (context, index) {
          final line = _lines[index];
          final color = line.startsWith('+')
              ? colors.tertiaryContainer
              : line.startsWith('-')
              ? colors.errorContainer
              : line.startsWith('@@') || line.startsWith('diff --git')
              ? colors.primaryContainer
              : null;
          return ColoredBox(
            color: color?.withValues(alpha: 0.5) ?? Colors.transparent,
            child: Text(
              line,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          );
        },
      ),
    );
  }
}
