import 'package:shared_ui/shared_ui.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/chat_cubit.dart';
import '../../cubits/file_tree_cubit.dart';
import '../../cubits/worktree_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/storage/runtime_context.dart';
import '../../services/search/workspace_search_store.dart';
import '../../services/workspace/workspace_tools_scope.dart';
import '../../utils/workspace/workspace_path_utils.dart';
import '../git/git_source_control_panel.dart';
import 'file_tree_panel.dart';
import 'right_tools_tool_preferences.dart';
import 'search_panel.dart';
import 'tabbed_panel.dart';
import 'tool_view.dart';
import 'workspace_ports_panel.dart';

/// Pokes the shared FS watcher when a session leaves the working set.
class RightToolsWorkingTurnListener extends StatelessWidget {
  const RightToolsWorkingTurnListener({
    required this.onTurnEnd,
    required this.child,
    super.key,
  });

  final VoidCallback onTurnEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _WorkingSetDelta(onTurnEnd: onTurnEnd, child: child);
  }
}

class _WorkingSetDelta extends StatefulWidget {
  const _WorkingSetDelta({required this.onTurnEnd, required this.child});

  final VoidCallback onTurnEnd;
  final Widget child;

  @override
  State<_WorkingSetDelta> createState() => _WorkingSetDeltaState();
}

class _WorkingSetDeltaState extends State<_WorkingSetDelta> {
  Set<String> _previous = const {};

  @override
  void initState() {
    super.initState();
    _previous = context.read<ChatCubit>().state.workingSessionIds;
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<ChatCubit, ChatState>(
      listenWhen: (previous, next) =>
          previous.workingSessionIds != next.workingSessionIds,
      listener: (context, state) {
        final working = state.workingSessionIds;
        if (_previous.difference(working).isNotEmpty) {
          widget.onTurnEnd();
        }
        _previous = working;
      },
      child: widget.child,
    );
  }
}

/// Builds the tabbed tool views with narrow bloc subscriptions.
class RightToolsToolViews extends StatefulWidget {
  const RightToolsToolViews({
    required this.preferences,
    required this.cwd,
    required this.workspaceId,
    required this.toolsScopeId,
    required this.dismissDrawerOnAction,
    required this.fileTreeCubit,
    required this.workContext,
    required this.scope,
    super.key,
  });

  final RightToolsToolPreferences preferences;
  final String cwd;
  final String workspaceId;
  final String toolsScopeId;
  final bool dismissDrawerOnAction;
  final FileTreeCubit fileTreeCubit;
  final RuntimeContext workContext;
  final WorkspaceToolsScopeState scope;

  @override
  State<RightToolsToolViews> createState() => _RightToolsToolViewsState();
}

@immutable
class _RightToolsViewsCacheKey {
  const _RightToolsViewsCacheKey({
    required this.preferences,
    required this.scopeRoots,
    required this.cwd,
    required this.workspaceId,
    required this.toolsScopeId,
  });

  final RightToolsToolPreferences preferences;
  final List<String> scopeRoots;
  final String cwd;
  final String workspaceId;
  final String toolsScopeId;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is _RightToolsViewsCacheKey &&
            preferences == other.preferences &&
            listEquals(scopeRoots, other.scopeRoots) &&
            cwd == other.cwd &&
            workspaceId == other.workspaceId &&
            toolsScopeId == other.toolsScopeId;
  }

  @override
  int get hashCode => Object.hash(
    preferences,
    Object.hashAll(scopeRoots),
    cwd,
    workspaceId,
    toolsScopeId,
  );
}

class _RightToolsToolViewsState extends State<RightToolsToolViews> {
  _RightToolsViewsCacheKey? _cacheKey;
  List<ToolView>? _cachedViews;

  @override
  Widget build(BuildContext context) {
    final cacheKey = _RightToolsViewsCacheKey(
      preferences: widget.preferences,
      scopeRoots: widget.scope.roots,
      cwd: widget.cwd,
      workspaceId: widget.workspaceId,
      toolsScopeId: widget.toolsScopeId,
    );

    if (_cacheKey != cacheKey || _cachedViews == null) {
      _cacheKey = cacheKey;
      _cachedViews = _buildViews(context);
    }

    final panel = TabbedPanel(
      views: _cachedViews!,
      scopeId: widget.toolsScopeId,
    );
    return _WorktreeBranchBar(panel: panel);
  }

  List<ToolView> _buildViews(BuildContext context) {
    final l10n = context.l10n;
    final views = <ToolView>[];
    if (widget.preferences.fileTreeVisible) {
      views.add(
        ToolView(
          icon: Icons.folder_outlined,
          label: l10n.fileTree,
          child: FileTreePanel(
            key: const ValueKey('workspace-file-tree'),
            cubit: widget.fileTreeCubit,
            workContext: widget.workContext,
            workspaceId: widget.workspaceId,
          ),
        ),
      );
    }

    if (widget.preferences.gitVisible) {
      views.add(
        ToolView(
          icon: Icons.account_tree_outlined,
          label: l10n.sourceControl,
          child: GitSourceControlPanel(
            roots: widget.scope.roots,
            workContext: widget.workContext,
            workspaceId: widget.workspaceId,
          ),
        ),
      );
    }

    if (widget.preferences.searchVisible) {
      views.add(
        ToolView(
          icon: Icons.search,
          label: l10n.searchInFilesLabel,
          child: SearchPanel(
            key: const ValueKey('workspace-search'),
            cubit: context.read<WorkspaceSearchStore>().cubitFor(
              widget.workspaceId,
            ),
            workspaceId: widget.workspaceId,
          ),
        ),
      );
    }

    if (widget.preferences.portsVisible) {
      views.add(
        ToolView(
          icon: Icons.lan_outlined,
          label: l10n.portsTitle,
          child: WorkspacePortsPanel(
            key: const ValueKey('workspace-ports'),
            workContext: widget.workContext,
          ),
        ),
      );
    }

    return views;
  }
}

/// Index of the search view in [_buildViews]' output — keep in sync with the
/// view order above (file tree, source control, search, ports). The Ctrl+Shift+F
/// command switches the tabbed panel to this index.
int rightToolsSearchViewIndex(RightToolsToolPreferences preferences) {
  var index = 0;
  if (preferences.fileTreeVisible) index++;
  if (preferences.gitVisible) index++;
  return index;
}

/// Current-worktree branch label above the tool tabs. Subscribes to
/// [WorktreeCubit] itself: the tool views are cached, so the outer build does
/// not re-run when the worktree list changes (e.g. after `git checkout` in
/// the terminal) — only this label needs to repaint.
class _WorktreeBranchBar extends StatelessWidget {
  const _WorktreeBranchBar({required this.panel});

  final Widget panel;

  @override
  Widget build(BuildContext context) {
    final cubit = _maybeWorktreeCubit(context);
    if (cubit == null) return panel;
    return BlocBuilder<WorktreeCubit, WorktreeState>(
      bloc: cubit,
      buildWhen: (previous, next) =>
          _currentBranch(previous) != _currentBranch(next),
      builder: (context, state) {
        final branch = _currentBranch(state);
        if (branch == null) return panel;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WorktreeBreadcrumb(branch: branch),
            Expanded(child: panel),
          ],
        );
      },
    );
  }

  static WorktreeCubit? _maybeWorktreeCubit(BuildContext context) {
    try {
      return context.read<WorktreeCubit>();
    } on Object {
      // [WorktreeCubit] lives under the split pane, not above the right
      // tools host.
      return null;
    }
  }

  static String? _currentBranch(WorktreeState state) {
    if (!state.hasMultipleWorktrees) return null;
    for (final w in state.worktrees) {
      if (workspacePathsEqual(w.path, state.currentWorktreePath)) {
        return w.shortBranch;
      }
    }
    return null;
  }
}

class _WorktreeBreadcrumb extends StatelessWidget {
  const _WorktreeBreadcrumb({required this.branch});

  final String branch;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.account_tree_outlined,
            size: 14,
            color: cs.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              branch,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TpTextStyles.of(
                context,
              ).smSemiboldColored(cs.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
