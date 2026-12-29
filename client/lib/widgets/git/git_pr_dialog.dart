// GitHub pull-request dialog: list open PRs, inspect detail + diff, create a
// normal or draft PR from pushed local branches, submit a review (comment /
// approve / request changes) and merge.
//
// Every GitHub write is confirmed first through [showGitPrConfirmDialog], which
// shows the repository, target branch/PR and head commit read a moment earlier.
// The dialog refreshes the [GitCubit] after each successful write and drops
// results as soon as the session switches to a different repository root.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_pr_service.dart';
import 'git_pr_confirm.dart';
import 'git_pr_panels.dart';

/// Opens the pull-request dialog for [cubit]'s repository.
///
/// [ghRunner] is injectable for tests; production uses the local `gh` CLI.
Future<void> showGitPrDialog(
  BuildContext context,
  GitCubit cubit, {
  GhCommandRunner? ghRunner,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => GitPrDialog(cubit: cubit, ghRunner: ghRunner),
  );
}

/// Marks a stale-snapshot notice; resolved to localized text in `build`.
class _StaleNotice {
  const _StaleNotice();
}

/// Pull-request dialog body. Public so widget tests can mount it directly.
class GitPrDialog extends StatefulWidget {
  const GitPrDialog({super.key, required this.cubit, this.ghRunner});

  final GitCubit cubit;

  /// Optional `gh` runner override (tests).
  final GhCommandRunner? ghRunner;

  @override
  State<GitPrDialog> createState() => _GitPrDialogState();
}

class _GitPrDialogState extends State<GitPrDialog> {
  late final GitPrService _service = GitPrService(
    widget.cubit.service,
    gh: widget.ghRunner,
  );
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();

  GitPrSnapshot? _snapshot;
  String _root = '';
  Object? _error;
  bool _loading = true;
  bool _busy = false;
  bool _confirming = false;

  bool _formOpen = false;
  String? _base;
  String? _head;
  bool _draft = false;
  String? _formError;

  int? _selectedNumber;
  GitPrDetailView? _detail;
  bool _detailLoading = false;
  int _detailVersion = 0;
  int _loadVersion = 0;
  Object? _detailError;
  GitPrMergeMethod _mergeMethod = GitPrMergeMethod.merge;

  GitCubit get _cubit => widget.cubit;

  @override
  void initState() {
    super.initState();
    _root = _cubit.state.repoRoot;
    // Deferred to the first frame so the initial setState in [_reload] runs
    // after the dialog is mounted.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_reload());
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  /// True while this dialog still belongs to the session that opened it.
  bool _isActive() =>
      mounted && !_cubit.isClosed && _cubit.state.repoRoot == _root;

  Future<void> _reload() async {
    final root = _root;
    if (!mounted || _busy) return;
    final version = ++_loadVersion;
    ++_detailVersion;
    setState(() {
      _detail = null;
      _detailLoading = false;
      _detailError = null;
      _loading = true;
      _error = null;
    });
    if (root.trim().isEmpty) {
      setState(() {
        _loading = false;
        _snapshot = null;
        _error = const GitPrValidationException(GitPrError.invalidRoot);
      });
      return;
    }
    try {
      final next = await _service.load(root);
      if (!_isActive() || version != _loadVersion || root != _root) return;
      setState(() {
        _snapshot = next;
        _loading = false;
        _error = null;
        _base = _resolveBase(next, _base);
        _head = _resolveHead(next, _head);
        if (_selectedNumber != null &&
            next.prNumbered(_selectedNumber!) == null) {
          _selectedNumber = null;
          _detail = null;
          _detailError = null;
        }
      });
      final number = _selectedNumber;
      if (number != null) await _select(number);
    } on Object catch (e) {
      if (!mounted || root != _root || version != _loadVersion) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  static String? _resolveBase(GitPrSnapshot snapshot, String? current) {
    if (current != null && snapshot.branchNamed(current) != null)
      return current;
    for (final candidate in const ['main', 'master']) {
      if (snapshot.branchNamed(candidate) != null) return candidate;
    }
    return snapshot.branches.isEmpty ? null : snapshot.branches.first.name;
  }

  static String? _resolveHead(GitPrSnapshot snapshot, String? current) {
    if (current != null && snapshot.branchNamed(current) != null)
      return current;
    final head = snapshot.currentBranch;
    if (head != null && snapshot.branchNamed(head) != null) return head;
    return null;
  }

  Future<void> _select(int number) async {
    final snapshot = _snapshot;
    if (!_isActive() || snapshot == null || _loading || _busy) return;
    final version = ++_detailVersion;
    setState(() {
      _selectedNumber = number;
      _detail = null;
      _detailError = null;
      _detailLoading = true;
    });
    try {
      final view = await _service.loadDetail(
        _root,
        number,
        repository: snapshot.slug,
      );
      if (!_isActive() ||
          version != _detailVersion ||
          !identical(snapshot, _snapshot))
        return;
      setState(() {
        _detail = view;
        _detailLoading = false;
      });
    } on Object catch (e) {
      if (!_isActive() ||
          version != _detailVersion ||
          !identical(snapshot, _snapshot))
        return;
      setState(() {
        _detailError = e;
        _detailLoading = false;
      });
    }
  }

  Future<void> _runMutation(Future<GitPrSnapshot> Function() op) async {
    if (_busy || !_isActive()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await op();
      if (!mounted) return;
      setState(() {
        _snapshot = next;
        _busy = false;
      });
      if (!_cubit.isClosed) await _cubit.refresh();
      if (!mounted || !_isActive()) return;
      final selected = _selectedNumber;
      if (selected != null && next.prNumbered(selected) != null) {
        await _select(selected);
      } else if (selected != null) {
        setState(() {
          _selectedNumber = null;
          _detail = null;
          _detailError = null;
        });
      }
    } on GitPrStaleException {
      if (!mounted) return;
      setState(() => _busy = false);
      await _reload();
      if (!mounted) return;
      setState(() => _error = const _StaleNotice());
    } on GitPrAbortedException {
      if (!mounted) return;
      setState(() => _busy = false);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  Future<GitPrConfirmOutcome?> _confirm({
    required String title,
    required String body,
    required String confirmLabel,
    List<String> details = const [],
    String? textLabel,
    String? initialText,
    GitPrFieldValidator? validate,
  }) async {
    if (_confirming || !_isActive()) return null;
    final original = _snapshot;
    _confirming = true;
    try {
      final outcome = await showGitPrConfirmDialog(
        context,
        title: title,
        body: body,
        confirmLabel: confirmLabel,
        details: details,
        textLabel: textLabel,
        initialText: initialText,
        validate: validate,
      );
      return _isActive() && identical(original, _snapshot) ? outcome : null;
    } finally {
      _confirming = false;
    }
  }

  Future<void> _submitCreate() async {
    final snapshot = _snapshot;
    if (snapshot == null || _busy || _confirming || !_isActive()) return;
    final l10n = context.l10n;
    final base = _base;
    final head = _head;
    final title = _titleController.text.trim();
    String? invalid;
    if (base == null || head == null) {
      invalid = l10n.scmPrErrNoBranch;
    } else if (base == head) {
      invalid = l10n.scmPrErrSameBranch;
    } else if (title.isEmpty) {
      invalid = l10n.scmPrErrTitleRequired;
    }
    if (invalid != null) {
      setState(() => _formError = invalid);
      return;
    }
    setState(() => _formError = null);
    final headOid = snapshot.branchNamed(head!)?.oid ?? '';
    final outcome = await _confirm(
      title: l10n.scmPrCreateConfirmTitle,
      body: l10n.scmPrCreateConfirmBody,
      confirmLabel: l10n.scmPrCreateSubmit,
      details: [
        '${l10n.scmPrRepoLabel}: ${snapshot.slug}',
        '${l10n.scmPrBaseBranch}: $base',
        '${l10n.scmPrHeadBranch}: $head',
        '${l10n.scmPrHeadCommit}: ${gitPrShortOid(headOid)}',
        if (_draft) l10n.scmPrDraft,
      ],
    );
    if (outcome == null || !outcome.confirmed || !mounted) return;
    final body = _bodyController.text.trim();
    var created = false;
    await _runMutation(() async {
      final next = await _service.createPullRequest(
        _root,
        snapshot,
        base: base!,
        head: head,
        title: title,
        body: body,
        draft: _draft,
        active: () => _isActive() && identical(snapshot, _snapshot),
      );
      created = true;
      return next;
    });
    if (!created || !mounted) return;
    _titleController.clear();
    _bodyController.clear();
    setState(() {
      _formOpen = false;
      _draft = false;
      _formError = null;
    });
  }

  Future<void> _submitReview(GitPrReviewEvent event) async {
    final snapshot = _snapshot;
    final view = _detail;
    if (snapshot == null || view == null || _busy || _confirming) return;
    if (!_isActive()) return;
    final l10n = context.l10n;
    final detail = view.detail;
    final precheck = _checkActionable(detail);
    if (precheck != null) {
      setState(() => _error = precheck);
      return;
    }
    final needsBody = event != GitPrReviewEvent.approve;
    final outcome = await _confirm(
      title: '${l10n.scmPrReviewConfirmTitle} #${detail.number}',
      body: l10n.scmPrReviewConfirmBody,
      confirmLabel: gitPrReviewLabel(l10n, event),
      details: _prDetails(l10n, snapshot.slug, detail),
      textLabel: l10n.scmPrReviewBodyLabel,
      initialText: '',
      validate: (value, strings) => needsBody && value.isEmpty
          ? strings.scmPrErrReviewBodyRequired
          : null,
    );
    if (outcome == null || !outcome.confirmed || !mounted) return;
    final text = (outcome.text ?? '').trim();
    await _runMutation(
      () => _service.submitReview(
        _root,
        snapshot,
        number: detail.number,
        event: event,
        body: text,
        expectedHeadOid: detail.headRefOid,
        active: () => _isActive() && identical(snapshot, _snapshot),
      ),
    );
  }

  Future<void> _submitMerge() async {
    final snapshot = _snapshot;
    final view = _detail;
    if (snapshot == null || view == null || _busy || _confirming) return;
    if (!_isActive()) return;
    final l10n = context.l10n;
    final detail = view.detail;
    final precheck = _checkActionable(detail);
    if (precheck != null) {
      setState(() => _error = precheck);
      return;
    }
    final outcome = await _confirm(
      title: '${l10n.scmPrMergeConfirmTitle} #${detail.number}',
      body: l10n.scmPrMergeConfirmBody,
      confirmLabel: l10n.scmPrMerge,
      details: [
        ..._prDetails(l10n, snapshot.slug, detail),
        '${l10n.scmPrMergeMethod}: '
            '${gitPrMergeMethodLabel(l10n, _mergeMethod)}',
      ],
    );
    if (outcome == null || !outcome.confirmed || !mounted) return;
    await _runMutation(
      () => _service.mergePullRequest(
        _root,
        snapshot,
        number: detail.number,
        method: _mergeMethod,
        headOid: detail.headRefOid,
        active: () => _isActive() && identical(snapshot, _snapshot),
      ),
    );
  }

  /// Rejects an action whose target is already closed or lacks a head commit.
  Object? _checkActionable(GitPrDetail detail) {
    if (!detail.isOpen) {
      return const GitPrValidationException(GitPrError.prNotOpen);
    }
    if (!RegExp(r'^[0-9a-f]{4,64}$').hasMatch(detail.headRefOid.trim())) {
      return const GitPrValidationException(GitPrError.invalidHeadOid);
    }
    return null;
  }

  List<String> _prDetails(
    AppLocalizations l10n,
    String slug,
    GitPrDetail detail,
  ) => [
    '${l10n.scmPrRepoLabel}: $slug',
    '#${detail.number} ${detail.title}',
    '${l10n.scmPrBaseBranch}: ${detail.baseRefName}',
    '${l10n.scmPrHeadBranch}: ${detail.headRefName}',
    '${l10n.scmPrHeadCommit}: ${gitPrShortOid(detail.headRefOid)}',
  ];

  String _describeError(AppLocalizations l10n, Object error) {
    if (error is _StaleNotice) return l10n.scmPrStale;
    return gitPrDescribeError(l10n, error);
  }

  void _onCubitState(GitState state) {
    final root = state.repoRoot;
    if (root == _root) return;
    _root = root;
    _titleController.clear();
    _bodyController.clear();
    _draft = false;
    _formOpen = false;
    _busy = false;
    _snapshot = null;
    _error = null;
    _detail = null;
    _detailError = null;
    _selectedNumber = null;
    _base = null;
    _head = null;
    _formError = null;
    unawaited(_reload());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final media = MediaQuery.sizeOf(context);
    final maxWidth = (media.width - 32).clamp(240.0, 880.0);
    final maxHeight = (media.height - 32).clamp(260.0, 700.0);

    return BlocListener<GitCubit, GitState>(
      bloc: _cubit,
      listener: (context, state) => _onCubitState(state),
      child: Dialog(
        key: const ValueKey<String>('git-pr-dialog'),
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: cs.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: maxWidth,
          height: maxHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GitPrHeader(
                slug: _snapshot?.slug,
                busy: _busy,
                loading: _loading,
                onRefresh: () => unawaited(_reload()),
                onClose: () => Navigator.of(context).maybePop(),
              ),
              if (_error != null) _errorBanner(context, l10n, _error!),
              Divider(
                height: 1,
                thickness: 1,
                color: cs.outlineVariant.withValues(alpha: 0.6),
              ),
              Expanded(child: _body(context, l10n)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorBanner(
    BuildContext context,
    AppLocalizations l10n,
    Object error,
  ) {
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    return Container(
      key: const ValueKey<String>('git-pr-error'),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cs.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _describeError(l10n, error),
        style: styles.xs.copyWith(color: cs.onErrorContainer),
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n) {
    if (_loading && _snapshot == null) {
      return const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final snapshot = _snapshot;
    if (snapshot == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.scmPrLoadFailed, style: TpTextStyles.of(context).sm),
            const SizedBox(height: 8),
            TpButton(
              key: const ValueKey<String>('git-pr-retry'),
              variant: TpButtonVariant.outline,
              onPressed: () => unawaited(_reload()),
              child: Text(l10n.scmPrRetry),
            ),
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 620;
        if (narrow) {
          return ListView(
            key: const ValueKey<String>('git-pr-narrow-body'),
            padding: const EdgeInsets.all(12),
            children: [
              _createSection(context, snapshot),
              const SizedBox(height: 8),
              ..._listChildren(context, l10n, snapshot),
              if (_selectedNumber != null) ...[
                const SizedBox(height: 12),
                _detailPane(context, l10n, embedded: true),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _createSection(context, snapshot),
                  Expanded(
                    child: ListView(
                      key: const ValueKey<String>('git-pr-list'),
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      children: _listChildren(context, l10n, snapshot),
                    ),
                  ),
                ],
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: Theme.of(context).colorScheme.outlineVariant
                  .withValues(alpha: 0.6),
            ),
            Expanded(
              flex: 3,
              child: _detailPane(context, l10n, embedded: false),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _listChildren(
    BuildContext context,
    AppLocalizations l10n,
    GitPrSnapshot snapshot,
  ) {
    if (snapshot.pullRequests.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            l10n.scmPrEmpty,
            key: const ValueKey<String>('git-pr-empty'),
            textAlign: TextAlign.center,
            style: TpTextStyles.of(context).mutedXs,
          ),
        ),
      ];
    }
    return [
      for (final pr in snapshot.pullRequests)
        GitPrListTile(
          pr: pr,
          selected: _selectedNumber == pr.number,
          enabled: !_busy,
          onTap: () => unawaited(_select(pr.number)),
        ),
    ];
  }

  Widget _createSection(BuildContext context, GitPrSnapshot snapshot) {
    return GitPrCreateSection(
      snapshot: snapshot,
      formOpen: _formOpen,
      busy: _busy,
      base: _base,
      head: _head,
      draft: _draft,
      titleController: _titleController,
      bodyController: _bodyController,
      formError: _formError,
      onToggleForm: () => setState(() {
        _formOpen = !_formOpen;
        _formError = null;
      }),
      onPickBase: (name) => setState(() {
        _base = name;
        _formError = null;
      }),
      onPickHead: (name) => setState(() {
        _head = name;
        _formError = null;
      }),
      onToggleDraft: () => setState(() => _draft = !_draft),
      onEdited: () => setState(() => _formError = null),
      onSubmit: () => unawaited(_submitCreate()),
    );
  }

  Widget _detailPane(
    BuildContext context,
    AppLocalizations l10n, {
    required bool embedded,
  }) {
    final cs = Theme.of(context).colorScheme;
    final spacing = context.tpSpacing;
    final detailError = _detailError;
    final panel = GitPrDetailPanel(
      selected: _selectedNumber != null,
      loading: _detailLoading,
      busy: _busy,
      mergeMethod: _mergeMethod,
      view: _detail,
      errorText: detailError == null ? null : _describeError(l10n, detailError),
      onReview: (event) => unawaited(_submitReview(event)),
      onMerge: () => unawaited(_submitMerge()),
      onMergeMethod: (method) => setState(() => _mergeMethod = method),
    );
    if (embedded) {
      return Container(
        key: const ValueKey<String>('git-pr-detail-embedded'),
        padding: EdgeInsets.all(spacing.md),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(10),
        ),
        child: panel,
      );
    }
    return SingleChildScrollView(
      key: const ValueKey<String>('git-pr-detail'),
      padding: EdgeInsets.all(spacing.md),
      child: panel,
    );
  }
}
