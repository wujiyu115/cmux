import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';

import '../../cubits/chat_cubit.dart';
import '../../cubits/layout_cubit.dart';
import '../../cubits/workbench/workbench_cubit.dart';
import '../../cubits/workbench/workbench_tab.dart';
import '../../models/pane_mode.dart';
import '../../models/workspace_folder.dart';
import '../../models/workspace_terminal_session_spec.dart';
import '../host/host_interactive_shell.dart';
import '../chat/rpc_chat.dart';
import '../chat/agent_profile.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import '../terminal/terminal_theme_for_launch.dart';
import '../terminal/workspace_shell_connector.dart';
import '../terminal/workspace_terminal_connect_coordinator.dart';
import '../terminal/workspace_terminal_registry.dart';
import '../terminal/workspace_terminal_session_ops.dart';

/// Closed set of launches shared by the desktop picker and paired devices.
/// Never pass a wire value directly to a shell.
typedef TabLaunch = ({PaneMode mode, String command, bool launchCli});

TabLaunch resolveTabLaunch(String id) {
  if (id == 'terminal') {
    return (mode: PaneMode.terminal, command: '', launchCli: false);
  }
  final cli = id.startsWith('cli:');
  final agent = NativeChatCommand.values.byName(cli ? id.substring(4) : id);
  return (
    mode: cli ? PaneMode.terminal : PaneMode.chat,
    command: cli ? agent.executable : agent.setting,
    launchCli: cli,
  );
}

/// Outcome of a create-or-focus shell command (e.g. [CommandIds.togglePanel]).
enum WorkbenchShellToggleAction { selectExisting, createDefault }

/// Pure plan for focusing an existing shell tab or creating a default one.
class WorkbenchShellTogglePlan {
  const WorkbenchShellTogglePlan._({
    required this.workspaceId,
    required this.action,
    this.existing,
  });

  factory WorkbenchShellTogglePlan.select({
    required String workspaceId,
    required WorkbenchTabId existing,
  }) => WorkbenchShellTogglePlan._(
    workspaceId: workspaceId,
    action: WorkbenchShellToggleAction.selectExisting,
    existing: existing,
  );

  factory WorkbenchShellTogglePlan.create({required String workspaceId}) =>
      WorkbenchShellTogglePlan._(
        workspaceId: workspaceId,
        action: WorkbenchShellToggleAction.createDefault,
      );

  final String workspaceId;
  final WorkbenchShellToggleAction action;
  final WorkbenchTabId? existing;
}

/// Resolves whether [togglePanel] should select an existing shell or create one.
///
/// Returns null when [workspaceId] is empty (no active workspace).
WorkbenchShellTogglePlan? resolveWorkbenchShellToggle({
  required String workspaceId,
  required WorkbenchTabId? Function(String workspaceId) resolveMostRecentShell,
}) {
  final id = workspaceId.trim();
  if (id.isEmpty) return null;
  final existing = resolveMostRecentShell(id);
  if (existing != null) {
    return WorkbenchShellTogglePlan.select(workspaceId: id, existing: existing);
  }
  return WorkbenchShellTogglePlan.create(workspaceId: id);
}

/// Context-less create/focus path for workspace shell tabs (commands + strip).
///
/// Active workspace comes from [ChatCubit.tabStore.activeWorkspaceId] (the
/// title-bar tab key; equals [Workspace.workspaceId] for normal workspace
/// pages). Terminal registry groups use the same id as [tabScopeId].
class WorkbenchShellLauncher {
  WorkbenchShellLauncher({
    required WorkbenchCubit workbench,
    required ChatCubit chat,
    required WorkspaceTerminalRegistry registry,
    required WorkspaceShellConnector connector,
    required LayoutCubit layout,
    WorkspaceTerminalSessionOps? sessionOps,
    String Function()? fallbackLocalShell,
    Brightness Function()? platformBrightness,
    String Function()? sshConnectFailedMessage,
    PaneMode Function()? newPaneMode,
    String Function()? chatAgentCommand,
  }) : _workbench = workbench,
       _chat = chat,
       _registry = registry,
       _connector = connector,
       _layout = layout,
       _sessionOps = sessionOps ?? WorkspaceTerminalSessionOps(),
       _fallbackLocalShell =
           fallbackLocalShell ?? HostInteractiveShell.defaultExecutable,
       _platformBrightness =
           platformBrightness ??
           (() =>
               SchedulerBinding.instance.platformDispatcher.platformBrightness),
       _sshConnectFailedMessage =
           sshConnectFailedMessage ?? (() => 'SSH connect failed'),
       _newPaneMode = newPaneMode ?? (() => PaneMode.terminal),
       _chatAgentCommand = chatAgentCommand ?? (() => '');

  final WorkbenchCubit _workbench;
  final ChatCubit _chat;
  final WorkspaceTerminalRegistry _registry;
  final WorkspaceShellConnector _connector;
  final LayoutCubit _layout;

  /// Mode a freshly created workspace shell starts in, and the command a chat
  /// pane runs. Injected so this service never reaches into a cubit's context.
  final PaneMode Function() _newPaneMode;
  final String Function() _chatAgentCommand;
  final WorkspaceTerminalSessionOps _sessionOps;
  final String Function() _fallbackLocalShell;
  final Brightness Function() _platformBrightness;
  final String Function() _sshConnectFailedMessage;

  /// Focus most-recent shell, or open a default local/SSH/WSL shell for cwd.
  Future<void> focusOrCreateDefaultShell() async {
    final workspaceId = _chat.tabStore.activeWorkspaceId.trim();
    final plan = resolveWorkbenchShellToggle(
      workspaceId: workspaceId,
      resolveMostRecentShell: _workbench.resolveMostRecentShell,
    );
    if (plan == null) return;

    if (plan.action == WorkbenchShellToggleAction.selectExisting) {
      final existing = plan.existing;
      if (existing != null) {
        _workbench.select(plan.workspaceId, existing);
      }
      return;
    }

    final workspace = _chat.state.workspaces
        .where((w) => w.workspaceId == plan.workspaceId)
        .firstOrNull;
    final cwd = workspace?.firstFolderPath.trim() ?? '';
    if (cwd.isEmpty) return;

    final folders = workspace?.folders ?? const <WorkspaceFolder>[];
    final spec = defaultSessionSpecFor(
      cwd: cwd,
      folders: folders,
      fallbackLocalShell: _fallbackLocalShell(),
    );
    await openAndSelect(
      workspaceId: plan.workspaceId,
      tabScopeId: plan.workspaceId,
      cwd: cwd,
      spec: spec,
    );
  }

  /// Opens a fresh default shell for an arbitrary [workspaceId] (not necessarily
  /// the active one) and returns its entry. Used by remote pairing activation to
  /// bring a workspace terminal live headlessly. Returns null when the workspace
  /// is unknown or has no primary directory.
  Future<WorkspaceTerminalEntry?> openDefaultShellForWorkspace(
    String workspaceId, {
    String? launch,
  }) async {
    final id = workspaceId.trim();
    if (id.isEmpty) return null;
    final workspace = _chat.state.workspaces
        .where((w) => w.workspaceId == id)
        .firstOrNull;
    final cwd = workspace?.firstFolderPath.trim() ?? '';
    if (cwd.isEmpty) return null;
    final folders = workspace?.folders ?? const <WorkspaceFolder>[];
    final spec = defaultSessionSpecFor(
      cwd: cwd,
      folders: folders,
      fallbackLocalShell: _fallbackLocalShell(),
    );
    return openAndSelect(
      workspaceId: id,
      tabScopeId: id,
      cwd: cwd,
      spec: spec,
      launch: launch,
    );
  }

  /// Opens [spec] via [WorkspaceTerminalSessionOps.openEntry], then ensures and
  /// selects the matching workbench shell tab (snappy UX ahead of sync).
  Future<WorkspaceTerminalEntry?> openAndSelect({
    required String workspaceId,
    required String tabScopeId,
    required String cwd,
    required WorkspaceTerminalSessionSpec spec,
    TerminalTheme? theme,
    String? sshConnectFailedMessage,
    bool followWorkspace = true,
    String? launch,
    AgentProfile? profile,
    AgentCliSessionRecord? resume,
    VoidCallback? onStateChanged,
    bool Function()? mounted,
  }) async {
    final trimmedCwd = cwd.trim();
    if (trimmedCwd.isEmpty) return null;

    final group = _registry.groupFor(tabScopeId);
    final choice = launch == null ? null : resolveTabLaunch(launch);
    if (resume != null && !resume.canResume) return null;
    final entry = await _sessionOps.openEntry(
      group: group,
      connector: _connector,
      connectCoordinator: WorkspaceTerminalConnectCoordinator(
        connector: _connector,
      ),
      cwd: trimmedCwd,
      spec: spec,
      theme:
          theme ??
          resolveTerminalThemeFromLayout(
            preferences: _layout.state.preferences,
            platformBrightness: _platformBrightness(),
          ),
      sshConnectFailedMessage:
          sshConnectFailedMessage ?? _sshConnectFailedMessage(),
      select: true,
      followWorkspace: followWorkspace,
      profile: profile,
      resume: resume,
      launchCli: choice?.launchCli ?? false,
      mode: choice?.mode ?? (resume != null ? PaneMode.chat : _newPaneMode()),
      chatAgentCommand:
          choice?.command ??
          (resume != null
              ? resume.family.resumeCommand(resume.sessionId)
              : _chatAgentCommand()),
      onStateChanged: onStateChanged,
      mounted: mounted,
    );

    // Strip tabs are keyed by surface; `openEntry` (addEntry) wraps the new pane
    // in a fresh single-pane surface, so resolve that surface's id.
    final surfaceId = group.surfaceForPane(entry.id)?.id ?? entry.id;
    final tab = WorkbenchTabId.shell(surfaceId);
    _workbench.ensureTab(workspaceId, tab);
    _workbench.select(workspaceId, tab);
    return entry;
  }
}
