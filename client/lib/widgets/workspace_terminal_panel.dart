import 'dart:async';
import 'package:shared_ui/shared_ui.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';
import 'package:flutter_alacritty/input/term_mode.dart' show anyMouse;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubits/chat_cubit.dart';
import '../cubits/session_preferences_cubit.dart';
import '../cubits/command_log_cubit.dart';
import '../cubits/layout_cubit.dart';
import '../l10n/l10n_extensions.dart';
import '../models/pane_mode.dart';
import '../models/runtime_target.dart';
import '../models/terminal_split.dart';
import '../models/terminal_surface.dart';
import '../models/workspace_folder.dart';
import '../models/workspace_terminal_session_spec.dart';
import '../pages/command_history/command_history_dialog.dart';
import '../pages/command_log/command_log_dialog.dart';
import '../services/commands/command_bus.dart';
import '../services/commands/content_find_command_registrar.dart';
import '../services/chat/chat_history_scope.dart';
import '../services/chat/workspace_chat_transcript.dart';
import '../services/chat/chat_composer_services.dart';
import '../services/chat/chat_selection.dart';
import '../services/chat/terminal_review_targets.dart';
import '../services/chat/pi_branch.dart';
import '../services/chat/pi_side_question.dart';
import '../services/workbench/workbench_shell_launcher.dart';
import '../services/chat/pi_rpc_chat.dart';
import '../services/commands/terminal_split_command_registrar.dart';
import '../services/cli/sessions/agent_cli_session_service.dart';
import '../services/cli/sessions/agent_cli_sessions.dart';
import '../services/ssh/ssh_profile_connection_coordinator.dart';
import '../services/terminal/terminal_clipboard_image_paste.dart';
import '../services/terminal/terminal_layout_coordinator.dart';
// Prefixed so the host's `applyLayoutPreset` method does not shadow the
// top-level `applyLayoutPreset` function this file also calls.
import '../services/terminal/terminal_layout_presets.dart' as layout_presets;
import '../services/terminal/terminal_theme_mapper.dart';
import '../services/chat/rpc_chat.dart';
import '../services/terminal/terminal_uri_opener.dart';
import '../services/host/host_interactive_shell.dart';
import '../services/terminal/workspace_shell_connector.dart';
import '../services/terminal/workspace_terminal_connect_coordinator.dart';
import '../services/terminal/workspace_terminal_registry.dart';
import '../services/terminal/workspace_terminal_session_ops.dart';
import '../services/workspace/workspace_tools_scope.dart';
import '../theme/workspace_surface_layers.dart';
import '../utils/ui/app_keys.dart';
import 'session_pane_view.dart';
import 'terminal/terminal_layout_toolbar.dart';
import 'terminal/terminal_pane_keys.dart';
import 'terminal/terminal_split_view.dart';
import 'terminal_find_bar.dart';
import '../pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import '../pages/home_workspace/workspace/chat/chat_turn_changes_bar.dart';
import 'workspace_terminal/workspace_terminal_body_kind.dart';
import 'workspace_terminal/workspace_terminal_empty_pane.dart';
import 'workspace_terminal/agent_board.dart';
import 'workspace_terminal/pending_agents.dart';
import 'workspace_terminal/agent_launcher.dart';
import 'workspace_terminal/workspace_terminal_resume_menu.dart';
import 'workspace_terminal/workspace_terminal_view.dart';

/// Debug label for the workspace panel's stable [GlobalKey<TerminalViewState>].
const String kWorkspaceTerminalViewDebugLabel = 'workspace-terminal-view';

/// Lets an outer layout host (e.g. `WorkspaceIdeShell`) bracket PTY resizes of
/// the workspace terminal while a split divider is dragged, without exposing the
/// panel's private [TerminalLayoutCoordinator].
///
/// The panel binds itself on mount and unbinds on dispose; calls before the
/// terminal view registers (or after dispose) are safe no-ops.
class WorkspaceTerminalHoldHandle {
  _WorkspaceTerminalPanelState? _state;

  void _bind(_WorkspaceTerminalPanelState state) => _state = state;

  void _unbind(_WorkspaceTerminalPanelState state) {
    if (identical(_state, state)) _state = null;
  }

  /// Begin holding PTY resizes for the bound terminal (drag start).
  void beginPtyHold() => _state?._beginExternalHold();

  /// End the hold, flushing the final grid to the PTY when [flush] (drag end).
  void endPtyHold({bool flush = true}) =>
      _state?._endExternalHold(flush: flush);

  /// Selects [entryId] as the active terminal tab (no-op if unbound / unknown).
  void selectEntry(String entryId) {
    final state = _state;
    if (state == null) return;
    if (state._group.entryById(entryId) == null) return;
    state._selectEntry(entryId);
  }

  /// Requests keyboard focus on the bound Terminal view (post-frame).
  void requestFocus() => _state?._refocusTerminal();
}

/// IntelliJ-style bottom panel: tab row + shell PTY (not chat agent terminals).
class WorkspaceTerminalPanel extends StatefulWidget {
  const WorkspaceTerminalPanel({
    required this.workspaceId,
    required this.workingDirectory,
    this.holdHandle,
    this.showChrome = true,
    this.onRequestNewTerminal,
    this.activeSurfaceId,
    super.key,
  });

  final String workspaceId;
  final String workingDirectory;

  /// Optional hold bridge so a split-drag in an outer shell can suppress PTY
  /// SIGWINCH thrash across the drag (forwarded to [TerminalLayoutCoordinator]).
  final WorkspaceTerminalHoldHandle? holdHandle;

  /// When false (unified bottom dock), the panel is body-only — no tab strip.
  final bool showChrome;

  /// Empty-launcher CTA; defaults to starting a local shell when null.
  final VoidCallback? onRequestNewTerminal;

  /// When set (unified dock), body follows this surface (split tab) instead of
  /// [group.activeSurface].
  final String? activeSurfaceId;

  @override
  State<WorkspaceTerminalPanel> createState() => _WorkspaceTerminalPanelState();
}

class _WorkspaceTerminalPanelState extends State<WorkspaceTerminalPanel>
    implements TerminalSplitCommandHost {
  WorkspaceTerminalRegistry get _registry =>
      context.read<WorkspaceTerminalRegistry>();
  WorkspaceShellConnector get _connector =>
      context.read<WorkspaceShellConnector>();
  WorkspaceTerminalGroup get _group => _registry.groupFor(widget.workspaceId);

  WorkspaceTerminalConnectCoordinator? _connectCoordinator;
  final _sessionOps = WorkspaceTerminalSessionOps();

  var _bootstrapped = false;
  var _sshReconnectHooked = false;
  StreamSubscription<String>? _sshReconnectSub;

  final _paneKeys = TerminalPaneKeys();

  TerminalLayoutCoordinator? _coordinator;
  final Map<TerminalViewState, PtyResizeHoldTarget> _registeredHoldTargets = {};
  var _registrationScheduled = false;
  final Map<String, int> _lastTerminalThemeFingerprintByEntry = {};
  final _menuOpen = ValueNotifier(false);

  /// Whether the scrollback find bar is shown over the active pane. Search
  /// targets the focused pane's engine/controller.
  bool _findVisible = false;

  /// Split/focus/layout commands are claimed while this panel's subtree holds
  /// focus (several panels are alive offstage; only the focused one wins the
  /// single-handler-per-id [CommandBus]). Disposer unregisters our handlers.
  CommandBus? _splitCommandBus;
  VoidCallback? _splitCommandsDisposer;

  /// Content find (Mod+F) is also claimed on focus, but — unlike the split
  /// commands — released on blur, because the editor pane handles its own
  /// Ctrl/Cmd+F via re-editor and must not race a lingering terminal claim.
  VoidCallback? _contentFindDisposer;

  List<WorkspaceFolder> get _folders =>
      WorkspaceToolsScope.maybeOf(context)?.effectiveFolders ?? const [];

  WorkspaceTerminalConnectCoordinator get _connect => _connectCoordinator ??=
      WorkspaceTerminalConnectCoordinator(connector: _connector);

  @override
  void initState() {
    super.initState();
    widget.holdHandle?._bind(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_sshReconnectHooked) {
      _sshReconnectHooked = true;
      _sshReconnectSub = context
          .read<SshProfileConnectionCoordinator>()
          .sessionReconnectSignals
          .listen(_onSshReconnectSignal);
    }
    if (_bootstrapped) return;
    _bootstrapped = true;
    // Lazy start (Orca-style): never spawn a default shell on mount. Only
    // re-attach engines for sessions that already exist in the registry.
    _reattachExistingEngines();
    _syncActiveSurface();
  }

  @override
  void didUpdateWidget(WorkspaceTerminalPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.holdHandle, widget.holdHandle)) {
      oldWidget.holdHandle?._unbind(this);
      widget.holdHandle?._bind(this);
    }
    if (oldWidget.workingDirectory != widget.workingDirectory ||
        oldWidget.workspaceId != widget.workspaceId) {
      _syncActiveEntryCwd();
    }
    if (oldWidget.activeSurfaceId != widget.activeSurfaceId) {
      _syncActiveSurface();
    }
  }

  final Map<String, TerminalReviewTargetRegistration> _reviewTargets = {};
  final Map<String, WorkspaceTerminalEntry> _reviewTargetEntries = {};

  /// Reconciles the diff-review draft targets with the running terminal panes
  /// of this workspace so a review draft can be staged into a terminal input
  /// line. Chat-view panes register through their transcript pane instead.
  void _syncReviewTargets(AppLocalizations l10n) {
    final live = <String>{};
    for (final entry in _group.entries) {
      if (entry.view != PaneMode.terminal) continue;
      if (entry.session.isDisposed) continue;
      if (!entry.connected || !entry.session.isRunning) continue;
      live.add(entry.id);
      final title = _group.sessionTitle(entry).trim();
      final label = title.isEmpty ? l10n.newPaneModeTerminal : title;
      var existing = _reviewTargets[entry.id];
      if (existing != null &&
          !identical(_reviewTargetEntries[entry.id], entry)) {
        // Same pane id, different entry object: drop the stale registration.
        existing.dispose();
        _reviewTargets.remove(entry.id);
        _reviewTargetEntries.remove(entry.id);
        existing = null;
      }
      if (existing == null) {
        _reviewTargetEntries[entry.id] = entry;
        _reviewTargets[entry.id] = TerminalReviewTargetRegistration(
          workspaceId: widget.workspaceId,
          paneId: terminalReviewPaneId(owner: this, entryId: entry.id),
          label: label,
          sink: () => entry.session.input,
          isAvailable: () =>
              mounted &&
              _group.entryById(entry.id) == entry &&
              entry.view == PaneMode.terminal &&
              entry.connected &&
              entry.session.isRunning &&
              !entry.session.isDisposed,
        )..register();
      } else {
        existing.update(workspaceId: widget.workspaceId, label: label);
      }
    }
    final gone = _reviewTargets.keys.where((id) => !live.contains(id)).toList();
    for (final id in gone) {
      _reviewTargets.remove(id)?.dispose();
      _reviewTargetEntries.remove(id);
    }
  }

  /// Points the group's active surface at the strip-selected surface, so that
  /// split / preset / focus commands act on the visible tab. Deferred to a
  /// post-frame so we never mutate the notifier during build. The setter is a
  /// no-op when already equal.
  void _syncActiveSurface() {
    final forced = widget.activeSurfaceId?.trim();
    if (forced == null || forced.isEmpty) return;
    if (_group.activeSurfaceId == forced) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_group.surfaceById(forced) == null) return;
      _group.activeSurfaceId = forced;
    });
  }

  /// Drag-start hook from an outer split host: hold PTY resizes for this panel's
  /// terminal view(s). No-op until a terminal view has registered.
  void _beginExternalHold() => _coordinator?.beginAllTransactions();

  /// Drag-end hook: release the hold, flushing the final grid to the PTY.
  void _endExternalHold({bool flush = true}) =>
      _coordinator?.endAllTransactions(flush: flush);

  @override
  void dispose() {
    widget.holdHandle?._unbind(this);
    _splitCommandsDisposer?.call();
    _splitCommandsDisposer = null;
    _contentFindDisposer?.call();
    _contentFindDisposer = null;
    unawaited(_sshReconnectSub?.cancel());
    for (final target in _registeredHoldTargets.values) {
      _coordinator?.unregister(target);
    }
    _registeredHoldTargets.clear();
    for (final registration in _reviewTargets.values) {
      registration.dispose();
    }
    _reviewTargets.clear();
    _reviewTargetEntries.clear();
    _coordinator?.dispose();
    _menuOpen.dispose();
    super.dispose();
  }

  /// The surface (split tab) the body should render: the forced one from the
  /// strip when set, else the group's own active surface.
  TerminalSurface? get _activeSurface {
    final forced = widget.activeSurfaceId?.trim();
    if (forced != null && forced.isNotEmpty) {
      final surface = _group.surfaceById(forced);
      if (surface != null) return surface;
    }
    return _group.activeSurface;
  }

  WorkspaceTerminalEntry? get _activeEntry {
    final surface = _activeSurface;
    if (surface != null) {
      final entry = _group.entryById(surface.focusedPaneId);
      if (entry != null) return entry;
    }
    return _group.activeEntry;
  }

  WorkspaceTerminalSessionSpec _defaultSpec(String cwd) =>
      defaultSessionSpecFor(
        cwd: cwd,
        folders: _folders,
        fallbackLocalShell: HostInteractiveShell.defaultExecutable(),
      );

  void _reattachExistingEngines() {
    if (_group.entries.isEmpty) return;
    for (final entry in _group.entries) {
      if (entry.connected && entry.controller.engine == null) {
        entry.controller.attach(entry.session.engine);
      }
    }
    if (mounted) setState(() {});
  }

  void _syncActiveEntryCwd() {
    final cwd = widget.workingDirectory.trim();
    if (cwd.isEmpty) return;
    final active = _activeEntry;
    // No auto-create when the tab is empty — wait for New terminal / Run inject.
    if (active == null) return;
    unawaited(_syncEntryWithWorkspace(active, cwd));
  }

  Future<void> _syncEntryWithWorkspace(
    WorkspaceTerminalEntry entry,
    String cwd,
  ) async {
    if (!entry.followWorkspace) {
      if (entry.cwd == cwd) return;
      entry.cwd = cwd;
      entry.connected = false;
      await _runConnect(entry);
      if (mounted) setState(() {});
      return;
    }

    final newSpec = _defaultSpec(cwd);
    final specChanged = newSpec != entry.spec;
    final cwdChanged = entry.cwd != cwd;
    if (!specChanged && !cwdChanged) return;

    entry.cwd = cwd;
    entry.bumpConnectGeneration();

    if (specChanged) {
      entry.session.dispose();
      entry.spec = newSpec;
      entry.session = _connector.createSession(newSpec);
      entry.titleLabel = await _connector.labelForSpec(newSpec);
      entry.controller.attach(entry.session.engine);
      entry.connected = false;
    } else {
      entry.connected = false;
    }

    await _runConnect(entry);
    if (mounted) setState(() {});
  }

  /// The mode every new pane starts in, from the session settings.
  ///
  /// Read per creation rather than cached: the user can flip the setting in
  /// another window and the next pane honours it without a restart.
  PaneMode get _newPaneMode =>
      context.read<SessionPreferencesCubit>().state.preferences.newPaneMode;

  String get _chatAgentCommand => context
      .read<SessionPreferencesCubit>()
      .state
      .preferences
      .chatAgentCommand;

  Future<void> _addEntry({
    required String cwd,
    required WorkspaceTerminalSessionSpec spec,
    required bool select,
    bool followWorkspace = false,
    AgentCliSessionRecord? resume,
    AgentLaunch? launch,
  }) async {
    await _sessionOps.openEntry(
      launchCli: launch?.mode == PaneMode.terminal,
      profile: launch?.profile,
      resume: resume,
      group: _group,
      connector: _connector,
      connectCoordinator: _connect,
      cwd: cwd,
      spec: spec,
      theme: _terminalTheme(context),
      sshConnectFailedMessage: context.l10n.workspaceTerminalSshConnectFailed,
      select: select,
      followWorkspace: followWorkspace,
      mode: launch?.mode ?? (resume == null ? _newPaneMode : PaneMode.chat),
      chatAgentCommand:
          launch?.command ??
          (resume == null
              ? _chatAgentCommand
              : resume.family.resumeCommand(resume.sessionId)),
      onStateChanged: () {
        if (mounted) setState(() {});
      },
      mounted: () => mounted,
    );
    if (mounted) setState(() {});
  }

  Future<void> _runConnect(WorkspaceTerminalEntry entry) async {
    await _sessionOps.connectEntry(
      group: _group,
      entry: entry,
      connectCoordinator: _connect,
      theme: _terminalTheme(context),
      sshConnectFailedMessage: context.l10n.workspaceTerminalSshConnectFailed,
      onStateChanged: () {
        if (mounted) setState(() {});
      },
      mounted: () => mounted,
    );
  }

  void _onSshReconnectSignal(String profileId) {
    for (final entry in _group.entries) {
      final target = _connector.runtimeTargetFor(entry.spec);
      if (target.kind != RuntimeKind.ssh) continue;
      final pid = target.sshProfileId ?? sshProfileIdOfId(target.id);
      if (pid != profileId) continue;
      if (!entry.connected && !entry.session.isRunning) continue;
      entry.connected = false;
      entry.session.sshMemberSession?.close();
      entry.session.disconnect();
      if (!mounted) return;
      unawaited(_runConnect(entry));
    }
  }

  void _selectEntry(String id) {
    _group.activeId = id;
    final entry = _group.entryById(id);
    if (entry != null &&
        !entry.connected &&
        entry.cwd.trim().isNotEmpty &&
        !entry.session.isDisposed) {
      unawaited(_runConnect(entry));
    }
    setState(() {});
  }

  TerminalTheme _terminalTheme(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final mode = context.select<LayoutCubit, String>(
      (cubit) => cubit.state.preferences
          .resolveColorTheme(platformDark: platformDark)
          .terminalMode,
    );
    final useCustomColors = context.select<LayoutCubit, bool>(
      (cubit) => cubit.state.preferences.useCustomTerminalColors,
    );
    final colorOverrides = context.select<LayoutCubit, Map<String, int>>(
      (cubit) => cubit.state.preferences.terminalColorOverrides,
    );
    return teampilotTerminalTheme(
      cs,
      isDark: isDark,
      mode: mode,
      chrome: WorkspacePageChrome.workspace,
      useCustomColors: useCustomColors,
      colorOverrides: colorOverrides,
    );
  }

  /// Keeps shell PTY engines aligned with [ChatWorkbench] terminal theming.
  void _syncTerminalThemes(TerminalTheme theme) {
    final fp = terminalThemeFingerprint(theme);
    final liveIds = <String>{};
    for (final entry in _group.entries) {
      liveIds.add(entry.id);
      if (entry.session.isDisposed) continue;
      if (_lastTerminalThemeFingerprintByEntry[entry.id] == fp) continue;
      entry.session.applyTerminalTheme(theme);
      _lastTerminalThemeFingerprintByEntry[entry.id] = fp;
    }
    _lastTerminalThemeFingerprintByEntry.removeWhere(
      (id, _) => !liveIds.contains(id),
    );
  }

  /// Diffs the registered hold targets against the currently-mounted pane
  /// states so every pane (including offstage/zoomed-away ones) is held during
  /// a divider drag.
  void _syncTerminalViewRegistration() {
    final coordinator = _coordinator ??= TerminalLayoutCoordinator();
    final live = _paneKeys.mountedStates.toSet();
    final gone = _registeredHoldTargets.keys
        .where((s) => !live.contains(s))
        .toList();
    for (final state in gone) {
      final target = _registeredHoldTargets.remove(state);
      if (target != null) coordinator.unregister(target);
    }
    for (final state in live) {
      if (_registeredHoldTargets.containsKey(state)) continue;
      final target = ptyHoldTargetFor(state);
      coordinator.register(target);
      _registeredHoldTargets[state] = target;
    }
  }

  void _scheduleTerminalViewRegistration() {
    if (_registrationScheduled) return;
    _registrationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _registrationScheduled = false;
      if (mounted) _syncTerminalViewRegistration();
    });
  }

  void _refocusTerminal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = _group.activeId;
      if (id == null) return;
      _paneKeys.stateFor(id)?.requestTerminalFocus();
    });
  }

  Future<void> _showContextMenu(
    BuildContext menuContext,
    WorkspaceTerminalEntry entry,
    Offset globalPosition,
    CellOffset? cellOffset,
  ) async {
    final mloc = MaterialLocalizations.of(menuContext);
    final hasSelection = entry.controller.selectionActive;
    final mouseReporting = anyMouse(entry.session.engine.grid.modeFlags);
    final linkUri = cellOffset != null
        ? entry.session.engine.hyperlinkAt(cellOffset.row, cellOffset.column)
        : null;
    // Only offer per-pane close when this pane shares a split surface with
    // siblings; the last pane of a surface is closed by closing the tab.
    final paneSurface = _group.surfaceForPane(entry.id);
    final canClosePane = (paneSurface?.paneIds.length ?? 0) > 1;
    final isZoomed = _group.activeSurface?.zoomedPaneId != null;
    final specs = <TpActionMenuSpec>[
      if (linkUri != null)
        TpActionMenuSpec.item(
          value: 'openLink',
          icon: Icons.link,
          label: context.l10n.terminalOpenLink,
        ),
      if (linkUri != null) const TpActionMenuSpec.divider(),
      if (hasSelection && ChatSelection.hasTargetsFor(widget.workspaceId))
        TpActionMenuSpec.item(
          value: 'addToChat',
          icon: Icons.add_comment_outlined,
          label: menuContext.l10n.chatSelectionAdd,
        ),
      TpActionMenuSpec.item(
        value: 'copy',
        icon: Icons.content_copy,
        label: (!hasSelection && mouseReporting)
            ? menuContext.l10n.terminalCopySelectHint
            : mloc.copyButtonLabel,
        enabled: hasSelection,
      ),
      TpActionMenuSpec.item(
        value: 'paste',
        icon: Icons.content_paste,
        label: mloc.pasteButtonLabel,
      ),
      TpActionMenuSpec.item(
        value: 'selectAll',
        icon: Icons.select_all,
        label: mloc.selectAllButtonLabel,
      ),
      const TpActionMenuSpec.divider(),
      TpActionMenuSpec.item(
        value: 'splitRight',
        icon: Icons.splitscreen_outlined,
        label: menuContext.l10n.workspaceTerminalSplitRight,
      ),
      TpActionMenuSpec.item(
        value: 'splitDown',
        icon: Icons.horizontal_split_outlined,
        label: menuContext.l10n.workspaceTerminalSplitDown,
      ),
      const TpActionMenuSpec.divider(),
      TpActionMenuSpec.item(
        value: 'zoom',
        icon: isZoomed ? Icons.zoom_in_map : Icons.zoom_out_map,
        label: isZoomed
            ? menuContext.l10n.workspaceTerminalUnzoomPane
            : menuContext.l10n.workspaceTerminalZoomPane,
      ),
      if (canClosePane)
        TpActionMenuSpec.item(
          value: 'closePane',
          icon: Icons.close,
          label: menuContext.l10n.workspaceTerminalClosePane,
        ),
      const TpActionMenuSpec.divider(),
      TpActionMenuSpec.item(
        value: 'clear',
        icon: Icons.clear_all,
        label: menuContext.l10n.workspaceTerminalClearScreen,
      ),
      TpActionMenuSpec.item(
        value: 'search',
        icon: Icons.search,
        label: menuContext.l10n.workspaceTerminalSearch,
      ),
    ];

    String? selected;
    _menuOpen.value = true;
    try {
      selected = await showTpActionMenuFromSpecs<String>(
        context: menuContext,
        globalPosition: globalPosition,
        popUpAnimationStyle: const AnimationStyle(duration: Duration.zero),
        specs: specs,
      );
    } finally {
      if (mounted) _menuOpen.value = false;
    }
    if (!menuContext.mounted) return;
    _refocusTerminal();
    switch (selected) {
      case 'openLink':
        if (linkUri != null) {
          await TerminalUriOpener.open(linkUri, workingDirectory: entry.cwd);
        }
      case 'paste':
        await TerminalClipboardImagePaste().paste(
          engine: entry.session.engine,
          controller: entry.controller,
          sink: entry.session.input,
          target: entry.session.runtimeTarget,
          behavior: entry.session.pathDropBehavior,
        );
      case 'addToChat':
        await ChatSelection.addFromMenu(
          context: menuContext,
          workspaceId: widget.workspaceId,
          text: entry.controller.readSelectionText() ?? '',
          globalPosition: globalPosition,
        );
      case 'copy':
        final text = entry.controller.readSelectionText();
        if (text != null && text.isNotEmpty) {
          await Clipboard.setData(ClipboardData(text: text));
        }
      case 'selectAll':
        final grid = entry.session.engine.grid;
        if (grid.rows > 0 && grid.columns > 0) {
          entry.controller.selectionStart(0, 0, false, 0);
          entry.controller.selectionUpdate(
            grid.rows - 1,
            grid.columns - 1,
            false,
          );
        }
      case 'splitRight':
        await _splitActiveSurface(SplitAxis.vertical);
      case 'splitDown':
        await _splitActiveSurface(SplitAxis.horizontal);
      case 'zoom':
        _group.toggleZoom();
        if (mounted) setState(() {});
      case 'clear':
        entry.session.engine.clearHistory();
      case 'search':
        _openFind();
      case 'closePane':
        // Removes just this pane; its sibling collapses to fill the freed
        // space (see removePane in terminal_split.dart).
        _group.removeEntry(entry.id);
        if (mounted) setState(() {});
      default:
        break;
    }
  }

  void _startDefaultTerminal() {
    final dir = widget.workingDirectory.trim();
    if (dir.isEmpty) return;
    unawaited(
      _addEntry(
        cwd: dir,
        spec: _defaultSpec(dir),
        followWorkspace: true,
        select: true,
      ),
    );
  }

  void _onEmptyNewTerminal() {
    final custom = widget.onRequestNewTerminal;
    if (custom != null) {
      custom();
      return;
    }
    _startDefaultTerminal();
  }

  /// Split-toolbar row above the active surface. Shown regardless of
  /// [WorkspaceTerminalPanel.showChrome] (the real hosts pass `false`).
  Widget _buildLayoutToolbar(TerminalSurface surface) {
    return TerminalLayoutToolbar(
      onSplitRight: () => unawaited(_splitActiveSurface(SplitAxis.vertical)),
      onSplitDown: () => unawaited(_splitActiveSurface(SplitAxis.horizontal)),
      onApplyPreset: (preset) => unawaited(_applyLayoutPreset(preset)),
      onEqualize: _equalizeActiveSurface,
      onToggleZoom: () {
        _group.toggleZoom();
        if (mounted) setState(() {});
      },
      pendingAgents: PendingAgents(
        group: _group,
        registry: _registry.chatTranscripts,
      ),
      onLaunchAgent: () async {
        final entry = _activeEntry;
        if (entry == null) return;
        final launch = await chooseAgent(
          context,
          context.read<SessionPreferencesCubit>(),
          AgentBoard(group: _group, registry: _registry.chatTranscripts),
          _connector.runtimeTargetFor(entry.spec).kind == RuntimeKind.local,
        );
        if (!mounted || entry != _activeEntry || launch == null) return;
        await _addEntry(
          cwd: paneSessionDirectory(
            entry,
            _connector.runtimeTargetFor(entry.spec),
          ),
          spec: entry.spec,
          select: true,
          launch: launch,
        );
      },
      onShowCommandLog: showCommandLog,
      onShowAgentSessions: (position) =>
          unawaited(_showAgentSessionsMenu(position)),
      isZoomed: surface.zoomedPaneId != null,
      terminalView: _activeEntry?.view == PaneMode.terminal,
      onSelectView: _activeEntry == null ? null : _selectView,
    );
  }

  Future<bool> _openPiBranch({
    required PiRpcChat rpc,
    required WorkspaceTerminalEntry entry,
    required String sourceSession,
    required String? newId,
    required bool Function() current,
  }) async {
    if (!current() ||
        newId == null ||
        newId == sourceSession ||
        rpc.transcript.value.sessionId != sourceSession) {
      return false;
    }
    final record = AgentCliSessionRecord(
      family: AgentCliFamily.pi,
      sessionId: newId,
    );
    if (!record.canResume) return false;
    await _addEntry(
      cwd: rpc.directory,
      spec: entry.spec,
      select: true,
      resume: record,
      launch: (
        command: NativeChatCommand.pi.setting,
        mode: PaneMode.chat,
        profile: entry.profile,
      ),
    );
    return true;
  }

  /// A single reader and action handler are shared with the paired phone.
  Widget _buildChatPane(
    WorkspaceTerminalEntry entry, {
    required Color foreground,
    required Color background,
  }) {
    final transcript = _registry.chatTranscripts.forChatPane(
      entry,
      sessions: context.read<AgentCliSessionService>(),
      targetFor: _connector.runtimeTargetFor,
      reopenSsh: _connector.openSshSession,
    );
    final changes = transcript.changes?.controller;
    final target = _connector.runtimeTargetFor(entry.spec);
    final templates = ChatComposerServices(widget.workspaceId);
    final sessions = context.read<AgentCliSessionService>();
    final rpc = transcript.rpc;
    bool current() =>
        mounted &&
        _group.entryById(entry.id) == entry &&
        _registry.chatTranscripts[entry.id] == transcript &&
        entry.view == PaneMode.chat;
    final piLocal = rpc is PiRpcChat && target.kind == RuntimeKind.local
        ? rpc
        : null;
    bool canBranch() {
      final value = piLocal!.transcript.value;
      return current() &&
          value.sessionId != null &&
          value.controls?.ready == true &&
          value.controls?.dialog == null &&
          !value.busy;
    }

    Future<bool> openBranch(String? id) {
      final value = piLocal!.transcript.value;
      return _openPiBranch(
        rpc: piLocal,
        entry: entry,
        sourceSession: value.sessionId!,
        newId: id,
        current: () => canBranch() && current(),
      );
    }

    return ColoredBox(
      color: background,
      child: ChatTranscriptPane(
        transcript: transcript.transcript,
        idle: rpc is PiRpcChat ? rpc.idle : null,
        workspaceId: widget.workspaceId,
        label: entry.titleLabel,
        searchFiles: (query) => ChatComposerServices.search(
          sessions,
          target,
          rpc?.directory ?? paneSessionDirectory(entry, target),
          query,
          active: current,
        ),
        listTemplates: templates.templates,
        saveTemplate: (item) => templates.save(item, active: current),
        onTemplateUsed: (scope, id) =>
            templates.markUsed(scope, id, active: current),
        sideQuestion: piLocal == null
            ? null
            : (sid, ticket, question) async {
                if (!current()) return false;
                final registry = _registry;
                final group = _group;
                final id = await openPiSideQuestion(
                  registry: registry,
                  launcher: context.read<WorkbenchShellLauncher>(),
                  connector: _connector,
                  sessions: sessions,
                  paneId: entry.id,
                  ticket: ticket,
                  sessionId: sid,
                  question: question,
                  active: () =>
                      identical(registry.locatePane(entry.id)?.$1, group),
                );
                return id != null;
              },
        fork: piLocal != null
            ? () async {
                if (!canBranch()) return false;
                final sid = piLocal.transcript.value.sessionId!;
                final id = await clonePiBranch(
                  target: target,
                  directory: piLocal.directory,
                  sessionId: sid,
                  environment: entry.profile?.environment,
                );
                if (piLocal.transcript.value.sessionId != sid) return false;
                return openBranch(id);
              }
            : null,
        listForkMessages: piLocal != null
            ? () async {
                if (!canBranch()) return null;
                final sid = piLocal.transcript.value.sessionId!;
                final messages = await listPiForkMessages(
                  target: target,
                  directory: piLocal.directory,
                  sessionId: sid,
                  environment: entry.profile?.environment,
                );
                if (piLocal.transcript.value.sessionId != sid) return null;
                return messages;
              }
            : null,
        forkFrom: piLocal != null
            ? (String entryId) async {
                if (!canBranch()) return false;
                final sid = piLocal.transcript.value.sessionId!;
                final id = await forkPiBranch(
                  target: target,
                  directory: piLocal.directory,
                  sessionId: sid,
                  entryId: entryId,
                  environment: entry.profile?.environment,
                );
                if (piLocal.transcript.value.sessionId != sid) return false;
                return openBranch(id);
              }
            : null,
        changes: changes == null
            ? null
            : ChatTurnChangesBar(
                state: changes.state,
                onRefresh: changes.refresh,
                maxRows: 200,
                foreground: foreground,
                background: background,
              ),
        key: ValueKey(entry.id),
        canSend: transcript.rpc != null || entry.session.transportReadyForIo,
        agentStarting:
            entry.startsAgent ||
            AgentCliFamily.fromCommand(
                  entry.commandTracker?.active?.command ?? '',
                ) !=
                null,
        foreground: foreground,
        background: background,
        onAction: (action, value, requestId) => _registry.chatTranscripts
            .perform(entry, action, value, requestId: requestId),
      ),
    );
  }

  /// Opens the resumable agent-CLI sessions menu anchored at the toolbar
  /// button, scoped to the focused pane's runtime target and directory.
  Future<void> _showAgentSessionsMenu(Offset globalPosition) async {
    final entry = _activeEntry;
    if (entry == null) return;
    final target = _connector.runtimeTargetFor(entry.spec);
    final directory = paneSessionDirectory(entry, target);
    if (directory.trim().isEmpty) return;
    final service = context.read<AgentCliSessionService>().forProfile(
      entry.profile?.environment,
    );
    if (entry.view == PaneMode.chat) {
      final group = _group;
      final folders = chatHistoryFolders(
        target: target,
        directory: directory,
        workspaceId: widget.workspaceId,
        workspaces: context.read<ChatCubit?>()?.state.workspaces ?? const [],
        openPanes: [
          for (final owner in _registry.groups)
            for (final pane in owner.entries)
              if (_connector.runtimeTargetFor(pane.spec).id == target.id &&
                  pane.profile?.name == entry.profile?.name)
                (
                  workspaceId: owner.workspaceId,
                  directory: paneSessionDirectory(pane, target),
                ),
        ],
      );
      final choice = await pickChatHistory(
        context,
        folders: folders,
        service: service,
        target: target,
        profile: entry.profile?.name,
      );
      if (!mounted ||
          group != _group ||
          entry != _activeEntry ||
          choice == null) {
        return;
      }
      final selected = choice.record;
      final nativeCodex =
          selected.family == AgentCliFamily.codex &&
          NativeChatCommand.parse(entry.chatAgentCommand) ==
              NativeChatCommand.codex;
      await _addEntry(
        cwd: choice.folder.directory,
        spec: entry.spec,
        select: true,
        resume: selected,
        launch: (
          command: selected.family == AgentCliFamily.pi
              ? NativeChatCommand.pi.setting
              : nativeCodex
              ? NativeChatCommand.codex.setting
              : service.resumeCommandFor(selected),
          mode: PaneMode.chat,
          profile: entry.profile,
        ),
      );
      return;
    }
    await showWorkspaceTerminalResumeMenu(
      context: context,
      globalPosition: globalPosition,
      service: service,
      target: target,
      directory: directory,
      onRun: (command) {
        if (mounted &&
            identical(entry, _activeEntry) &&
            entry.view == PaneMode.terminal) {
          _writeToActivePane(command, submit: true);
        }
      },
    );
  }

  void _selectView(PaneMode view) {
    final entry = _activeEntry;
    if (entry == null || entry.view == view) return;
    _findVisible = false;
    _group.setPaneView(entry.id, view);
    if (view == PaneMode.terminal) _refocusTerminal();
  }

  /// Resolves the cwd a new split pane inherits from the currently focused
  /// pane, falling back to the workspace working directory. Mirrors how the
  /// new-terminal path resolves cwd.
  String _cwdForNewPane() {
    final focused = _activeEntry?.cwd.trim();
    if (focused != null && focused.isNotEmpty) return focused;
    return widget.workingDirectory.trim();
  }

  /// Splits the active surface along [axis] (vertical = split right, horizontal
  /// = split down), anchored on the focused pane. No-op without an active
  /// surface or a resolvable cwd. Returns the new entry, or null.
  Future<WorkspaceTerminalEntry?> _splitActiveSurface(SplitAxis axis) async {
    final surface = _group.activeSurface;
    if (surface == null) return null;
    final cwd = _cwdForNewPane();
    if (cwd.isEmpty) return null;
    final entry = await _sessionOps.openPaneInSurface(
      group: _group,
      connector: _connector,
      connectCoordinator: _connect,
      surfaceId: surface.id,
      axis: axis,
      anchorPaneId: _group.activeId,
      cwd: cwd,
      spec: _defaultSpec(cwd),
      theme: _terminalTheme(context),
      sshConnectFailedMessage: context.l10n.workspaceTerminalSshConnectFailed,
      mode: _newPaneMode,
      chatAgentCommand: _chatAgentCommand,
      onStateChanged: () {
        if (mounted) setState(() {});
      },
      mounted: () => mounted,
    );
    if (mounted) setState(() {});
    return entry;
  }

  /// Rebuilds the active surface into [preset]'s shape, spawning any deficit
  /// panes first (sequentially, so ids are deterministic). Lossless: no live
  /// pane is destroyed.
  Future<void> _applyLayoutPreset(
    layout_presets.TerminalLayoutPreset preset,
  ) async {
    final initial = _group.activeSurface;
    if (initial == null) return;
    final deficit =
        layout_presets.presetSlotCount(preset) - initial.paneIds.length;
    for (var i = 0; i < deficit; i++) {
      await _splitActiveSurface(SplitAxis.vertical);
      if (!mounted) return;
    }
    final surface = _group.activeSurface;
    if (surface == null) return;
    final surfaceId = surface.id;
    void apply() {
      final s = _group.surfaceById(surfaceId);
      if (s == null) return;
      _group.updateSurface(
        layout_presets.applyLayoutPreset(s, preset, paneIds: s.paneIds),
      );
    }

    final coordinator = _coordinator;
    if (coordinator != null) {
      await coordinator.runLayoutTransaction(() async => apply());
    } else {
      apply();
    }
    if (mounted) setState(() {});
  }

  /// Resets every split ratio on the active surface to 0.5.
  void _equalizeActiveSurface() {
    final surface = _group.activeSurface;
    if (surface == null) return;
    final surfaceId = surface.id;
    void apply() {
      final s = _group.surfaceById(surfaceId);
      if (s == null) return;
      _group.updateSurface(s.copyWith(root: equalize(s.root)));
    }

    final coordinator = _coordinator;
    if (coordinator != null) {
      coordinator.runLayoutTransactionSync(apply);
    } else {
      apply();
    }
    if (mounted) setState(() {});
  }

  /// Shows the scrollback find bar over the active pane.
  void _openFind() {
    if (_findVisible) return;
    setState(() => _findVisible = true);
  }

  /// Hides the find bar and clears any active search highlight.
  void _closeFind() {
    _activeEntry?.controller.searchClear();
    if (!_findVisible) return;
    setState(() => _findVisible = false);
  }

  /// Closes the focused pane via the group's single removal path. No-op when
  /// the group holds its last pane.
  void _closeActivePane() {
    if (!_group.canCloseActivePane) return;
    final id = _group.activeId;
    if (id == null) return;
    _group.removeEntry(id);
    if (mounted) setState(() {});
  }

  /// Claims the terminal split/focus/layout commands for this panel when its
  /// subtree gains focus. Re-registering fresh handlers (disposing the previous
  /// claim first) makes the focused panel win the single-handler-per-id bus,
  /// even after another panel had claimed the ids.
  void _claimSplitCommands() {
    final bus = _splitCommandBus ??= context.read<CommandBus>();
    _splitCommandsDisposer?.call();
    _splitCommandsDisposer = registerTerminalSplitCommands(bus, this);
  }

  /// Claims/releases content find (Mod+F) for this panel's terminal. Claim on
  /// focus, release on blur (identity-guarded, so a stale release never
  /// clobbers another surface's claim).
  void _setContentFindClaim(bool active) {
    if (active) {
      if (_contentFindDisposer != null) return;
      final bus = _splitCommandBus ??= context.read<CommandBus>();
      _contentFindDisposer = claimContentFindCommand(bus, _openFind);
    } else {
      _contentFindDisposer?.call();
      _contentFindDisposer = null;
    }
  }

  @override
  void splitRight() => unawaited(_splitActiveSurface(SplitAxis.vertical));

  @override
  void splitDown() => unawaited(_splitActiveSurface(SplitAxis.horizontal));

  @override
  void focusNextPane() {
    final surface = _group.activeSurface;
    if (surface == null) return;
    final target = nextLeaf(surface.root, surface.focusedPaneId);
    if (target != null) _selectEntry(target);
  }

  @override
  void focusPrevPane() {
    final surface = _group.activeSurface;
    if (surface == null) return;
    final target = prevLeaf(surface.root, surface.focusedPaneId);
    if (target != null) _selectEntry(target);
  }

  @override
  void focusPaneInDirection(PaneDirection direction) {
    final surface = _group.activeSurface;
    final activeId = _group.activeId;
    if (surface == null || activeId == null) return;
    final target = paneInDirection(surface.root, activeId, direction);
    if (target != null) _selectEntry(target);
  }

  @override
  void toggleZoom() {
    if (_group.activeSurface == null) return;
    _group.toggleZoom();
    if (mounted) setState(() {});
  }

  @override
  void togglePaneView() => _selectView(
    _activeEntry?.view == PaneMode.chat ? PaneMode.terminal : PaneMode.chat,
  );

  @override
  void equalizePanes() => _equalizeActiveSurface();

  @override
  void closeActivePane() => _closeActivePane();

  @override
  void applyLayoutPreset(layout_presets.TerminalLayoutPreset preset) =>
      unawaited(_applyLayoutPreset(preset));

  /// Opens the command log window. Insert / run target the focused pane's PTY
  /// through the session's existing input controller — no new write path.
  @override
  void showCommandLog() {
    unawaited(
      showCommandLogDialog(
        context,
        cubit: context.read<CommandLogCubit>(),
        onInsert: (command) => _writeToActivePane(command, submit: false),
        onRun: (command) => _writeToActivePane(command, submit: true),
      ),
    );
  }

  /// Opens the command history picker for the focused pane. Same insert / run
  /// path as the command log; the picker is scoped to this pane's history.
  @override
  void showCommandHistory() {
    final entry = _activeEntry;
    unawaited(
      showCommandHistoryDialog(
        context,
        cubit: context.read<CommandLogCubit>(),
        paneId: entry?.id,
        paneLabel: entry?.titleLabel,
        onInsert: (command) => _writeToActivePane(command, submit: false),
        onRun: (command) => _writeToActivePane(command, submit: true),
      ),
    );
  }

  /// Writes [command] to the focused pane, with a trailing `\r` when [submit].
  void _writeToActivePane(String command, {required bool submit}) {
    final entry = _activeEntry;
    if (entry == null || !entry.session.transportReadyForIo) return;
    entry.session.input.writeToPty(submit ? '$command\r' : command);
    _refocusTerminal();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _group,
    builder: (context, _) => _buildPanel(context),
  );

  Widget _buildPanel(BuildContext context) {
    final l10n = context.l10n;
    final cwd = widget.workingDirectory.trim();
    final active = _activeEntry;
    final theme = _terminalTheme(context);
    _syncTerminalThemes(theme);
    _syncReviewTargets(l10n);
    final terminalBackground = Color(0xFF000000 | theme.background);
    final terminalForeground = Color(0xFF000000 | theme.foreground);
    final bodyKind = resolveWorkspaceTerminalBodyKind(
      workingDirectory: cwd,
      hasActiveEntry: active != null,
    );

    final Widget terminalBody;
    switch (bodyKind) {
      case WorkspaceTerminalBodyKind.noWorkingDirectory:
        terminalBody = Center(
          child: Text(
            l10n.workspaceTerminalNoWorkingDirectory,
            style: TpTextStyles.of(
              context,
            ).smColored(terminalForeground.withValues(alpha: 0.65)),
          ),
        );
      case WorkspaceTerminalBodyKind.emptyLauncher:
        terminalBody = WorkspaceTerminalEmptyPane(
          foreground: terminalForeground,
          onNewTerminal: _onEmptyNewTerminal,
        );
      case WorkspaceTerminalBodyKind.activeSession:
        final activeEntry = active!;
        final surface =
            _activeSurface ??
            _group.surfaceForPane(activeEntry.id) ??
            _group.activeSurface;
        if (surface == null) {
          terminalBody = const SizedBox.shrink();
          break;
        }
        _paneKeys.prune(_group.entries.map((e) => e.id).toSet());
        final splitView = TerminalSplitView(
          surface: surface,
          paneKeys: _paneKeys,
          coordinator: _coordinator ??= TerminalLayoutCoordinator(),
          focusBorderColor: Theme.of(context).colorScheme.primary,
          paneBuilder: (paneContext, paneId, key, isFocused) {
            final entry = _group.entryById(paneId);
            if (entry == null) return const SizedBox.shrink();
            final chat = entry.view == PaneMode.chat;
            return SessionPaneView(
              key: ValueKey(entry.id),
              chat: chat,
              child: chat
                  ? _buildChatPane(
                      entry,
                      foreground: terminalForeground,
                      background: terminalBackground,
                    )
                  : WorkspaceTerminalView(
                      entry: entry,
                      theme: theme,
                      terminalViewKey: key,
                      siblings: _group.entries,
                      workspaceId: widget.workspaceId,
                      onContextMenu: (position, cell) =>
                          _showContextMenu(context, entry, position, cell),
                    ),
            );
          },
          onSurfaceChanged: (s) => _group.updateSurface(s),
          // Every pointer-down in a pane reports focus; skip the rebuild when
          // that pane already has it.
          onPaneFocused: (paneId) {
            if (_group.activeId == paneId) return;
            _selectEntry(paneId);
          },
        );
        final paneArea = Stack(
          children: [
            Positioned.fill(child: splitView),
            if (_findVisible && activeEntry.view == PaneMode.terminal)
              Positioned(
                left: 8,
                right: 8,
                top: 8,
                child: TerminalFindBar(
                  // Keyed to the active pane so switching panes rebuilds the
                  // bar against the new engine/controller.
                  key: ValueKey('find-${activeEntry.id}'),
                  engine: activeEntry.session.engine,
                  controller: activeEntry.controller,
                  searchLabel: l10n.terminalFind,
                  noResultsLabel: l10n.terminalFindNoResults,
                  onClose: _closeFind,
                ),
              ),
          ],
        );
        terminalBody = TerminalFindShortcuts(
          findVisible: _findVisible && activeEntry.view == PaneMode.terminal,
          onFindNext: () => activeEntry.controller.searchNext(),
          onFindPrevious: () => activeEntry.controller.searchPrev(),
          onCloseFind: _closeFind,
          child: Column(
            children: [
              _buildLayoutToolbar(surface),
              const TpSeparator(),
              Expanded(child: paneArea),
            ],
          ),
        );
    }

    if (bodyKind == WorkspaceTerminalBodyKind.activeSession && cwd.isNotEmpty) {
      _scheduleTerminalViewRegistration();
    }

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (hasFocus) {
        if (hasFocus) _claimSplitCommands();
        _setContentFindClaim(hasFocus);
      },
      child: ColoredBox(
        key: AppKeys.workspaceTerminalPanel,
        color: terminalBackground,
        child: terminalBody,
      ),
    );
  }
}
