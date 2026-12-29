import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/widgets/app_toast/app_toast.dart';

import '../../cubits/git_cubit.dart';
import '../../cubits/layout_cubit.dart';
import '../../cubits/workbench/workbench_tab.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/git_status.dart';
import '../../models/layout_preferences.dart';
import '../../services/git/git_command_runner.dart';
import '../../services/git/git_repo_store.dart';
import '../../services/storage/runtime_context.dart';
import '../../services/vcs/vcs_detector.dart';
import 'git_ai_dialog.dart';
import 'git_branch_menu.dart';
import 'git_remote_dialog.dart';
import 'git_change_groups.dart';
import 'git_conflict_dialog.dart';
import 'git_inspect_dialog.dart';
import 'git_pr_dialog.dart';
import 'git_revision_dialog.dart';
import 'git_stash_dialog.dart';
import 'git_review_panel.dart';
import 'git_scm_commit_bar.dart';
import 'git_scm_header.dart';
import 'git_scm_primary_action.dart';
import 'git_scm_tab_bar.dart';
import 'git_view_mode_pill.dart';
import 'svn_repo_section.dart';
import '../../services/workbench/workbench_editor_opener.dart';

part 'git_repository_switcher.dart';

/// VSCode-style "Source Control" panel for the editor workbench right-tools
/// rail.
///
/// A pure view over [GitRepoStore]: the per-root [GitCubit]s live in the store
/// (app-level), so reopening this tab paints the last-known status instantly
/// while [RightToolsPanel]'s poller keeps it fresh. The panel never spawns git
/// itself — switching to it is free.
///
/// Multi-folder workspaces: when more than one [roots] folder is mounted, a
/// repo selector switches which folder's source control is shown (each folder
/// may be its own git repository). A single folder shows it directly.
class GitSourceControlPanel extends StatefulWidget {
  const GitSourceControlPanel({
    required this.roots,
    required this.workContext,
    required this.workspaceId,
    super.key,
  });

  /// Workspace folders (first = primary). Each may be an independent git repo.
  final List<String> roots;

  /// Work-plane context for git commands (ssh/wsl/local).
  final RuntimeContext workContext;

  final String workspaceId;

  @override
  State<GitSourceControlPanel> createState() => _GitSourceControlPanelState();
}

class _GitSourceControlPanelState extends State<GitSourceControlPanel> {
  String? _selectedRoot;

  /// Non-empty workspace folders, primary first.
  List<String> get _roots =>
      widget.roots.where((p) => p.isNotEmpty).toList(growable: false);

  String get _activeRoot {
    final roots = _roots;
    if (roots.isEmpty) return '';
    final selected = _selectedRoot;
    if (selected != null && roots.contains(selected)) return selected;
    return roots.first;
  }

  GitRepoStore get _store => context.read<GitRepoStore>();

  RuntimeContext get _workContext => widget.workContext;

  GitCubit _cubitFor(String root) =>
      _store.cubitFor(root, workContext: _workContext);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final active = _activeRoot;
      if (active.isNotEmpty) _cubitFor(active).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final roots = _roots;
    if (roots.isEmpty) {
      return _GitCenteredHint(
        icon: Icons.source_outlined,
        text: context.l10n.gitNotARepository,
      );
    }
    if (roots.length == 1) {
      return _SvnAwareBody(
        root: roots.first,
        store: _store,
        workContext: _workContext,
        workspaceId: widget.workspaceId,
      );
    }
    final active = _activeRoot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RepoSelector(
          cubitFor: _cubitFor,
          roots: roots,
          selected: active,
          onSelect: (root) {
            setState(() => _selectedRoot = root);
            _cubitFor(root).refresh();
          },
        ),
        Expanded(
          child: _SvnAwareBody(
            key: ValueKey('git-repo:$active'),
            root: active,
            store: _store,
            workContext: _workContext,
            workspaceId: widget.workspaceId,
          ),
        ),
      ],
    );
  }
}

class _GitRepoBody extends StatefulWidget {
  const _GitRepoBody({
    required this.cubit,
    required this.workContext,
    required this.workspaceId,
    super.key,
  });

  final GitCubit cubit;
  final RuntimeContext workContext;
  final String workspaceId;

  @override
  State<_GitRepoBody> createState() => _GitRepoBodyState();
}

class _GitRepoBodyState extends State<_GitRepoBody> {
  GitCubit get _cubit => widget.cubit;

  final _commitController = TextEditingController();
  ScmPanelTab _tab = ScmPanelTab.local;

  @override
  void initState() {
    super.initState();
    _commitController.text = _cubit.state.commitMessage;
  }

  @override
  void dispose() {
    _commitController.dispose();
    super.dispose();
  }

  Future<void> _openDiff(GitFileChange change) async {
    // Match DiffViewer.initialFullContext so the first paint is full-file,
    // without a second git diff + parse after mount.
    final cubit = _cubit;
    final root = cubit.state.repoRoot;
    final diff = await cubit.diff(change, fullContext: true);
    if (!mounted ||
        _cubit != cubit ||
        root != cubit.state.repoRoot ||
        diff == null)
      return;
    final absolutePath = widget.workContext.filesystem.pathContext.join(
      root,
      change.path,
    );
    context.read<WorkbenchEditorOpener>().openDiff(
      workspaceId: widget.workspaceId,
      absolutePath: absolutePath,
      source: change.staged
          ? WorkbenchDiffSource.staged
          : WorkbenchDiffSource.unstaged,
      title: change.path,
      diffText: diff,
      reloadDiff: (ignoreWhitespace, fullContext) async =>
          cubit.isClosed || cubit.state.repoRoot != root
          ? null
          : cubit.diff(
              change,
              ignoreWhitespace: ignoreWhitespace,
              fullContext: fullContext,
            ),
    );
  }

  Future<void> _confirmDiscard(GitFileChange change) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => TpDialog(
        maxWidth: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TpDialogHeader(
              title: l10n.gitDiscardConfirmTitle,
              onClose: () => Navigator.of(ctx).pop(false),
            ),
            const SizedBox(height: 16),
            Text(l10n.gitDiscardConfirmBody(change.path)),
            TpDialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: Text(l10n.gitDiscard),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (mounted && ok == true) {
      await _cubit.discard(change);
    }
  }

  Future<void> _openBranchSheet() async {
    await _cubit.ensureBranches(force: true);
    if (!mounted) return;
    final action = await GitBranchSheet.show(
      context,
      branches: _cubit.state.branches,
      current: _cubit.state.status.branch,
    );
    if (!mounted || action == null) return;
    if (action.checkout != null) {
      await _cubit.checkoutBranch(action.checkout!);
    } else if (action.createName != null) {
      await _cubit.createBranch(action.createName!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _cubit,
      child: BlocConsumer<GitCubit, GitState>(
        listenWhen: (prev, next) =>
            (prev.errorMessage != next.errorMessage &&
                next.errorMessage != null) ||
            prev.commitMessage != next.commitMessage,
        listener: (context, state) {
          if (state.errorMessage != null) {
            AppToast.show(
              context,
              message: state.errorMessage == GitCubit.staleStatus
                  ? context.l10n.scmStatusChanged
                  : context.l10n.gitError(state.errorMessage ?? ''),
              variant: TpToastVariant.error,
            );
          }
          if (_commitController.text != state.commitMessage) {
            _commitController.text = state.commitMessage;
          }
        },
        buildWhen: (prev, next) =>
            prev.gitAvailable != next.gitAvailable ||
            prev.isRepository != next.isRepository ||
            prev.isLoading != next.isLoading,
        builder: (context, state) => _buildShell(context, state),
      ),
    );
  }

  Future<void> _resolveConflicts() async {
    if (_cubit.service.runner is LocalGitCommandRunner) {
      await showGitConflictDialog(context, _cubit);
    } else {
      await showGitCombinedDiff(context, _cubit);
    }
  }

  Future<void> _commitStaged() async {
    await _cubit.commit();
  }

  void _onHeaderCommand(ScmHeaderCommand command) {
    if (!mounted || _cubit.isClosed) return;
    switch (command) {
      case ScmHeaderCommand.conflicts:
        unawaited(_resolveConflicts());
      case ScmHeaderCommand.stash:
        unawaited(showGitStashDialog(context, _cubit));
      case ScmHeaderCommand.revision:
        unawaited(showGitRevisionDialog(context, _cubit));
      case ScmHeaderCommand.inspect:
        unawaited(showGitInspectDialog(context, _cubit));
      case ScmHeaderCommand.pullRequests:
        unawaited(showGitPrDialog(context, _cubit));
      case ScmHeaderCommand.remotes:
        unawaited(showGitRemoteDialog(context, _cubit));
      case ScmHeaderCommand.pullFastForward:
        unawaited(_cubit.pullFastForward());
      case ScmHeaderCommand.push:
        unawaited(_cubit.push());
      case ScmHeaderCommand.publish:
        unawaited(_cubit.publishBranch());
      case ScmHeaderCommand.stageAll:
        unawaited(_cubit.stageAll());
      case ScmHeaderCommand.unstageAll:
        unawaited(_cubit.unstageAll());
      case ScmHeaderCommand.refresh:
        unawaited(_cubit.refresh());
    }
  }

  Widget _buildShell(BuildContext context, GitState state) {
    final l10n = context.l10n;

    if (!state.gitAvailable) {
      return _GitCenteredHint(
        icon: Icons.error_outline,
        text: l10n.gitNotInstalled,
      );
    }
    if (!state.isRepository) {
      if (state.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      return _GitCenteredHint(
        icon: Icons.source_outlined,
        text: l10n.gitNotARepository,
      );
    }

    return Container(
      // No right padding: the changes list runs full-bleed so the overlay
      // scrollbar sits on the panel edge, VS Code-style. Header, tabs, commit
      // box and the action bar re-add their own gutter.
      padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
      child: Builder(
        // Selected (not inside the GitState selectors below) so a mode change
        // repaints this shell without waiting on git state.
        builder: (context) {
          final viewMode = context.select<LayoutCubit, GitChangesViewMode>(
            (c) => c.state.preferences.gitChangesViewMode,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _ScmHeaderHost(
                  onBranchTap: () => unawaited(_openBranchSheet()),
                  onCommand: _onHeaderCommand,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ScmTabBar(
                  tab: _tab,
                  onChanged: (tab) => setState(() => _tab = tab),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: switch (_tab) {
                  ScmPanelTab.local => _buildLocalChanges(context, viewMode),
                  ScmPanelTab.compare => GitReviewPanel(
                    cubit: _cubit,
                    history: false,
                  ),
                  ScmPanelTab.history => GitReviewPanel(
                    cubit: _cubit,
                    history: true,
                  ),
                },
              ),
              if (_tab == ScmPanelTab.local) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _buildBottomBar(context),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Local changes share their view mode with the file tree controls.
  Widget _buildLocalChanges(BuildContext context, GitChangesViewMode viewMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: BlocSelector<GitCubit, GitState, (bool, bool)>(
            selector: (state) =>
                (state.status.hasChanges, state.allChangeFoldersExpanded),
            builder: (context, data) {
              final (hasChanges, allExpanded) = data;
              return Row(
                children: [
                  GitViewModePill(
                    mode: viewMode,
                    onModeChanged: (mode) => unawaited(
                      context.read<LayoutCubit>().setGitChangesViewMode(mode),
                    ),
                  ),
                  const Spacer(),
                  if (hasChanges)
                    TpIconButton(
                      key: const ValueKey('scm-review-changes'),
                      icon: Icons.difference_outlined,
                      compact: true,
                      size: TpIconButton.kCompactSize,
                      tooltip: context.l10n.scmReviewCombinedTitle,
                      onTap: () =>
                          unawaited(showGitCombinedDiff(context, _cubit)),
                    ),
                  if (hasChanges && viewMode == GitChangesViewMode.tree)
                    TpIconButton(
                      icon: allExpanded ? Icons.unfold_less : Icons.unfold_more,
                      compact: true,
                      size: TpIconButton.kCompactSize,
                      tooltip: allExpanded
                          ? context.l10n.treeCollapseAllFolders
                          : context.l10n.treeExpandAllFolders,
                      onTap: _cubit.toggleExpandAllFolders,
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: GitChangeGroups(
            cubit: _cubit,
            viewMode: viewMode,
            onOpenDiff: (change) => unawaited(_openDiff(change)),
            onDiscard: (change) => unawaited(_confirmDiscard(change)),
          ),
        ),
      ],
    );
  }

  /// Fixed bottom commit box plus the single dynamic primary action.
  Widget _buildBottomBar(BuildContext context) {
    final l10n = context.l10n;
    return BlocSelector<GitCubit, GitState, (GitRepoStatus, bool, bool)>(
      selector: (state) =>
          (state.status, state.busy, state.commitMessage.trim().isNotEmpty),
      builder: (context, data) {
        final (status, busy, hasMessage) = data;
        final action = resolveScmPrimaryAction(status);
        final branch = status.branch ?? 'HEAD';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(height: 1),
            const SizedBox(height: 8),
            if (status.hasChanges || hasMessage) ...[
              CallbackShortcuts(
                bindings: {
                  const SingleActivator(
                    LogicalKeyboardKey.enter,
                    control: true,
                  ): _commitStaged,
                  const SingleActivator(LogicalKeyboardKey.enter, meta: true):
                      _commitStaged,
                },
                child: ScmCommitBox(
                  controller: _commitController,
                  hint: l10n.gitCommitMessageHint(branch),
                  onChanged: _cubit.setCommitMessage,
                  onSuggest:
                      !busy &&
                          !status.hasConflicts &&
                          status.staged.isNotEmpty &&
                          _cubit.service.runner is LocalGitCommandRunner
                      ? () => unawaited(showGitAiDialog(context, _cubit))
                      : null,
                ),
              ),
              const SizedBox(height: 8),
            ],
            ScmPrimaryActionBar(
              action: action,
              busy:
                  busy ||
                  (action.kind == ScmPrimaryActionKind.commitStaged &&
                      !hasMessage),
              onResolveConflicts: () => unawaited(_resolveConflicts()),
              onCommit: () => unawaited(_commitStaged()),
              onStageAll: () => unawaited(_cubit.stageAll()),
              onPublish: () => unawaited(_cubit.publishBranch()),
              onPush: () => unawaited(_cubit.push()),
              onPullFastForward: () => unawaited(_cubit.pullFastForward()),
            ),
          ],
        );
      },
    );
  }
}

/// Header selector host: narrows [ScmHeader]'s rebuild scope to the status
/// fields it renders (branch, tracking branch, ahead/behind, busy).
class _ScmHeaderHost extends StatelessWidget {
  const _ScmHeaderHost({required this.onBranchTap, required this.onCommand});

  final VoidCallback onBranchTap;
  final ValueChanged<ScmHeaderCommand> onCommand;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<GitCubit, GitState, (GitRepoStatus, bool)>(
      selector: (state) => (state.status, state.busy || state.isLoading),
      builder: (context, data) {
        final (status, busy) = data;
        return ScmHeader(
          branch: status.branch,
          upstream: status.upstream,
          ahead: status.ahead,
          behind: status.behind,
          busy: busy,
          hasConflicts: status.hasConflicts,
          local:
              context.read<GitCubit>().service.runner is LocalGitCommandRunner,
          canInspect:
              !status.hasConflicts &&
              (status.staged.isNotEmpty ||
                  status.unstaged.any(
                    (c) => c.kind != GitChangeKind.untracked,
                  )),
          onBranchTap: onBranchTap,
          onCommand: onCommand,
          canPullFastForward:
              !busy &&
              !status.hasConflicts &&
              status.upstream != null &&
              status.ahead == 0,
          canPush:
              !busy &&
              !status.hasConflicts &&
              status.upstream != null &&
              status.ahead > 0 &&
              status.behind == 0,
          canPublish:
              !busy &&
              !status.hasConflicts &&
              status.branch != null &&
              status.upstream == null &&
              status.headOid != null,
          canStageAll:
              !busy && !status.hasConflicts && status.unstaged.isNotEmpty,
          canUnstageAll:
              !busy && !status.hasConflicts && status.staged.isNotEmpty,
        );
      },
    );
  }
}

class _GitCenteredHint extends StatelessWidget {
  const _GitCenteredHint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: cs.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TpTextStyles.of(context).smColored(cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
