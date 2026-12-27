import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';
import 'package:flutter_alacritty/links/terminal_link_provider.dart';

import '../cli/cli_executable_validator.dart';
import '../cli/cli_invocation.dart';
import 'terminal_path_drop_behavior.dart';
import '../session/launch_command_builder.dart';
import '../ssh/ssh_member_session.dart';
import '../../cubits/agent_attention_cubit.dart';
import 'pending_user_message.dart';
import 'pty_launch_environment.dart';
import 'shell_command_tracker.dart';
import 'terminal_input_controller.dart';
import 'terminal_launch_controller.dart';
import 'terminal_mirror_arbitrator.dart';
import 'terminal_mirror_takeover.dart';
import '../pairing/recent_pty_buffer.dart';
import 'terminal_osc_notification_bridge.dart';
import 'terminal_scrollback_recorder.dart';
import 'terminal_scrollback_store.dart';
import 'terminal_screen_probe_controller.dart';
import 'terminal_session_link_providers.dart';
import 'terminal_transport_starter.dart';
import 'terminal_user_input_pipeline.dart';
import 'terminal_activity_tracker.dart';
import '../../models/workspace_shell_launch_plan.dart';
import '../workspace_dnd/runtime_target.dart';
import '../../utils/logging/logger.dart';
import 'terminal_theme_mapper.dart';

export 'terminal_color_scheme_report.dart' show stripColorSchemeReport;
export 'terminal_input_controller.dart';
export 'terminal_screen_probe_controller.dart';
export 'terminal_transport_starter.dart' show TransportStarter;

/// Session state: engine, connection lifecycle, links, and turn tracking.
///
/// PTY **operations** (write, paste, submit) go through [input]; grid **probes**
/// through [probe]. Composes controllers per SRP / ISP.
class TerminalSession {
  TerminalSession({
    required this.executable,
    this.validateLaunch = true,
    this.usesRemoteTransport = false,
    this.parseExecutable = true,
    this.startupDeadline = const Duration(seconds: 15),
    this.spawnDeadline = const Duration(minutes: 3),
    this.confirmFallback = const Duration(milliseconds: 150),
    TransportStarter? transportStarter,
    int scrollbackLines = 10000,
    TerminalTheme? terminalTheme,
    RuntimeTarget? runtimeTarget,
    TerminalLaunchController? launchController,
    TerminalUserInputPipeline? inputPipeline,
    TerminalInputController? inputController,
    TerminalScreenProbeController? probeController,
    TerminalSessionLinkProviders? linkProviders,
    TerminalScrollbackStore? scrollbackStore,
    String? scrollbackKey,
    bool persistScrollback = true,
    int? scrollbackPersistMaxBytes,
    Duration scrollbackReplayTimeout = const Duration(milliseconds: 400),
    Duration mirrorDesktopRestoreDelay = kMirrorDesktopRestoreDelay,
    Timer Function(Duration duration, void Function() callback)?
    mirrorRestoreTimerFactory,
  }) : _scrollbackLines = scrollbackLines,
       _mirrorDesktopRestoreDelay = mirrorDesktopRestoreDelay,
       _mirrorRestoreTimerFactory = mirrorRestoreTimerFactory,
       _runtimeTarget = runtimeTarget,
       _scrollbackStore = scrollbackStore,
       _scrollbackKey = scrollbackKey,
       _persistScrollback = persistScrollback,
       _scrollbackPersistMaxBytes =
           scrollbackPersistMaxBytes ?? kDefaultScrollbackPersistBytes,
       engine = TerminalEngine(
         config: terminalTheme == null
             ? TerminalConfig.defaults().copyWith(
                 scrolling: TerminalConfig.defaults().scrolling.copyWith(
                   history: scrollbackLines,
                 ),
               )
             : terminalConfigFromTheme(
                 terminalTheme,
                 scrollbackLines: scrollbackLines,
               ),
         // Local Windows shells run behind ConPTY; SSH/WSL are handled by
         // their own PTY semantics (SSH uses a Unix remote).
         conpty: Platform.isWindows && !usesRemoteTransport,
       ),
       activityTracker =
           launchController?.activityTracker ?? TerminalActivityTracker(),
       _inputPipeline = inputPipeline ?? TerminalUserInputPipeline(),
       _linkProvidersHolder = linkProviders {
    _terminalTheme = terminalTheme;
    _launch =
        launchController ??
        TerminalLaunchController(
          engine: engine,
          activityTracker: activityTracker,
          defaultExecutable: executable,
          startupDeadline: startupDeadline,
          spawnDeadline: spawnDeadline,
          confirmFallback: confirmFallback,
          validateLaunch: validateLaunch,
          transportStarter: transportStarter,
          scrollbackLines: scrollbackLines,
          terminalTheme: () => _terminalTheme,
          scrollbackReplayTimeout: scrollbackReplayTimeout,
        );
    probe = probeController ?? TerminalScreenProbeController(engine: engine);
    input =
        inputController ??
        TerminalInputController(
          launch: _launch,
          onTurnStart: markUserTurnStarted,
          defaultFullscreenSettleDelay: _defaultFullscreenSettleDelay,
        );
    _wireLaunchCallbacks();
    _wireEngineOutput();
    // Desktop layout pushes must yield while a phone owns the shared grid.
    _launch.desktopPtyResizeSuppressed = () => _mirrorArbiter.phoneOwnsGrid;
  }

  final int _scrollbackLines;
  final Duration _mirrorDesktopRestoreDelay;
  final Timer Function(Duration duration, void Function() callback)?
  _mirrorRestoreTimerFactory;
  TerminalTheme? _terminalTheme;

  final TerminalScrollbackStore? _scrollbackStore;
  final String? _scrollbackKey;
  final bool _persistScrollback;
  final int _scrollbackPersistMaxBytes;
  String? _boundScrollbackKey;

  final String executable;
  final bool validateLaunch;
  final bool usesRemoteTransport;
  final bool parseExecutable;
  final Duration startupDeadline;

  /// Budget for the PTY spawn itself. Much longer than [startupDeadline]:
  /// WSL process-creation saturation stalls `CreateProcessW` for tens of
  /// seconds while the spawn still eventually succeeds.
  final Duration spawnDeadline;
  final Duration confirmFallback;

  final TerminalEngine engine;
  final TerminalActivityTracker activityTracker;

  /// PTY writes and full-screen input injection.
  late final TerminalInputController input;

  /// Mirror-grid reads for automation ACK.
  late final TerminalScreenProbeController probe;

  late final TerminalLaunchController _launch;
  final TerminalUserInputPipeline _inputPipeline;
  final TerminalSessionLinkProviders? _linkProvidersHolder;
  TerminalSessionLinkProviders? _linkProviders;

  bool _userTurnActive = false;
  bool get userTurnActive => _userTurnActive;
  void markUserTurnStarted() {
    _userTurnActive = true;
    activityTracker.latchTurnQuietBaseline();
  }

  void markUserTurnIdle() => _userTurnActive = false;

  // ---- Input origin (desktop keyboard vs paired phone) ------------------
  // Bark pushes only make sense for turns the user started from their phone;
  // if the last input came from the desktop keyboard the user is at the desk
  // and a push would be noise. Desktop keystrokes flow TerminalView →
  // engine.output → _wireEngineOutput (local origin); phone keystrokes flow
  // pairing InputFrame → writeRemoteInput (remote origin).
  DateTime? _lastLocalInputAt;
  DateTime? _lastRemoteInputAt;

  /// Whether the most recent user input on this session came from a paired
  /// phone rather than the desktop's own terminal view. Ties (none yet, or
  /// equal timestamps) count as local: pushing without evidence of phone use
  // is the noisy direction.
  bool get lastInputWasRemote {
    final local = _lastLocalInputAt;
    final remote = _lastRemoteInputAt;
    if (remote == null) return false;
    if (local == null) return true;
    return remote.isAfter(local);
  }

  SshMemberSession? sshMemberSession;

  Map<String, String>? _extraEnvironment;
  Map<String, String>? _ptyEnvironment;
  StreamSubscription<Uint8List>? _engineOutputSubscription;

  final ValueNotifier<TerminalMirrorTakeover?> _mirrorTakeover =
      ValueNotifier<TerminalMirrorTakeover?>(null);

  late final TerminalMirrorArbitrator _mirrorArbiter = TerminalMirrorArbitrator(
    pushPtyResize: _launch.onTerminalPtyResize,
    restoreDelay: _mirrorDesktopRestoreDelay,
    timerFactory: _mirrorRestoreTimerFactory,
  );

  /// Non-null while at least one phone mirrors this terminal; the desktop pane
  /// listens to yield the grid (banner + read-only) until every phone leaves.
  ValueListenable<TerminalMirrorTakeover?> get mirrorTakeover =>
      _mirrorTakeover;

  /// Whether a mirroring phone currently owns the shared PTY grid, so the
  /// desktop must neither push SIGWINCH nor overwrite the pending grid.
  bool get mirrorOwnsGrid => _mirrorArbiter.phoneOwnsGrid;

  /// Whether a desktop-size restore is waiting out the grace window after the
  /// last phone left.
  bool get hasPendingMirrorDesktopRestore =>
      _mirrorArbiter.hasPendingDesktopRestore;

  void _publishMirrorTakeover() {
    final next = _mirrorArbiter.takeover;
    final current = _mirrorTakeover.value;
    if (next == null && current == null) return;
    if (next != null &&
        current != null &&
        next.viewers == current.viewers &&
        next.cols == current.cols &&
        next.rows == current.rows &&
        next.inputOwnedByPhone == current.inputOwnedByPhone) {
      return;
    }
    _mirrorTakeover.value = next;
  }

  /// A phone began mirroring: bumps the viewer refcount and cancels any
  /// pending desktop-size restore (a quick A→B→A tab switch).
  void attachMirror() {
    _mirrorArbiter.attach(desktopCols: viewWidth, desktopRows: viewHeight);
    _publishMirrorTakeover();
  }

  /// A phone stopped mirroring (unsubscribe, host PTY end, or dropped link).
  /// Clears the takeover as soon as the last viewer leaves; the desktop grid is
  /// pushed back after a grace window (cancelled by a re-subscribe).
  void detachMirror() {
    _mirrorArbiter.detach();
    _publishMirrorTakeover();
  }

  /// The desktop pane reported its own grid. Pushes immediately when the
  /// desktop owns the PTY; only remembered as the restore baseline while a
  /// phone holds it.
  void onTerminalPtyResize(int columns, int rows) {
    final push = _mirrorArbiter.desktopResize(columns, rows);
    if (push) _launch.onTerminalPtyResize(columns, rows);
    _publishMirrorTakeover();
  }

  /// A mirroring phone reported its own grid. Ignored with no viewers, after an
  /// explicit input release, or with an unusable grid.
  void onMirrorPtyResize(int columns, int rows) {
    if (!_mirrorArbiter.mirrorResize(columns, rows)) return;
    _launch.onTerminalPtyResize(columns, rows);
    _publishMirrorTakeover();
  }

  /// Explicitly releases the phone's input right (and the phone-driven grid)
  /// back to the desktop while phones may still be attached.
  void releaseMirrorInput() {
    final grid = _mirrorArbiter.releaseInput();
    if (grid != null) _launch.onTerminalPtyResize(grid.cols, grid.rows);
    _publishMirrorTakeover();
  }

  String _launchCwd = '';
  RuntimeTarget? _runtimeTarget;

  RuntimeTarget get runtimeTarget => _runtimeTarget ?? _localRuntimeTarget('');

  TerminalPathDropBehavior _pathDropBehavior =
      TerminalPathDropBehavior.defaultFor(usesFullScreenInput: false);
  TerminalPathDropBehavior get pathDropBehavior => _pathDropBehavior;

  static RuntimeTarget _localRuntimeTarget(String workingDirectory) =>
      Platform.isWindows
      ? RuntimeTarget.localWindows(workingDirectory: workingDirectory)
      : RuntimeTarget.localPosix(workingDirectory: workingDirectory);

  Duration _defaultFullscreenSettleDelay() =>
      (_runtimeTarget?.namespace.isSsh ?? false)
      ? const Duration(milliseconds: 500)
      : TerminalInputController.fullScreenSubmitDelay;

  List<TerminalLinkProvider> get linkProviders =>
      (_linkProviders ??=
              _linkProvidersHolder ??
              TerminalSessionLinkProviders(engine: engine))
          .build(_launchCwd);

  Stream<PendingUserMessage> get parkedUserSubmissions =>
      _inputPipeline.parkedUserSubmissions;

  bool isUnreadParkedMessage(String id) =>
      _inputPipeline.isUnreadParkedMessage(id);

  bool get isDisposed => _launch.isDisposed;
  int get viewWidth => _launch.pendingViewportCols;
  int get viewHeight => _launch.pendingViewportRows;
  bool get isRunning => _launch.isRunning;
  bool get isConnecting => _launch.isConnecting;
  bool get isConnected => _launch.isConnected;
  bool get transportReadyForIo => _launch.transportReadyForIo;

  /// Local PTY process id when the session transport exposes one.
  int? get pid => _launch.pid;

  void _wireLaunchCallbacks() {
    _launch.writeToDisplay = _writeDisplayNotice;
    _launch.onConfirmedRunning = () => _userTurnActive = false;
  }

  void _wireEngineOutput() {
    _engineOutputSubscription?.cancel();
    _engineOutputSubscription = engine.output.listen((data) {
      final forward = _inputPipeline.transformEngineToPty(data);
      if (forward.isNotEmpty) {
        _lastLocalInputAt = DateTime.now();
        _launch.writeToPty(forward);
      }
    });
  }

  void _writeDisplayNotice(String text) =>
      _launch.feedPtyBytes(Uint8List.fromList(utf8.encode(text)));

  /// Appends synthetic text to the terminal display (not the child PTY).
  void write(String text) => _writeDisplayNotice(text);

  void applyTerminalTheme(TerminalTheme theme) {
    _terminalTheme = theme;
    // Always reconfigure so idle shells match the workbench card before connect
    // and stay aligned when layout terminal theme prefs change.
    engine.reconfigure(
      terminalConfigFromTheme(theme, scrollbackLines: _scrollbackLines),
    );
  }

  /// Raw screen-byte fan-out for pairing mirrors (zero cost when unsubscribed).
  Stream<Uint8List> get mirrorOutput => _launch.mirrorOutput;

  /// Recent screen bytes for snapshot-on-subscribe; null until [mirrorOutput].
  RecentPtyBuffer? get recentBuffer => _launch.recentBuffer;

  /// Persisted scrollback recorder bound to this pane, if any.
  TerminalScrollbackRecorder? get scrollbackRecorder =>
      _launch.scrollbackRecorder;

  /// Persist the buffered scrollback now (also flushed automatically on
  /// threshold and dispose).
  Future<void> flushScrollback() => _launch.flushScrollback();

  /// Drop the saved scrollback for this pane; later output starts fresh.
  Future<void> clearScrollback() => _launch.clearScrollback();

  /// Clear this pane and its replay buffers without writing to the shell.
  Future<void> clearTerminal() => _launch.clearTerminal();

  /// Coarse machine label folded into the scrollback key so a WSL / SSH pane
  /// never replays a local shell's history for the same directory.
  static String _launchKind({required bool usesSsh, required bool usesWsl}) {
    if (usesSsh) return 'ssh';
    if (usesWsl) return 'wsl';
    return Platform.isWindows ? 'windows' : 'posix';
  }

  /// Binds (or reuses) the scrollback recorder for this launch. Reuses the
  /// same key across reconnects so the recorder — and its replayed history —
  /// stays put.
  void _bindScrollbackForLaunch({
    required String executable,
    required String workingDirectory,
    required String runtimeKind,
  }) {
    if (!_persistScrollback) return;
    final store = _scrollbackStore ?? defaultTerminalScrollbackStore();
    if (store == null) return;
    final key = terminalScrollbackKey(
      explicitKey: _scrollbackKey,
      executable: executable,
      workingDirectory: workingDirectory,
      runtimeKind: runtimeKind,
    );
    if (key == _boundScrollbackKey && _launch.scrollbackRecorder != null) {
      return;
    }
    _boundScrollbackKey = key;
    _launch.bindScrollbackRecorder(
      TerminalScrollbackRecorder(
        key: key,
        store: store,
        maxBytes: _scrollbackPersistMaxBytes,
        maxLines: _scrollbackLines.clamp(
          kMinScrollbackPersistLines,
          kDefaultScrollbackPersistLines,
        ),
      ),
    );
  }

  /// Whether this pane's program currently wants a hardware cursor drawn.
  ///
  /// Surfaced for the pairing host: a mirror replays raw PTY bytes into a fresh
  /// engine, and the `CSI ?25l` a full-screen program sends at startup has
  /// usually fallen out of the retained snapshot window by then. The host reads
  /// the truth from here and prepends a resync — see `terminalModeResync`.
  bool get cursorVisible => engine.grid.cursorVisible;

  /// Writes raw bytes from a remote pairing client straight into the child PTY.
  void writeRemoteInput(Uint8List data) {
    _lastRemoteInputAt = DateTime.now();
    _launch.writeToPty(data);
  }

  @visibleForTesting
  void onViewportResize(int columns, int rows) =>
      _launch.onViewportResize(columns, rows);

  /// Starts the session shell in [workingDirectory].
  ///
  /// Unlike [connectWorkspaceShell] this installs the session input pipeline,
  /// so first/every-line hooks (session auto-title, touch) fire.
  void connect({
    required String workingDirectory,
    List<String> arguments = const [],
    Map<String, String>? extraEnvironment,
    VoidCallback? onProcessStarted,
    void Function(String message)? onProcessFailed,
    VoidCallback? onProcessExited,
    void Function(String line)? onFirstUserLineSubmitted,
    void Function(String line)? onEveryUserLineSubmitted,
    String? executableOverride,
  }) {
    if (isDisposed) return;
    _prepareConnect(
      workingDirectory: workingDirectory,
      onProcessStarted: onProcessStarted,
      onProcessFailed: onProcessFailed,
      onProcessExited: onProcessExited,
    );

    final effectiveExecutable =
        (executableOverride != null && executableOverride.trim().isNotEmpty)
        ? executableOverride.trim()
        : executable;
    final invocation = parseExecutable
        ? CliInvocation.fromExecutable(effectiveExecutable)
        : CliInvocation(executable: effectiveExecutable);

    if (!(_runtimeTarget?.namespace.isSsh ?? false)) {
      _runtimeTarget = invocation.usesWsl
          ? RuntimeTarget.wsl(workingDirectory: workingDirectory)
          : _localRuntimeTarget(workingDirectory);
    }
    final ptyWorkingDirectory = LaunchCommandBuilder.workingDirectoryForProcess(
      workingDirectory,
      useWslPaths: invocation.usesWsl,
    );
    final normalizedEnvironment =
        LaunchCommandBuilder.normalizeEnvironmentForCli(
          extraEnvironment,
          useWslPaths: invocation.usesWsl,
        );
    _extraEnvironment = normalizedEnvironment;
    final sshRemote = _runtimeTarget?.namespace.isSsh ?? false;
    _ptyEnvironment = PtyLaunchEnvironment.buildPtyEnvironment(
      _extraEnvironment,
      themeBackground: _terminalTheme?.background,
      inheritHostEnvironment: !sshRemote,
    );

    final launchArgs = invocation.withArgs(
      arguments,
      environment: _extraEnvironment,
    );

    if (!_validateBeforeSpawn(invocation.executable, ptyWorkingDirectory)) {
      return;
    }

    appLogger.d(
      '--------------------------------\n'
      'Starting transport:\n'
      '--------------------------------\n'
      'Executable: ${invocation.executable},\n'
      'Arguments: ${launchArgs.join(' ')},\n'
      'WorkingDirectory: $ptyWorkingDirectory,\n'
      'Environment: ${normalizedEnvironment?.entries.map((e) => '${e.key}=${e.value}').join(', ')}\n'
      '--------------------------------\n',
    );

    _inputPipeline.install(
      onFirstUserLineSubmitted: onFirstUserLineSubmitted,
      onEveryUserLineSubmitted: onEveryUserLineSubmitted,
      onTurnStart: markUserTurnStarted,
      forwardsColorScheme: true,
    );

    _launch.onProcessStarted = onProcessStarted;
    _launch.onProcessFailed = onProcessFailed;
    _launch.onProcessExited = onProcessExited;
    _bindScrollbackForLaunch(
      executable: invocation.executable,
      workingDirectory: ptyWorkingDirectory,
      runtimeKind: _launchKind(
        usesSsh: _runtimeTarget?.namespace.isSsh ?? false,
        usesWsl: invocation.usesWsl,
      ),
    );
    _launch.beginStartup(invocation.executable);
    _launch.spawnTransport(
      executable: invocation.executable,
      args: launchArgs,
      cwd: ptyWorkingDirectory,
      environment: _ptyEnvironment,
      cols: viewWidth,
      rows: viewHeight,
    );
  }

  void _prepareConnect({
    required String workingDirectory,
    VoidCallback? onProcessStarted,
    void Function(String message)? onProcessFailed,
    VoidCallback? onProcessExited,
  }) {
    if (_launch.isRunning || _launch.isConnecting) {
      disconnect();
    }
    _launchCwd = workingDirectory;
    _invalidateLinkProviders();
    _launch.onProcessStarted = onProcessStarted;
    _launch.onProcessFailed = onProcessFailed;
    _launch.onProcessExited = onProcessExited;
  }

  bool _validateBeforeSpawn(String executable, String workingDirectory) {
    if (!validateLaunch) return true;
    final validationError = CliExecutableValidator.validateLaunchSyncFast(
      executable: executable,
      workingDirectory: workingDirectory,
    );
    if (validationError != null) {
      _launch.failLaunch(validationError);
      return false;
    }
    return true;
  }

  void connectWorkspaceShell({
    required WorkspaceShellLaunchPlan plan,
    VoidCallback? onProcessStarted,
    void Function(String message)? onProcessFailed,
    VoidCallback? onProcessExited,
  }) {
    if (isDisposed) return;
    _prepareConnect(
      workingDirectory: plan.workingDirectory,
      onProcessStarted: onProcessStarted,
      onProcessFailed: onProcessFailed,
      onProcessExited: onProcessExited,
    );
    _runtimeTarget = plan.usesRemoteTransport
        ? const RuntimeTarget.ssh()
        : (plan.useWslPaths
              ? RuntimeTarget.wsl()
              : _localRuntimeTarget(plan.workingDirectory));
    // Empty stays null so panes that report no agent status keep the exact
    // pre-existing launch env (this path is shared by every workspace pane).
    _extraEnvironment = plan.environment.isEmpty ? null : plan.environment;
    _ptyEnvironment = PtyLaunchEnvironment.buildPtyEnvironment(
      _extraEnvironment,
      themeBackground: _terminalTheme?.background,
      inheritHostEnvironment: plan.inheritHostEnvironment,
    );

    // PATH lookup for bare executable names must NOT run here: the sync
    // validator spawns `where.exe` with Process.runSync on the UI thread, and
    // under WSL process-creation saturation that CreateProcess blocked the
    // main isolate for 20-60+ s (new-terminal freeze). The launch controller
    // re-validates asynchronously (isolate-backed) in _startTransport.
    if (!plan.usesRemoteTransport &&
        !_validateBeforeSpawn(plan.executable, plan.workingDirectory)) {
      return;
    }

    _inputPipeline.installWorkspaceShell();
    _bindScrollbackForLaunch(
      executable: plan.executable,
      workingDirectory: plan.workingDirectory,
      runtimeKind: _launchKind(
        usesSsh: plan.usesRemoteTransport,
        usesWsl: plan.useWslPaths,
      ),
    );
    _launch.beginStartup(plan.executable);
    _launch.spawnTransport(
      executable: plan.executable,
      args: plan.arguments,
      cwd: plan.workingDirectory,
      environment: _ptyEnvironment,
      cols: viewWidth,
      rows: viewHeight,
    );
  }

  void disconnect() {
    _launch.disconnect();
    _ptyEnvironment = null;
    _inputPipeline.clear();
    _userTurnActive = false;
  }

  /// Cursor seats only: observe live OSC titles for permission attention.
  void bindCursorTitleAttention({
    required String sessionId,
    required String memberId,
    required AgentAttentionCubit attention,
    required bool Function() skipPermissions,
  }) {
    _launch.bindCursorTitleAttention(
      sessionId: sessionId,
      memberId: memberId,
      attention: attention,
      skipPermissions: skipPermissions,
    );
  }

  /// Route this session's OSC 9/99/777 notifications into [bridge].
  void bindOscNotifications(TerminalOscNotificationBridge bridge) {
    _launch.bindOscNotifications(bridge);
  }

  /// Route this session's OSC 133 command boundaries into [tracker].
  void bindCommandTracker(ShellCommandTracker tracker) {
    _launch.bindCommandTracker(tracker);
  }

  void dispose() {
    if (isDisposed) return;
    // Drop the arbiter first: a grace-window timer must never resize a dead
    // session or fire a stale callback after teardown.
    _mirrorArbiter.dispose();
    _launch.dispose();
    _invalidateLinkProviders();
    _engineOutputSubscription?.cancel();
    _engineOutputSubscription = null;
    _mirrorTakeover.dispose();
    engine.dispose();
    unawaited(_inputPipeline.close());
  }

  void _invalidateLinkProviders() {
    _linkProviders?.dispose();
    _linkProvidersHolder?.invalidate();
    _linkProviders = null;
  }
}
