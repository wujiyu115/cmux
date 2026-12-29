// Remote-branch management dialog: fetch a chosen remote, create/switch a local
// tracking branch from a remote branch, set or remove the upstream of an
// existing local branch, and publish the current branch to a chosen remote.
//
// The dialog is self-contained: it loads its own [GitRemoteSnapshot] through
// [GitRemoteService] (so it works on local, WSL and SSH targets alike), asks for
// confirmation before every write, keeps the panel in sync by refreshing the
// [GitCubit] afterwards, and drops results as soon as the session switches to a
// different repository root.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/git_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_remote_service.dart';
import 'git_remote_pickers.dart';

/// Opens the remote-branch dialog for [cubit]'s repository.
Future<void> showGitRemoteDialog(BuildContext context, GitCubit cubit) {
  return showDialog<void>(
    context: context,
    builder: (_) => GitRemoteDialog(cubit: cubit),
  );
}

/// Marks a stale-snapshot notice; resolved to localized text in `build`.
class _StaleNotice {
  const _StaleNotice();
}

/// Remote-branch dialog body. Public so widget tests can mount it directly.
class GitRemoteDialog extends StatefulWidget {
  const GitRemoteDialog({super.key, required this.cubit});

  final GitCubit cubit;

  @override
  State<GitRemoteDialog> createState() => _GitRemoteDialogState();
}

class _GitRemoteDialogState extends State<GitRemoteDialog> {
  late final GitRemoteService _service = GitRemoteService(widget.cubit.service);
  final TextEditingController _search = TextEditingController();

  GitRemoteSnapshot? _snapshot;
  String _root = '';
  String _query = '';
  String? _publishRemote;
  Object? _error;
  bool _loading = true;
  bool _busy = false;
  bool _confirming = false;

  GitCubit get _cubit => widget.cubit;

  @override
  void initState() {
    super.initState();
    _root = _cubit.state.repoRoot;
    // Deferred to the first frame: the dialog is still being inserted while
    // initState runs, so the initial setState inside [_reload] must wait.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_reload());
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// True while this dialog still belongs to the session that opened it.
  bool _isActive() =>
      mounted && !_cubit.isClosed && _cubit.state.repoRoot == _root;

  Future<void> _reload() async {
    final root = _root;
    if (!mounted) return;
    setState(() => _loading = true);
    if (root.trim().isEmpty) {
      setState(() {
        _loading = false;
        _snapshot = null;
        _error = const GitRemoteValidationException(GitRemoteError.invalidRoot);
      });
      return;
    }
    try {
      final next = await _service.load(root);
      if (!mounted || root != _root || _cubit.state.repoRoot != _root) return;
      setState(() {
        _snapshot = next;
        _loading = false;
        _error = null;
      });
    } on Object catch (e) {
      if (!mounted || root != _root) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  /// Applies one mutation and adopts the returned snapshot, or reports why it
  /// did not happen. Stale snapshots reload and keep a notice for the user.
  Future<void> _run(
    Future<GitRemoteSnapshot> Function(GitRemoteSnapshot snapshot) op,
  ) async {
    final snapshot = _snapshot;
    if (snapshot == null || _busy || !_isActive()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await op(snapshot);
      if (!mounted) return;
      if (!_isActive() || !identical(snapshot, _snapshot)) {
        setState(() => _busy = false);
        return;
      }
      setState(() {
        _snapshot = next;
        _busy = false;
      });
      unawaited(_cubit.refresh());
    } on GitRemoteAbortedException {
      if (mounted) setState(() => _busy = false);
    } on GitRemoteStaleException {
      if (!mounted) return;
      await _reload();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = const _StaleNotice();
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  Future<GitRemoteConfirmOutcome?> _confirm({
    required String title,
    required String body,
    required String confirmLabel,
    String? textLabel,
    String? initialText,
    GitRemoteFieldValidator? validate,
  }) async {
    if (_confirming || !_isActive()) return null;
    final original = _snapshot;
    _confirming = true;
    try {
      final decision = await showGitRemoteConfirmDialog(
        context,
        title: title,
        body: body,
        confirmLabel: confirmLabel,
        textLabel: textLabel,
        initialText: initialText,
        validate: validate,
      );
      return _isActive() && identical(original, _snapshot) ? decision : null;
    } finally {
      _confirming = false;
    }
  }

  Future<void> _fetch(GitRemoteGroup group) async {
    final l10n = context.l10n;
    if (_snapshot == null || _busy) return;
    final outcome = await _confirm(
      title: '${l10n.scmRemoteFetch} · ${group.remote}',
      body: l10n.scmRemoteFetchConfirmBody,
      confirmLabel: l10n.scmRemoteFetch,
    );
    if (outcome == null || !outcome.confirmed || !mounted) return;
    await _run(
      (snapshot) => _service.fetchRemote(
        _root,
        snapshot,
        remote: group.remote,
        active: () => _isActive() && identical(snapshot, _snapshot),
      ),
    );
  }

  Future<void> _checkout(GitRemoteBranch branch) async {
    final l10n = context.l10n;
    final snapshot = _snapshot;
    if (snapshot == null || _busy) return;
    final taken = {for (final local in snapshot.localBranches) local.name};
    final outcome = await _confirm(
      title: l10n.scmRemoteCheckoutConfirmTitle,
      body: '${l10n.scmRemoteCheckoutConfirmBody}\n${branch.shortName}',
      confirmLabel: l10n.scmRemoteCheckout,
      textLabel: l10n.scmRemoteLocalBranchName,
      initialText: branch.name,
      validate: (value, strings) {
        if (value.isEmpty) return strings.scmRemoteErrNameRequired;
        if (!isValidGitBranchName(value)) {
          return strings.scmRemoteErrInvalidName;
        }
        if (taken.contains(value)) {
          return strings.scmRemoteErrLocalBranchExists;
        }
        return null;
      },
    );
    if (outcome == null || !outcome.confirmed || !mounted) return;
    final local = (outcome.text ?? branch.name).trim();
    if (local.isEmpty) return;
    await _run(
      (current) => _service.checkoutTracking(
        _root,
        current,
        remote: branch.remote,
        remoteBranch: branch.name,
        localBranch: local,
        active: () => _isActive() && identical(current, _snapshot),
      ),
    );
  }

  Future<void> _setUpstream(GitLocalBranch local) async {
    final l10n = context.l10n;
    final snapshot = _snapshot;
    if (snapshot == null || _busy || _confirming) return;
    if (snapshot.remoteBranches.isEmpty) {
      setState(() {
        _error = const GitRemoteValidationException(
          GitRemoteError.noSuchRemoteBranch,
        );
      });
      return;
    }
    _confirming = true;
    final GitRemoteBranch? picked;
    try {
      picked = await showGitRemoteBranchPicker(
        context,
        title: '${l10n.scmRemoteSetUpstreamTitle} · ${local.name}',
        body: l10n.scmRemoteSetUpstreamConfirmBody,
        confirmLabel: l10n.scmRemoteSetUpstream,
        groups: snapshot.groups(),
      );
    } finally {
      _confirming = false;
    }
    if (picked == null || !_isActive() || !identical(snapshot, _snapshot))
      return;
    await _run(
      (current) => _service.setUpstream(
        _root,
        current,
        localBranch: local.name,
        remote: picked!.remote,
        remoteBranch: picked.name,
        active: () => _isActive() && identical(current, _snapshot),
      ),
    );
  }

  Future<void> _unsetUpstream(GitLocalBranch local) async {
    final l10n = context.l10n;
    if (_snapshot == null || _busy) return;
    final outcome = await _confirm(
      title: '${l10n.scmRemoteUnsetUpstream} · ${local.name}',
      body: l10n.scmRemoteUnsetUpstreamConfirmBody,
      confirmLabel: l10n.scmRemoteUnsetUpstream,
    );
    if (outcome == null || !outcome.confirmed || !mounted) return;
    await _run(
      (current) => _service.unsetUpstream(
        _root,
        current,
        localBranch: local.name,
        active: () => _isActive() && identical(current, _snapshot),
      ),
    );
  }

  Future<void> _publish(GitRemoteSnapshot snapshot) async {
    final l10n = context.l10n;
    if (_busy) return;
    final remote = _publishRemoteFor(snapshot);
    final branch = snapshot.headBranch;
    if (remote == null) return;
    if (branch == null) {
      setState(() {
        _error = const GitRemoteValidationException(
          GitRemoteError.detachedHead,
        );
      });
      return;
    }
    final outcome = await _confirm(
      title: '${l10n.scmRemotePublishTitle} · $branch',
      body: '${l10n.scmRemotePublishConfirmBody}\n$remote',
      confirmLabel: l10n.scmRemotePublish,
    );
    if (outcome == null || !outcome.confirmed || !mounted) return;
    await _run(
      (current) => _service.publishCurrentBranch(
        _root,
        current,
        remote: remote,
        active: () => _isActive() && identical(current, _snapshot),
      ),
    );
  }

  String? _publishRemoteFor(GitRemoteSnapshot snapshot) {
    final wanted = _publishRemote;
    if (wanted != null && snapshot.hasRemote(wanted)) return wanted;
    if (snapshot.hasRemote('origin')) return 'origin';
    return snapshot.remotes.isEmpty ? null : snapshot.remotes.first.name;
  }

  String _describeError(AppLocalizations l10n, Object error) {
    if (error is GitRemoteValidationException) {
      return switch (error.error) {
        GitRemoteError.invalidRoot => l10n.scmRemoteErrInvalidRoot,
        GitRemoteError.notRepository => l10n.scmRemoteErrNotRepository,
        GitRemoteError.invalidName => l10n.scmRemoteErrInvalidName,
        GitRemoteError.noSuchRemote => l10n.scmRemoteErrNoSuchRemote,
        GitRemoteError.noSuchRemoteBranch =>
          l10n.scmRemoteErrNoSuchRemoteBranch,
        GitRemoteError.localBranchExists => l10n.scmRemoteErrLocalBranchExists,
        GitRemoteError.noSuchLocalBranch => l10n.scmRemoteErrNoSuchLocalBranch,
        GitRemoteError.noUpstream => l10n.scmRemoteErrNoUpstream,
        GitRemoteError.detachedHead => l10n.scmRemoteErrDetached,
      };
    }
    if (error is _StaleNotice) return l10n.scmRemoteStale;
    // Transport diagnostics may contain a credential-bearing remote URL.
    return l10n.scmRemoteActionFailed;
  }

  void _onCubitState(GitState state) {
    final root = state.repoRoot;
    if (root == _root) return;
    _root = root;
    _snapshot = null;
    _error = null;
    _publishRemote = null;
    _query = '';
    _search.clear();
    unawaited(_reload());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final media = MediaQuery.sizeOf(context);
    final maxWidth = (media.width - 32).clamp(220.0, 760.0);
    final maxHeight = (media.height - 32).clamp(240.0, 640.0);

    return BlocListener<GitCubit, GitState>(
      bloc: _cubit,
      listener: (context, state) => _onCubitState(state),
      child: Dialog(
        key: const ValueKey<String>('git-remote-dialog'),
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
              _header(context),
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

  Widget _header(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final spacing = context.tpSpacing;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.lg,
        spacing.sm,
        spacing.xs,
        spacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.scmRemoteTitle,
              overflow: TextOverflow.ellipsis,
              style: styles.lgSemiboldSnug,
            ),
          ),
          if (_busy || (_loading && _snapshot == null))
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          TpIconButton(
            key: const ValueKey<String>('git-remote-refresh'),
            icon: Icons.refresh_rounded,
            tooltip: l10n.scmRemoteRefresh,
            compact: true,
            color: cs.onSurfaceVariant,
            enabled: !_busy && !_loading,
            onTap: () => unawaited(_reload()),
          ),
          TpIconButton(
            key: const ValueKey<String>('git-remote-close'),
            icon: Icons.close_rounded,
            tooltip: l10n.scmRemoteClose,
            compact: true,
            color: cs.onSurfaceVariant,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ],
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
      key: const ValueKey<String>('git-remote-error'),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cs.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _describeError(l10n, error),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: styles.xs.copyWith(color: cs.onErrorContainer),
            ),
          ),
          TpIconButton(
            icon: Icons.close_rounded,
            tooltip: l10n.scmRemoteClose,
            compact: true,
            size: 22,
            iconSize: 12,
            color: cs.onErrorContainer,
            onTap: () => setState(() => _error = null),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l10n) {
    final snapshot = _snapshot;
    if (snapshot == null && _loading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (snapshot == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.scmRemoteLoadFailed,
                textAlign: TextAlign.center,
                style: TpTextStyles.of(context).mutedSm,
              ),
              const SizedBox(height: 8),
              TpButton(
                key: const ValueKey<String>('git-remote-retry'),
                variant: TpButtonVariant.outline,
                size: TpControlSize.small,
                onPressed: () => unawaited(_reload()),
                child: Text(l10n.scmRemoteRetry),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: TpInput(
            key: const ValueKey<String>('git-remote-search'),
            controller: _search,
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.scmRemoteSearchHint,
              prefixIcon: const Icon(Icons.search, size: 16),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        Expanded(child: _sections(context, snapshot)),
      ],
    );
  }

  Widget _sections(BuildContext context, GitRemoteSnapshot snapshot) {
    final cs = Theme.of(context).colorScheme;
    final groups = snapshot.groups(query: _query);
    final locals = snapshot.localBranchesFor(query: _query);
    return LayoutBuilder(
      builder: (context, constraints) {
        final remoteSection = _remoteSection(context, snapshot, groups);
        final localSection = _localSection(context, snapshot, locals);
        final publishSection = _publishSection(context, snapshot);
        if (constraints.maxWidth < 460) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
              remoteSection,
              const SizedBox(height: 14),
              localSection,
              const SizedBox(height: 14),
              publishSection,
            ],
          );
        }
        final sideWidth = (constraints.maxWidth * 0.42).clamp(200.0, 280.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [remoteSection],
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: cs.outlineVariant.withValues(alpha: 0.6),
            ),
            SizedBox(
              width: sideWidth,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  localSection,
                  const SizedBox(height: 14),
                  publishSection,
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _sectionHeader(BuildContext context, String title) {
    final styles = TpTextStyles.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        title,
        overflow: TextOverflow.ellipsis,
        style: styles.mutedSm,
      ),
    );
  }

  Widget _hint(BuildContext context, String text) {
    final styles = TpTextStyles.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(text, style: styles.mutedXs),
    );
  }

  Widget _remoteSection(
    BuildContext context,
    GitRemoteSnapshot snapshot,
    List<GitRemoteGroup> groups,
  ) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionHeader(context, l10n.scmRemoteSectionRemote),
        if (snapshot.remotes.isEmpty)
          _hint(context, l10n.scmRemoteNoRemotes)
        else if (groups.isEmpty)
          _hint(context, l10n.scmRemoteNoBranches)
        else
          for (final group in groups) _remoteGroup(context, snapshot, group),
      ],
    );
  }

  Widget _remoteGroup(
    BuildContext context,
    GitRemoteSnapshot snapshot,
    GitRemoteGroup group,
  ) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    return Column(
      key: ValueKey<String>('git-remote-group-${group.remote}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  group.remote,
                  overflow: TextOverflow.ellipsis,
                  style: styles.smSemibold,
                ),
              ),
              TpButton(
                key: ValueKey<String>('git-remote-fetch-${group.remote}'),
                variant: TpButtonVariant.outline,
                size: TpControlSize.small,
                onPressed: _busy ? null : () => unawaited(_fetch(group)),
                child: Text(l10n.scmRemoteFetch),
              ),
            ],
          ),
        ),
        if (group.branches.isEmpty)
          _hint(context, l10n.scmRemoteNoBranches)
        else
          for (final branch in group.branches)
            _remoteBranchRow(context, snapshot, branch),
      ],
    );
  }

  Widget _remoteBranchRow(
    BuildContext context,
    GitRemoteSnapshot snapshot,
    GitRemoteBranch branch,
  ) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final tracked = [
      for (final local in snapshot.localBranches)
        if (local.tracks(branch)) local.name,
    ];
    return Row(
      key: ValueKey<String>('git-remote-branch-${branch.shortName}'),
      children: [
        Icon(Icons.call_split_rounded, size: 13, color: cs.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                branch.name,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: styles.sm,
              ),
              if (tracked.isNotEmpty)
                Text(
                  tracked.join(', '),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: styles.mutedXs,
                ),
            ],
          ),
        ),
        TpIconButton(
          key: ValueKey<String>('git-remote-checkout-${branch.shortName}'),
          icon: Icons.subdirectory_arrow_right_rounded,
          tooltip: l10n.scmRemoteCheckout,
          compact: true,
          enabled: !_busy,
          onTap: () => unawaited(_checkout(branch)),
        ),
      ],
    );
  }

  Widget _localSection(
    BuildContext context,
    GitRemoteSnapshot snapshot,
    List<GitLocalBranch> locals,
  ) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionHeader(context, l10n.scmRemoteSectionLocal),
        if (locals.isEmpty)
          _hint(context, l10n.scmRemoteNoLocalBranches)
        else
          for (final local in locals)
            _localBranchRow(
              context,
              local,
              isCurrent: snapshot.headBranch == local.name,
            ),
      ],
    );
  }

  Widget _localBranchRow(
    BuildContext context,
    GitLocalBranch branch, {
    required bool isCurrent,
  }) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    return Row(
      key: ValueKey<String>('git-remote-local-${branch.name}'),
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      branch.name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: isCurrent ? styles.smSemibold : styles.sm,
                    ),
                  ),
                  if (isCurrent) ...[
                    const SizedBox(width: 6),
                    Text(
                      l10n.scmRemoteCurrent,
                      style: styles.xs.copyWith(color: cs.primary),
                    ),
                  ],
                ],
              ),
              Text(
                branch.upstreamShort ?? l10n.scmRemoteNoUpstream,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: styles.mutedXs,
              ),
            ],
          ),
        ),
        TpIconButton(
          key: ValueKey<String>('git-remote-set-upstream-${branch.name}'),
          icon: Icons.link_rounded,
          tooltip: l10n.scmRemoteSetUpstream,
          compact: true,
          enabled: !_busy,
          onTap: () => unawaited(_setUpstream(branch)),
        ),
        if (branch.hasUpstream)
          TpIconButton(
            key: ValueKey<String>('git-remote-unset-upstream-${branch.name}'),
            icon: Icons.link_off_rounded,
            tooltip: l10n.scmRemoteUnsetUpstream,
            compact: true,
            enabled: !_busy,
            onTap: () => unawaited(_unsetUpstream(branch)),
          ),
      ],
    );
  }

  Widget _publishSection(BuildContext context, GitRemoteSnapshot snapshot) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    final selected = _publishRemoteFor(snapshot);
    final head = snapshot.headBranch;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionHeader(context, l10n.scmRemoteSectionPublish),
        if (snapshot.remotes.isEmpty)
          _hint(context, l10n.scmRemoteNoRemotes)
        else ...[
          if (head == null)
            _hint(context, l10n.scmRemoteDetached)
          else
            Row(
              children: [
                Text(l10n.scmRemoteCurrentBranch, style: styles.mutedXs),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    head,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: styles.smSemibold,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 6),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              key: const ValueKey<String>('git-remote-publish-remote'),
              value: selected,
              isExpanded: true,
              isDense: true,
              items: [
                for (final remote in snapshot.remotes)
                  DropdownMenuItem<String>(
                    value: remote.name,
                    child: Text(
                      remote.name,
                      overflow: TextOverflow.ellipsis,
                      style: styles.sm,
                    ),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _publishRemote = value),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TpButton(
              key: const ValueKey<String>('git-remote-publish'),
              size: TpControlSize.small,
              onPressed: _busy || head == null
                  ? null
                  : () => unawaited(_publish(snapshot)),
              child: Text(l10n.scmRemotePublish),
            ),
          ),
        ],
      ],
    );
  }
}
