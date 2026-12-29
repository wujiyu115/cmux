// Desktop read-only AI code review dialog.
//
// Flow (nothing leaves the machine until the user confirms):
//   preparing → preview → generating → result
// The preview shows the exact text that will be piped to the local Pi CLI for
// either the staged or the unstaged tracked diff, including which files the
// sensitive-file filter dropped and which lines were redacted.
//
// The reply is only rendered and copied inside this dialog: it is never
// applied, executed, committed, or posted to any external review system.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_ai_service.dart';
import '../../services/git/git_inspect_review.dart';
import '../../services/git/git_inspect_service.dart';
import 'git_inspect_result_view.dart';
import 'git_inspect_widgets.dart';

/// Opens the read-only AI code review dialog for [cubit]'s repository.
Future<void> showGitInspectDialog(BuildContext context, GitCubit cubit) {
  return showDialog<void>(
    context: context,
    builder: (_) => GitInspectDialog(cubit: cubit),
  );
}

/// Public so widget tests can mount it without going through [showDialog].
class GitInspectDialog extends StatefulWidget {
  const GitInspectDialog({super.key, required this.cubit});

  final GitCubit cubit;

  @override
  State<GitInspectDialog> createState() => _GitInspectDialogState();
}

enum _Phase { preparing, preview, generating, result, error }

class _GitInspectDialogState extends State<GitInspectDialog> {
  late final GitInspectService _service;
  late final String _root;
  StreamSubscription<GitState>? _stateSub;

  _Phase _phase = _Phase.preparing;
  GitInspectScope _scope = GitInspectScope.staged;
  GitInspectPreview? _preview;
  GitInspectReview? _review;
  GitAiCancelToken? _token;
  GitInspectFailure? _failure;
  bool _stale = false;
  bool _rootChanged = false;
  bool _consent = false;
  bool _copied = false;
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
    _service = GitInspectService(gitService: _cubit.service);
    final status = _cubit.state.status;
    _scope = status.staged.isNotEmpty || status.unstaged.isEmpty
        ? GitInspectScope.staged
        : GitInspectScope.unstaged;
    _stateSub = _cubit.stream.listen(_onCubitState);
    // The synchronous head of [_prepare] runs while the widget is still
    // mounting, where `setState` is unnecessary (and locked).
    _mounting = true;
    unawaited(_prepare(scope: _scope));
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
    super.dispose();
  }

  void _refreshCubit() {
    if (_cubit.isClosed) return;
    unawaited(_cubit.refresh());
  }

  void _onCubitState(GitState state) {
    if (!mounted || _rootChanged) return;
    if (state.repoRoot == _root) return;
    _token?.cancel();
    setState(() {
      _rootChanged = true;
      _failure = GitInspectFailure.repoChanged;
      _phase = _Phase.error;
      _consent = false;
    });
  }

  void _failWith(GitInspectFailure failure) {
    _mutate(() {
      _failure = failure;
      _phase = _Phase.error;
      _consent = false;
    });
  }

  Future<void> _prepare({GitInspectScope? scope}) async {
    final target = scope ?? _scope;
    final generation = ++_loadGeneration;
    _mutate(() {
      _scope = target;
      _phase = _Phase.preparing;
      _failure = null;
      _stale = false;
      _copied = false;
      _consent = false;
      _preview = null;
      _review = null;
    });
    try {
      final preview = await _service.loadPreview(_root, target);
      if (!mounted || generation != _loadGeneration) return;
      if (!_active()) {
        _failWith(GitInspectFailure.repoChanged);
        return;
      }
      setState(() {
        _preview = preview;
        _phase = _Phase.preview;
      });
    } on GitInspectException catch (error) {
      if (!mounted || generation != _loadGeneration) return;
      _failWith(error.failure);
      _refreshCubit();
    } catch (_) {
      if (!mounted || generation != _loadGeneration) return;
      _failWith(GitInspectFailure.failed);
      _refreshCubit();
    }
  }

  void _onScopeChanged(GitInspectScope scope) {
    if (_phase == _Phase.generating) return;
    if (scope == _scope && _phase == _Phase.preview) {
      unawaited(_prepare(scope: scope));
      return;
    }
    if (scope == _scope && _phase != _Phase.error) return;
    _token?.cancel();
    unawaited(_prepare(scope: scope));
  }

  void _toggleConsent(bool value) {
    if (_phase != _Phase.preview || _stale || _rootChanged) return;
    setState(() => _consent = value);
  }

  Future<void> _generate() async {
    final preview = _preview;
    if (preview == null || !_consent || _phase != _Phase.preview) return;
    if (_stale || _rootChanged) return;
    final token = GitAiCancelToken();
    _token = token;
    setState(() {
      _phase = _Phase.generating;
      _failure = null;
      _copied = false;
    });
    try {
      // Never send a prompt that no longer matches the local changes.
      final current = await _service.readDiff(_root, preview.scope);
      if (!mounted || !identical(_token, token)) return;
      if (!_active()) {
        _failWith(GitInspectFailure.repoChanged);
        return;
      }
      if (preview.isStaleAgainst(current)) {
        setState(() {
          _phase = _Phase.preview;
          _stale = true;
          _consent = false;
        });
        return;
      }

      final review = await _service.generate(
        preview.prompt,
        cancelToken: token,
        active: _active,
      );
      if (!mounted || !identical(_token, token)) return;
      if (!_active()) {
        _failWith(GitInspectFailure.repoChanged);
        return;
      }

      // The working tree or index may have moved while the model answered.
      var stale = false;
      try {
        final after = await _service.readDiff(_root, preview.scope);
        if (!mounted || !identical(_token, token)) return;
        stale = preview.isStaleAgainst(after);
      } on GitInspectException {
        if (!mounted || !identical(_token, token)) return;
        stale = true;
      }

      setState(() {
        _phase = _Phase.result;
        _review = review;
        _stale = stale;
        _copied = false;
        _failure = null;
        _consent = false;
      });
      _refreshCubit();
    } on GitInspectException catch (error) {
      if (!mounted || !identical(_token, token)) return;
      if (error.failure == GitInspectFailure.cancelled) {
        setState(() {
          _phase = _Phase.preview;
          _failure = null;
          _consent = false;
        });
      } else {
        _failWith(error.failure);
        _refreshCubit();
      }
    } catch (_) {
      if (!mounted || !identical(_token, token)) return;
      _failWith(GitInspectFailure.failed);
      _refreshCubit();
    } finally {
      if (identical(_token, token)) _token = null;
    }
  }

  void _cancelGeneration() {
    _token?.cancel();
  }

  void _regenerate() {
    if (_phase != _Phase.result || _rootChanged) return;
    unawaited(_prepare(scope: _scope));
  }

  Future<void> _copy() async {
    final review = _review;
    if (review == null) return;
    await Clipboard.setData(ClipboardData(text: review.plainText));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  void _close() {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  // -------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final media = MediaQuery.sizeOf(context);
    final double maxHeight = (media.height * 0.86)
        .clamp(260.0, 660.0)
        .toDouble();
    return TpDialog(
      maxWidth: 620,
      maxHeight: maxHeight,
      child: TpDialogPinnedLayout(
        header: TpDialogHeader(title: l10n.scmInspectTitle, onClose: _close),
        body: _buildBody(context),
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_phase == _Phase.preview && _preview != null)
              GitInspectConsentRow(
                value: _consent,
                enabled: !_stale && !_rootChanged,
                onChanged: _toggleConsent,
              ),
            TpDialogActions(children: _buildActions(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l10n = context.l10n;
    if (_phase == _Phase.preparing) {
      return _loading(context, l10n.scmInspectPreparing);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_phase != _Phase.result)
          GitInspectScopeSelector(
            scope: _scope,
            enabled: _phase != _Phase.generating,
            onSelected: _onScopeChanged,
          ),
        if (_phase != _Phase.result) ...[
          const SizedBox(height: 12),
          GitInspectBanner(
            text: l10n.scmInspectRiskNotice,
            tone: GitInspectBannerTone.info,
          ),
        ],
        if (_phase == _Phase.error) ...[
          const SizedBox(height: 12),
          GitInspectBanner(
            text: gitInspectFailureText(
              l10n,
              _failure ?? GitInspectFailure.failed,
            ),
            tone: GitInspectBannerTone.error,
          ),
        ],
        if (_phase == _Phase.generating) ...[
          const SizedBox(height: 12),
          _loading(context, l10n.scmInspectGenerating),
        ],
        if (_phase == _Phase.preview || _phase == _Phase.generating)
          _buildPreview(context, l10n),
        if (_phase == _Phase.result) _buildResult(context, l10n),
      ],
    );
  }

  Widget _loading(BuildContext context, String message) {
    return Row(
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(message)),
      ],
    );
  }

  Widget _buildPreview(BuildContext context, AppLocalizations l10n) {
    final preview = _preview;
    if (preview == null) return const SizedBox.shrink();
    final prompt = preview.prompt;
    final ts = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_stale) ...[
          const SizedBox(height: 12),
          GitInspectBanner(
            text: l10n.scmInspectStaleDiff,
            tone: GitInspectBannerTone.warning,
          ),
        ],
        if (prompt.truncated) ...[
          const SizedBox(height: 12),
          GitInspectBanner(
            text: l10n.scmInspectTruncatedNotice,
            tone: GitInspectBannerTone.warning,
          ),
        ],
        if (prompt.redactedLineCount > 0) ...[
          const SizedBox(height: 12),
          GitInspectBanner(
            text: l10n.scmInspectRedactedNotice,
            tone: GitInspectBannerTone.warning,
          ),
        ],
        if (prompt.skippedSensitiveFiles.isNotEmpty) ...[
          const SizedBox(height: 12),
          GitInspectBanner(
            text:
                '${l10n.scmInspectSkippedSensitiveLabel}: '
                '${prompt.skippedSensitiveFiles.join(', ')}',
            tone: GitInspectBannerTone.warning,
          ),
        ],
        const SizedBox(height: 16),
        Text(l10n.scmInspectPendingTitle, style: ts.labelLarge),
        const SizedBox(height: 8),
        GitInspectPreviewBlock(
          label: l10n.scmInspectSystemPromptLabel,
          text: prompt.systemPrompt,
        ),
        const SizedBox(height: 12),
        GitInspectPreviewBlock(
          label: l10n.scmInspectPromptLabel,
          text: prompt.body,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.scmInspectIncludedFilesLabel,
          style: ts.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Text(
          prompt.includedFiles.isEmpty ? '—' : prompt.includedFiles.join('\n'),
          style: ts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildResult(BuildContext context, AppLocalizations l10n) {
    final review = _review;
    if (review == null) return const SizedBox.shrink();
    final ts = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.scmInspectResultTitle, style: ts.labelLarge),
        const SizedBox(height: 8),
        GitInspectBanner(
          text: l10n.scmInspectReadOnlyNotice,
          tone: GitInspectBannerTone.info,
        ),
        if (_stale) ...[
          const SizedBox(height: 12),
          GitInspectBanner(
            text: l10n.scmInspectStaleDiff,
            tone: GitInspectBannerTone.warning,
          ),
        ],
        if (_copied) ...[
          const SizedBox(height: 12),
          GitInspectBanner(
            text: l10n.scmInspectCopied,
            tone: GitInspectBannerTone.info,
          ),
        ],
        const SizedBox(height: 14),
        GitInspectResultView(review: review),
      ],
    );
  }

  List<Widget> _buildActions(BuildContext context) {
    final l10n = context.l10n;
    switch (_phase) {
      case _Phase.preparing:
        return [
          TextButton(onPressed: _close, child: Text(l10n.scmInspectClose)),
        ];
      case _Phase.preview:
        return [
          TextButton(onPressed: _close, child: Text(l10n.scmInspectCancel)),
          if (_stale)
            TextButton(
              onPressed: () => unawaited(_prepare(scope: _scope)),
              child: Text(l10n.scmInspectRefreshPreview),
            ),
          TpButton(
            onPressed: (_consent && !_stale && !_rootChanged)
                ? _generate
                : null,
            child: Text(l10n.scmInspectStart),
          ),
        ];
      case _Phase.generating:
        return [
          TextButton(
            onPressed: _cancelGeneration,
            child: Text(l10n.scmInspectCancel),
          ),
        ];
      case _Phase.result:
        return [
          TextButton(onPressed: _close, child: Text(l10n.scmInspectClose)),
          TextButton(onPressed: _copy, child: Text(l10n.scmInspectCopy)),
          TpButton(
            onPressed: _rootChanged ? null : _regenerate,
            child: Text(l10n.scmInspectRegenerate),
          ),
        ];
      case _Phase.error:
        return [
          TextButton(onPressed: _close, child: Text(l10n.scmInspectClose)),
          if (!_rootChanged && _failure != GitInspectFailure.repoChanged)
            TpButton(
              onPressed: () => unawaited(_prepare(scope: _scope)),
              child: Text(l10n.scmInspectRetry),
            ),
        ];
    }
  }
}
