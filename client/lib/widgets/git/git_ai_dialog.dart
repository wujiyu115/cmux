// Desktop "AI commit message" dialog.
//
// Flow (nothing is sent to a model until the user presses Generate):
//   preparing → preview → generating → result
// The preview shows the exact text handed to the local Pi CLI (system prompt +
// prompt body, plus which files were dropped by the sensitive-file filter), so
// the user confirms what leaves the machine.
//
// The generated message is editable and only written into the commit draft on
// an explicit "Apply" press. Applying never commits, and never silently
// replaces a draft the user edited in the meantime.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_ai_service.dart';

/// Opens the AI commit-message dialog for [cubit]'s repository.
///
/// Only call this for a local repository with staged changes.
Future<void> showGitAiDialog(BuildContext context, GitCubit cubit) {
  return showDialog<void>(
    context: context,
    builder: (_) => GitAiDialog(cubit: cubit),
  );
}

/// Public so widget tests can mount it without going through [showDialog].
class GitAiDialog extends StatefulWidget {
  const GitAiDialog({super.key, required this.cubit});

  final GitCubit cubit;

  @override
  State<GitAiDialog> createState() => _GitAiDialogState();
}

enum _Phase { preparing, preview, generating, result, error }

class _GitAiDialogState extends State<GitAiDialog> {
  late final GitAiService _service;
  late final String _root;
  late final TextEditingController _message;
  late String _draftAtOpen;
  StreamSubscription<GitState>? _stateSub;

  _Phase _phase = _Phase.preparing;
  GitAiStagedPreview? _preview;
  GitAiCancelToken? _token;
  GitAiFailure? _failure;
  bool _stale = false;
  bool _rootChanged = false;
  bool _applying = false;
  bool _applied = false;
  bool _mounting = false;
  int _loadGeneration = 0;

  GitCubit get _cubit => widget.cubit;

  /// True only while this dialog is alive, mounted and still bound to the same
  /// repository root.
  bool _active() =>
      mounted &&
      !_cubit.isClosed &&
      !_rootChanged &&
      _cubit.state.repoRoot == _root;

  @override
  void initState() {
    super.initState();
    _root = _cubit.state.repoRoot;
    _draftAtOpen = _cubit.state.commitMessage;
    _service = GitAiService.forGitService(_cubit.service);
    _message = TextEditingController();
    _stateSub = _cubit.stream.listen(_onCubitState);
    // The synchronous head of [_prepare] runs while the widget is still
    // mounting, where `setState` is unnecessary (and locked).
    _mounting = true;
    unawaited(_prepare());
    _mounting = false;
  }

  void _mutate(VoidCallback fn) {
    if (_mounting) {
      fn();
      return;
    }
    if (!mounted) return;
    setState(fn);
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _token?.cancel();
    _message.dispose();
    super.dispose();
  }

  void _onCubitState(GitState state) {
    if (!mounted || _rootChanged) return;
    if (state.repoRoot == _root) return;
    _token?.cancel();
    setState(() {
      _rootChanged = true;
      _failure = GitAiFailure.repoChanged;
      _phase = _Phase.error;
    });
  }

  void _failWith(GitAiFailure failure) {
    _mutate(() {
      _failure = failure;
      _phase = _Phase.error;
    });
  }

  Future<void> _prepare() async {
    final generation = ++_loadGeneration;
    _mutate(() {
      _phase = _Phase.preparing;
      _failure = null;
      _stale = false;
      _applied = false;
    });
    try {
      final preview = await _service.loadPreview(_root);
      if (!mounted || generation != _loadGeneration) return;
      if (!_active()) {
        _failWith(GitAiFailure.repoChanged);
        return;
      }
      setState(() {
        _preview = preview;
        _phase = _Phase.preview;
      });
    } on GitAiException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      _failWith(error.failure);
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      _failWith(GitAiFailure.failed);
    }
  }

  Future<void> _generate() async {
    final preview = _preview;
    if (preview == null || _phase == _Phase.generating) return;
    final token = GitAiCancelToken();
    _token = token;
    setState(() {
      _phase = _Phase.generating;
      _failure = null;
      _stale = false;
      _applied = false;
    });
    try {
      // Never send a prompt that no longer matches the index.
      final current = await _service.readStagedDiff(_root);
      if (!mounted || !identical(_token, token)) return;
      if (!_active()) {
        _failWith(GitAiFailure.repoChanged);
        return;
      }
      if (preview.isStaleAgainst(current)) {
        setState(() {
          _phase = _Phase.preview;
          _stale = true;
        });
        return;
      }

      final message = await _service.generate(
        preview.prompt,
        cancelToken: token,
        active: _active,
      );
      if (!mounted || !identical(_token, token)) return;
      if (!_active()) {
        _failWith(GitAiFailure.repoChanged);
        return;
      }

      // The index may have moved while the model was answering.
      var stale = false;
      try {
        final after = await _service.readStagedDiff(_root);
        if (!mounted || !identical(_token, token)) return;
        stale = preview.isStaleAgainst(after);
      } on GitAiException {
        if (!mounted || !identical(_token, token)) return;
        stale = true;
      }

      _message.text = message;
      setState(() {
        _phase = _Phase.result;
        _stale = stale;
        _failure = null;
      });
    } on GitAiException catch (error) {
      if (!mounted || !identical(_token, token)) return;
      if (error.failure == GitAiFailure.cancelled) {
        setState(() {
          _phase = _Phase.preview;
          _failure = null;
        });
      } else {
        _failWith(error.failure);
      }
    } catch (_) {
      if (!mounted || !identical(_token, token)) return;
      _failWith(GitAiFailure.failed);
    } finally {
      if (identical(_token, token)) _token = null;
    }
  }

  void _cancelGeneration() {
    _token?.cancel();
  }

  Future<void> _apply() async {
    final text = _message.text.trim();
    if (text.isEmpty || _stale || _applying || _phase != _Phase.result) return;
    if (!_active()) {
      _failWith(GitAiFailure.repoChanged);
      return;
    }
    final preview = _preview;
    if (preview == null) return;
    setState(() => _applying = true);

    final draft = _cubit.state.commitMessage;
    if (draft != _draftAtOpen) {
      final replace = await _confirmReplaceDraft();
      if (!mounted) return;
      if (replace != true || !_active()) {
        setState(() => _applying = false);
        return;
      }
    }
    // Validate the index after the user has finished confirming replacement.
    try {
      final current = await _service.readStagedDiff(_root);
      if (!mounted) return;
      if (!_active()) {
        setState(() => _applying = false);
        _failWith(GitAiFailure.repoChanged);
        return;
      }
      if (preview.isStaleAgainst(current)) {
        setState(() {
          _applying = false;
          _stale = true;
        });
        return;
      }
    } on GitAiException {
      if (!mounted) return;
      setState(() => _applying = false);
      _failWith(GitAiFailure.failed);
      return;
    } on TimeoutException {
      if (!mounted) return;
      setState(() => _applying = false);
      _failWith(GitAiFailure.failed);
      return;
    }
    if (!mounted) return;

    if (_cubit.state.commitMessage != draft) {
      setState(() => _applying = false);
      return;
    }
    if (!_active()) {
      setState(() => _applying = false);
      _failWith(GitAiFailure.repoChanged);
      return;
    }
    _cubit.setCommitMessage(text);
    _draftAtOpen = text;
    setState(() {
      _applying = false;
      _applied = true;
    });
  }

  Future<bool?> _confirmReplaceDraft() {
    final l10n = context.l10n;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => TpDialog(
        maxWidth: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TpDialogHeader(
              title: l10n.scmAiDraftChangedTitle,
              onClose: () => Navigator.of(ctx).pop(false),
            ),
            const SizedBox(height: 16),
            Text(l10n.scmAiDraftChangedBody),
            TpDialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(l10n.scmAiDraftKeep),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: Text(l10n.scmAiDraftReplace),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _close() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  String _failureText(AppLocalizations l10n, GitAiFailure failure) {
    return switch (failure) {
      GitAiFailure.noStagedChanges => l10n.scmAiNoStagedChanges,
      GitAiFailure.piUnavailable => l10n.scmAiPiUnavailable,
      GitAiFailure.timedOut => l10n.scmAiTimedOut,
      GitAiFailure.cancelled => l10n.scmAiCancelled,
      GitAiFailure.emptyResponse => l10n.scmAiEmptyResponse,
      GitAiFailure.repoChanged => l10n.scmAiRepoChanged,
      GitAiFailure.failed => l10n.scmAiLoadFailed,
    };
  }

  // -------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TpDialog(
      maxWidth: 560,
      maxHeight: 560,
      child: TpDialogPinnedLayout(
        header: TpDialogHeader(title: l10n.scmAiTitle, onClose: _close),
        body: _buildBody(context),
        footer: TpDialogActions(children: _buildActions(context)),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l10n = context.l10n;
    final preview = _preview;

    if (_phase == _Phase.preparing) {
      return Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(l10n.scmAiPreparing)),
        ],
      );
    }

    if (_phase == _Phase.error) {
      final failure = _failure ?? GitAiFailure.failed;
      final text = failure == GitAiFailure.failed
          ? l10n.scmAiFailed
          : _failureText(l10n, failure);
      return _Banner(text: text, tone: _BannerTone.error);
    }

    if (preview == null) {
      return _Banner(text: l10n.scmAiFailed, tone: _BannerTone.error);
    }

    if (_phase == _Phase.result) {
      return _buildResult(context, l10n);
    }
    return _buildPreview(context, l10n, preview);
  }

  Widget _buildPreview(
    BuildContext context,
    AppLocalizations l10n,
    GitAiStagedPreview preview,
  ) {
    final prompt = preview.prompt;
    final ts = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Banner(text: l10n.scmAiRiskNotice, tone: _BannerTone.info),
        if (_phase == _Phase.generating) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(l10n.scmAiGenerating)),
            ],
          ),
        ],
        if (_stale) ...[
          const SizedBox(height: 12),
          _Banner(text: l10n.scmAiStaleStaged, tone: _BannerTone.warning),
        ],
        if (prompt.truncated) ...[
          const SizedBox(height: 12),
          _Banner(text: l10n.scmAiTruncatedNotice, tone: _BannerTone.warning),
        ],
        if (prompt.redactedLineCount > 0) ...[
          const SizedBox(height: 12),
          _Banner(text: l10n.scmAiRedactedNotice, tone: _BannerTone.warning),
        ],
        if (prompt.skippedSensitiveFiles.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Banner(
            text:
                '${l10n.scmAiSkippedSensitiveLabel}: '
                '${prompt.skippedSensitiveFiles.join(', ')}',
            tone: _BannerTone.warning,
          ),
        ],
        const SizedBox(height: 16),
        Text(l10n.scmAiPreviewTitle, style: ts.labelLarge),
        const SizedBox(height: 8),
        _PreviewBlock(
          label: l10n.scmAiSystemPromptLabel,
          text: prompt.systemPrompt,
        ),
        const SizedBox(height: 12),
        _PreviewBlock(label: l10n.scmAiPromptLabel, text: prompt.body),
        const SizedBox(height: 8),
        Text(
          l10n.scmAiIncludedFilesLabel,
          style: ts.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Text(
          prompt.includedFiles.isEmpty ? '—' : prompt.includedFiles.join('\n'),
          style: ts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context, AppLocalizations l10n) {
    final ts = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.scmAiResultLabel, style: ts.labelLarge),
        const SizedBox(height: 8),
        TextField(
          controller: _message,
          minLines: 4,
          maxLines: 10,
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
          ),
        ),
        if (_stale) ...[
          const SizedBox(height: 12),
          _Banner(text: l10n.scmAiStaleStaged, tone: _BannerTone.warning),
        ],
        if (_applied) ...[
          const SizedBox(height: 12),
          _Banner(text: l10n.scmAiApplied, tone: _BannerTone.info),
        ],
        const SizedBox(height: 12),
        Text(
          l10n.scmAiNoAutoCommitNotice,
          style: ts.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  List<Widget> _buildActions(BuildContext context) {
    final l10n = context.l10n;
    switch (_phase) {
      case _Phase.preparing:
        return [TextButton(onPressed: _close, child: Text(l10n.scmAiClose))];
      case _Phase.preview:
        return [
          TextButton(onPressed: _close, child: Text(l10n.scmAiCancel)),
          if (_stale)
            TextButton(
              onPressed: _prepare,
              child: Text(l10n.scmAiRefreshPreview),
            ),
          TpButton(
            onPressed: (_stale || _rootChanged) ? null : _generate,
            child: Text(l10n.scmAiGenerate),
          ),
        ];
      case _Phase.generating:
        return [
          TextButton(
            onPressed: _cancelGeneration,
            child: Text(l10n.scmAiCancel),
          ),
        ];
      case _Phase.result:
        return [
          TextButton(onPressed: _close, child: Text(l10n.scmAiClose)),
          TextButton(
            onPressed: _applying ? null : _generate,
            child: Text(l10n.scmAiRegenerate),
          ),
          TpButton(
            onPressed: (_stale || _applying || _rootChanged) ? null : _apply,
            child: Text(l10n.scmAiApply),
          ),
        ];
      case _Phase.error:
        return [
          TextButton(onPressed: _close, child: Text(l10n.scmAiClose)),
          if (!_rootChanged && _failure != GitAiFailure.repoChanged)
            TpButton(onPressed: _prepare, child: Text(l10n.scmAiRetry)),
        ];
    }
  }
}

enum _BannerTone { info, warning, error }

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.tone});

  final String text;
  final _BannerTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (tone) {
      _BannerTone.info => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      _BannerTone.warning => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
      ),
      _BannerTone.error => (scheme.errorContainer, scheme.onErrorContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: fg),
      ),
    );
  }
}

class _PreviewBlock extends StatelessWidget {
  const _PreviewBlock({required this.label, required this.text});

  final String label;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ts = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: ts.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: SelectableText(
            text,
            style: ts.bodySmall?.copyWith(
              fontFamily: 'monospace',
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
