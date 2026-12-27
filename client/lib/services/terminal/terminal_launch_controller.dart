import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';

import '../../cubits/agent_attention_cubit.dart';
import '../../utils/logging/logger.dart';
import '../../utils/terminal/every_user_line_capture.dart';
import '../../utils/terminal/osc_title_extractor.dart';
import '../agent_status/agent_attention_state.dart';
import '../agent_status/agent_status_event.dart';
import '../agent_status/cursor_title_attention.dart';
import '../cli/cli_executable_validator.dart';
import 'terminal_activity_tracker.dart';
import 'shell_command_tracker.dart';
import 'terminal_osc_notification_bridge.dart';
import 'terminal_scrollback_recorder.dart';
import 'terminal_scrollback_store.dart';
import 'terminal_startup_failure_detector.dart';
import 'terminal_theme_mapper.dart';
import 'terminal_transport.dart';
import 'terminal_transport_starter.dart';
import '../pairing/recent_pty_buffer.dart';

/// PTY attach → confirm → running. See [onPtyOutput] and [_confirmProcessStarted].
enum TerminalLaunchPhase { idle, spawning, confirming, running, failed }

/// Owns transport spawn, startup timers, and launch-phase state machine.
///
/// SRP: session facade delegates lifecycle; this class does not know about bus,
/// links, or fullscreen input semantics.
final class TerminalLaunchController {
  TerminalLaunchController({
    required this.engine,
    required this.activityTracker,
    required this.defaultExecutable,
    required this.startupDeadline,
    required this.confirmFallback,
    this.spawnDeadline = const Duration(minutes: 3),
    required this.validateLaunch,
    TransportStarter? transportStarter,
    int scrollbackLines = 10000,
    TerminalTheme? Function()? terminalTheme,
    TerminalScrollbackRecorder? scrollbackRecorder,
    this.scrollbackReplayTimeout = const Duration(milliseconds: 400),
  }) : _transportStarter = transportStarter ?? defaultTransportStarter,
       _scrollbackLines = scrollbackLines,
       _terminalTheme = terminalTheme,
       _scrollbackRecorder = scrollbackRecorder;

  final TerminalEngine engine;
  final TerminalActivityTracker activityTracker;
  final String defaultExecutable;
  final Duration startupDeadline;

  /// Budget for the process spawn itself (PTY creation), armed from
  /// [beginStartup] until the transport exists. WSL process-creation
  /// saturation can stall `CreateProcessW` inside `pty_create` for tens of
  /// seconds (observed 69 s) while the app stays responsive — the spawn
  /// still succeeds, so this is deliberately far longer than
  /// [startupDeadline], which takes over once the transport is up.
  final Duration spawnDeadline;
  final Duration confirmFallback;
  final bool validateLaunch;
  final TransportStarter _transportStarter;
  final int _scrollbackLines;
  final TerminalTheme? Function()? _terminalTheme;

  TerminalTransport? _transport;
  var _phase = TerminalLaunchPhase.idle;
  var _startFailed = false;
  var _spawnRequested = false;
  var _transportStartGeneration = 0;
  var _disposed = false;
  String? _startupExecutable;
  Timer? _confirmFallbackTimer;
  Timer? _startupDeadlineTimer;
  StreamSubscription<Uint8List>? _outputSubscription;
  int? _pendingPtyResizeCols;
  int? _pendingPtyResizeRows;

  /// Persisted scrollback for this pane (null when persistence is off).
  TerminalScrollbackRecorder? _scrollbackRecorder;

  /// How long live output waits for the saved scrollback read before the
  /// replay is abandoned and the queued bytes are delivered as-is.
  final Duration scrollbackReplayTimeout;

  /// Replay gate: non-null while saved scrollback is being read. Live PTY
  /// bytes queue (bounded) so they can never interleave with replayed history.
  Future<void>? _replayGate;
  DateTime? _replayGateStartedAt;
  int _replayGeneration = 0;
  bool _replayAttempted = false;
  bool _replayApplied = false;
  bool _replayAbandoned = false;
  bool _sawLiveOutput = false;
  final List<Uint8List> _queuedLiveBytes = <Uint8List>[];
  int _queuedLiveBytesTotal = 0;

  /// Upper bound on live PTY bytes held while the replay gate is pending.
  static const int _maxQueuedLiveBytes = 256 * 1024;

  int pendingViewportCols = 80;
  int pendingViewportRows = 24;

  VoidCallback? onProcessStarted;
  void Function(String message)? onProcessFailed;
  VoidCallback? onProcessExited;
  void Function(String text)? writeToDisplay;
  void Function()? onConfirmedRunning;

  /// Cursor-only OSC title → attention binding (null until [bindCursorTitleAttention]).
  String? _cursorSessionId;
  String? _cursorMemberId;
  AgentAttentionCubit? _cursorAttention;
  bool Function()? _cursorSkipPermissions;
  OscTitleExtractor? _cursorOscTitles;
  var _cursorTitleWaiting = false;

  /// OSC 9/99/777 → notification center (null until [bindOscNotifications]).
  TerminalOscNotificationBridge? _oscNotifications;

  /// OSC 133 command boundaries → command log (null until [bindCommandTracker]).
  ShellCommandTracker? _commandTracker;

  /// Pairing-mirror fan-out (null until [mirrorOutput] first read). While no
  /// listener is attached [feedPtyBytes] neither buffers nor broadcasts.
  StreamController<Uint8List>? _mirrorOut;
  RecentPtyBuffer? _recentBuffer;

  /// Broadcast of raw screen bytes for pairing mirrors. Lazily created; same
  /// zero-cost-when-idle guard style as [_observeOscConsumers].
  Stream<Uint8List> get mirrorOutput {
    final existing = _mirrorOut;
    if (existing != null) return existing.stream;
    final controller = StreamController<Uint8List>.broadcast();
    _mirrorOut = controller;
    _recentBuffer ??= RecentPtyBuffer();
    return controller.stream;
  }

  /// Recent screen bytes for snapshot-on-subscribe; null until [mirrorOutput].
  RecentPtyBuffer? get recentBuffer => _recentBuffer;

  /// Persisted scrollback recorder bound to this pane, if any.
  TerminalScrollbackRecorder? get scrollbackRecorder => _scrollbackRecorder;

  /// Bind (or replace) the scrollback recorder feeding this pane.
  ///
  /// A replacement recorder only replays saved history into a pristine engine:
  /// once live output has been delivered, replaying again would duplicate rows.
  void bindScrollbackRecorder(TerminalScrollbackRecorder? recorder) {
    if (identical(recorder, _scrollbackRecorder)) return;
    final previous = _scrollbackRecorder;
    if (previous != null) unawaited(previous.flush());
    // A pending restore is abandoned below; release anything it was holding so
    // no live bytes are lost when the recorder is swapped mid-launch.
    if (_replayGate != null) _drainQueuedLiveBytes();
    _scrollbackRecorder = recorder;
    _replayGeneration++;
    _replayGate = null;
    _replayGateStartedAt = null;
    _replayAbandoned = false;
    _replayApplied = false;
    _replayAttempted = _sawLiveOutput || previous != null;
  }

  /// Persist the buffered scrollback now. Never throws.
  Future<void> flushScrollback() async {
    final recorder = _scrollbackRecorder;
    if (recorder == null) return;
    await recorder.flush();
  }

  /// Drop the persisted scrollback for this pane; later output starts fresh.
  Future<void> clearScrollback() async {
    final recorder = _scrollbackRecorder;
    if (recorder == null) return;
    _replayAttempted = true;
    if (_replayGate != null) _abandonReplay();
    await recorder.clear();
  }

  Future<void> clearTerminal() async {
    if (_disposed) return;
    final clearing = clearScrollback();
    // Mirror the display operation only. Never send these bytes to the PTY.
    final mirror = _mirrorOut;
    _recentBuffer?.clear();
    if (mirror != null && mirror.hasListener) {
      final clear = Uint8List.fromList('\x1b[2J\x1b[3J\x1b[H'.codeUnits);
      _recentBuffer!.append(clear);
      mirror.add(clear);
    }
    engine.clearTerminal();
    await clearing;
  }

  /// Submitted-line capture feeding [_commandTracker] on shells with no OSC 133.
  EveryUserLineCapture? _commandInputLines;

  bool get isDisposed => _disposed;

  /// Local PTY pid from the active transport, if any.
  int? get pid => _transport?.pid;

  /// Enable live OSC title attention for a Cursor seat. No-op for other CLIs —
  /// only call when the seat launches Cursor.
  void bindCursorTitleAttention({
    required String sessionId,
    required String memberId,
    required AgentAttentionCubit attention,
    required bool Function() skipPermissions,
  }) {
    _cursorSessionId = sessionId;
    _cursorMemberId = memberId;
    _cursorAttention = attention;
    _cursorSkipPermissions = skipPermissions;
    _cursorOscTitles = OscTitleExtractor();
    _cursorTitleWaiting = false;
  }

  /// Route this terminal's OSC notifications into [bridge]. The bridge is owned
  /// by the caller (it outlives reconnects); this only wires the two feeds.
  void bindOscNotifications(TerminalOscNotificationBridge bridge) {
    _oscNotifications = bridge;
    bridge.observeEngineNotify(engine.notify);
  }

  /// Stop routing OSC notifications; leaves the bridge itself alive.
  void clearOscNotifications() {
    _oscNotifications?.reset();
    _oscNotifications = null;
  }

  /// Route this terminal's OSC 133 markers and submitted lines into [tracker].
  /// Owned by the caller, like the notification bridge.
  void bindCommandTracker(ShellCommandTracker tracker) {
    _commandTracker = tracker;
    // Hooked on the write path rather than the engine→PTY pipeline so injected
    // lines ("run in this pane", bus replies) are logged exactly once too.
    _commandInputLines = EveryUserLineCapture(tracker.observeUserInput);
  }

  /// Stop tracking commands; closes out whatever was running.
  void clearCommandTracker() {
    _commandTracker?.flush();
    _commandTracker?.reset();
    _commandTracker = null;
    _commandInputLines = null;
  }

  /// Drop Cursor title observation (disconnect / non-Cursor reconnect).
  void clearCursorTitleAttention() {
    _cursorSessionId = null;
    _cursorMemberId = null;
    _cursorAttention = null;
    _cursorSkipPermissions = null;
    _cursorOscTitles?.reset();
    _cursorOscTitles = null;
    _cursorTitleWaiting = false;
  }

  bool get startFailed => _startFailed;
  TerminalLaunchPhase get phase => _phase;

  bool get isRunning =>
      (_phase == TerminalLaunchPhase.running ||
          _phase == TerminalLaunchPhase.confirming ||
          _phase == TerminalLaunchPhase.spawning) &&
      !_startFailed;

  bool get isConnecting =>
      !_startFailed &&
      (_phase == TerminalLaunchPhase.spawning ||
          _phase == TerminalLaunchPhase.confirming);

  bool get isConnected =>
      !_startFailed && _phase == TerminalLaunchPhase.running;

  bool get _starting =>
      _phase == TerminalLaunchPhase.spawning ||
      _phase == TerminalLaunchPhase.confirming;

  bool get transportReadyForIo =>
      _transport != null &&
      (_phase == TerminalLaunchPhase.confirming ||
          _phase == TerminalLaunchPhase.running);

  void markDisposed() => _disposed = true;

  /// Synchronous pre-spawn validation failure (executable/cwd checks).
  void failLaunch(String message) => _handleStartFailure(message);

  void beginStartup(String executable) {
    _startupExecutable = executable;
    _phase = TerminalLaunchPhase.spawning;
    _startFailed = false;
    _armStartupDeadline(spawnDeadline);
  }

  void spawnTransport({
    required String executable,
    required List<String> args,
    required String cwd,
    required Map<String, String>? environment,
    required int cols,
    required int rows,
  }) {
    if (_spawnRequested || _transport != null) return;
    _spawnRequested = true;
    unawaited(
      _startTransport(
        executable: executable,
        args: args,
        cwd: cwd,
        environment: environment,
        cols: cols,
        rows: rows,
      ),
    );
  }

  void onTerminalPtyResize(int columns, int rows) {
    if (columns < kMinTerminalColumns || rows < kMinTerminalRows) return;
    pendingViewportCols = columns;
    pendingViewportRows = rows;
    if (!transportReadyForIo || _transport == null) {
      _pendingPtyResizeCols = columns;
      _pendingPtyResizeRows = rows;
      return;
    }
    _transport!.resize(rows, columns);
  }

  /// True while a mirroring phone owns the shared PTY grid. Desktop layout
  /// passes keep resizing the local engine but must not push SIGWINCH or
  /// overwrite the phone-owned pending grid.
  bool Function()? desktopPtyResizeSuppressed;

  bool get _desktopPtyResizeSuppressed =>
      desktopPtyResizeSuppressed?.call() ?? false;

  @visibleForTesting
  void onViewportResize(int columns, int rows) {
    if (columns < kMinTerminalColumns || rows < kMinTerminalRows) return;
    engine.resize(columns: columns, rows: rows);
    if (_desktopPtyResizeSuppressed) return;
    pendingViewportCols = columns;
    pendingViewportRows = rows;
    _syncPtyGeometryNow(columns, rows);
    _scheduleLayoutPtyGeometrySettle();
  }

  void writeToPty(Uint8List data) {
    if (transportReadyForIo && _transport != null) {
      _commandInputLines?.feed(utf8.decode(data, allowMalformed: true));
      _transport!.write(data);
    }
  }

  void feedPtyBytes(Uint8List data) {
    if (data.isEmpty) return;
    if (_replayGate != null) {
      final startedAt = _replayGateStartedAt;
      final expired = startedAt == null
          ? true
          : DateTime.now().difference(startedAt) >= scrollbackReplayTimeout;
      final overflow =
          _queuedLiveBytesTotal + data.length > _maxQueuedLiveBytes;
      if (!expired && !overflow) {
        _queueLiveBytes(data);
        return;
      }
      // Replay lost the race with live output: deliver queued bytes first so
      // ordering holds, then let the late load result be discarded.
      _abandonReplay();
    }
    _deliverPtyBytes(data);
  }

  /// Real PTY byte delivery: record for persistence, feed sidecars, engine.
  void _deliverPtyBytes(Uint8List data) {
    if (data.isEmpty) return;
    _sawLiveOutput = true;
    _scrollbackRecorder?.recordBytes(data);
    if (isConnected) {
      activityTracker.notePtyBytes(data);
    }
    _observeOscConsumers(data);
    final mirror = _mirrorOut;
    if (mirror != null && mirror.hasListener) {
      _recentBuffer!.append(data);
      mirror.add(data);
    }
    engine.feed(data);
  }

  void _queueLiveBytes(Uint8List data) {
    _queuedLiveBytes.add(data);
    _queuedLiveBytesTotal += data.length;
  }

  void _drainQueuedLiveBytes() {
    if (_queuedLiveBytes.isEmpty) return;
    final pending = List<Uint8List>.from(_queuedLiveBytes);
    _queuedLiveBytes.clear();
    _queuedLiveBytesTotal = 0;
    for (final data in pending) {
      _deliverPtyBytes(data);
    }
  }

  void _dropQueuedLiveBytes() {
    _queuedLiveBytes.clear();
    _queuedLiveBytesTotal = 0;
  }

  /// Starts the one-time scrollback restore for this launch, after the engine
  /// has been sized so replayed rows are not resized away.
  void _armScrollbackReplay() {
    if (_replayAttempted) return;
    final recorder = _scrollbackRecorder;
    if (recorder == null) return;
    _replayAttempted = true;
    if (_replayAbandoned || _sawLiveOutput) return;
    final generation = ++_replayGeneration;
    _replayGateStartedAt = DateTime.now();
    _replayGate = _restoreScrollback(recorder, generation);
  }

  Future<void> _restoreScrollback(
    TerminalScrollbackRecorder recorder,
    int generation,
  ) async {
    Uint8List? saved;
    try {
      saved = await recorder.loadSaved();
    } on Object catch (error) {
      appLogger.w('[terminal] scrollback restore failed: $error');
    }
    final stillCurrent =
        !_disposed &&
        !_replayAbandoned &&
        generation == _replayGeneration &&
        identical(_scrollbackRecorder, recorder);
    if (generation == _replayGeneration) {
      _replayGate = null;
      _replayGateStartedAt = null;
    }
    if (!stillCurrent) {
      // Live output already went out (or the pane closed): recycle anything
      // still queued without replaying so rows never appear twice.
      if (!_disposed) _drainQueuedLiveBytes();
      return;
    }
    if (saved != null && saved.isNotEmpty) {
      engine.feed(terminalScrollbackReplayPayload(saved));
      _replayApplied = true;
    }
    _drainQueuedLiveBytes();
  }

  /// Gives up on the pending replay and releases queued live bytes in order.
  void _abandonReplay() {
    _replayAbandoned = true;
    _replayGeneration++;
    _replayGate = null;
    _replayGateStartedAt = null;
    _drainQueuedLiveBytes();
  }

  /// One utf8 decode shared by every OSC sidecar (Cursor titles, notifications);
  /// skipped entirely when nothing is bound so the hot path stays free.
  void _observeOscConsumers(Uint8List data) {
    final bridge = _oscNotifications;
    final tracker = _commandTracker;
    final cursorBound = _cursorOscTitles != null;
    if (bridge == null && tracker == null && !cursorBound) return;
    final text = utf8.decode(data, allowMalformed: true);
    if (cursorBound) _observeCursorOscTitles(text);
    bridge?.observePtyText(text);
    tracker?.observePtyText(text);
  }

  void _observeCursorOscTitles(String text) {
    final extractor = _cursorOscTitles;
    final attention = _cursorAttention;
    final sessionId = _cursorSessionId;
    final memberId = _cursorMemberId;
    final skipPermissions = _cursorSkipPermissions;
    if (extractor == null ||
        attention == null ||
        sessionId == null ||
        memberId == null ||
        skipPermissions == null) {
      return;
    }

    for (final title in extractor.push(text)) {
      _applyCursorTitle(title, attention, sessionId, memberId, skipPermissions);
    }
  }

  void _applyCursorTitle(
    String title,
    AgentAttentionCubit attention,
    String sessionId,
    String memberId,
    bool Function() skipPermissions,
  ) {
    // Bare native title is a no-op so per-turn re-emissions cannot clear sticky
    // waiting (Orca rule). Clear only on a non-native title that is not waiting.
    if (isCursorNativeTitle(title)) return;

    final classified = detectCursorTitleAttention(title);
    if (classified == AgentSeatAttention.waiting) {
      final skip = skipPermissions();
      attention.applyEvent(
        sessionId: sessionId,
        memberId: memberId,
        event: const AgentStatusEvent(state: AgentSeatAttention.waiting),
        skipPermissions: skip,
      );
      if (!skip) _cursorTitleWaiting = true;
      return;
    }

    if (_cursorTitleWaiting) {
      attention.applyEvent(
        sessionId: sessionId,
        memberId: memberId,
        event: const AgentStatusEvent(state: AgentSeatAttention.done),
        skipPermissions: skipPermissions(),
      );
      _cursorTitleWaiting = false;
    }
  }

  void disconnect() {
    _transportStartGeneration++;
    _startFailed = false;
    _spawnRequested = false;
    clearCursorTitleAttention();
    clearOscNotifications();
    // A pending restore loses to the disconnect; keep whatever the engine
    // already holds and never replay it again on the next connect.
    _replayGeneration++;
    _replayGate = null;
    _replayGateStartedAt = null;
    _dropQueuedLiveBytes();
    if (!_replayApplied && !_sawLiveOutput) _replayAttempted = false;
    _teardownPtyState();
    onProcessFailed = null;
    onProcessExited = null;
    _transport?.close();
    _transport = null;
  }

  void dispose() {
    markDisposed();
    disconnect();
    final recorder = _scrollbackRecorder;
    _scrollbackRecorder = null;
    if (recorder != null) unawaited(recorder.dispose());
    _mirrorOut?.close();
    _mirrorOut = null;
    _recentBuffer = null;
  }

  void _flushPendingPtyResize() {
    final cols = _pendingPtyResizeCols;
    final rows = _pendingPtyResizeRows;
    _pendingPtyResizeCols = null;
    _pendingPtyResizeRows = null;
    if (cols == null || rows == null) return;
    if (!transportReadyForIo || _transport == null) return;
    _transport!.resize(rows, cols);
  }

  void _syncPtyGeometryNow(int cols, int rows) {
    if (cols <= 0 || rows <= 0) return;
    if (_transport == null) return;
    if (!transportReadyForIo) return;
    if (_desktopPtyResizeSuppressed) return;
    _transport!.resize(rows, cols);
  }

  void _scheduleLayoutPtyGeometrySettle() {
    Timer(const Duration(milliseconds: 80), () {
      if (_transport == null || !transportReadyForIo) return;
      final cols = pendingViewportCols;
      final rows = pendingViewportRows;
      if (cols <= 0 || rows <= 0) return;
      _syncPtyGeometryNow(cols, rows);
    });
  }

  bool _startTransportAborted(int startGeneration) =>
      _disposed || startGeneration != _transportStartGeneration || !_starting;

  void _enterConfirmingPhase() {
    if (_phase != TerminalLaunchPhase.spawning) return;
    _phase = TerminalLaunchPhase.confirming;
    _flushPendingPtyResize();
    _confirmFallbackTimer?.cancel();
    _confirmFallbackTimer = Timer(confirmFallback, _confirmProcessStarted);
    // Transport exists: swap the long OS-saturation spawn budget for the
    // short no-output budget.
    _armStartupDeadline(startupDeadline);
  }

  void _armStartupDeadline(Duration deadline) {
    _startupDeadlineTimer?.cancel();
    _startupDeadlineTimer = Timer(deadline, _onStartupDeadline);
  }

  void _onStartupDeadline() {
    if (!_starting || _startFailed) return;
    final cliExecutable = _startupExecutable ?? defaultExecutable;
    final cliName = CliExecutableValidator.cliDisplayName(cliExecutable);
    if (_transport == null) {
      _handleStartFailure('[Failed to start $cliName: spawn timed out]');
      return;
    }
    _handleStartFailure('[Failed to start $cliName: startup timed out]');
  }

  void _cancelStartupTimers() {
    _confirmFallbackTimer?.cancel();
    _confirmFallbackTimer = null;
    _startupDeadlineTimer?.cancel();
    _startupDeadlineTimer = null;
  }

  Future<void> _startTransport({
    required String executable,
    required List<String> args,
    required String cwd,
    required Map<String, String>? environment,
    required int cols,
    required int rows,
  }) async {
    final startGeneration = ++_transportStartGeneration;
    try {
      await Future<void>.delayed(Duration.zero);
      if (_startTransportAborted(startGeneration)) return;

      final startCols = pendingViewportCols;
      final startRows = pendingViewportRows;
      engine.resize(columns: startCols, rows: startRows);
      engine.initializeEmpty(startRows, startCols);
      final theme = _terminalTheme?.call();
      if (theme != null) {
        engine.reconfigure(
          terminalConfigFromTheme(theme, scrollbackLines: _scrollbackLines),
        );
      }
      // Engine is sized: restore persisted history before any live output.
      _armScrollbackReplay();

      if (validateLaunch) {
        final validationError =
            await CliExecutableValidator.validateLaunchPathLookupAsync(
              executable,
            );
        if (validationError != null) {
          if (!_startTransportAborted(startGeneration)) {
            _spawnRequested = false;
            _handleStartFailure(validationError);
          }
          return;
        }
        if (_startTransportAborted(startGeneration)) return;
      }

      final transport = await _transportStarter(
        executable,
        arguments: args,
        workingDirectory: cwd,
        columns: cols,
        rows: rows,
        environment: environment,
      );
      if (_startTransportAborted(startGeneration)) {
        transport.close();
        return;
      }
      _transport = transport;
      _enterConfirmingPhase();

      _outputSubscription = transport.output.listen((Uint8List data) {
        if (data.isEmpty) return;
        feedPtyBytes(data);
        final text = utf8.decode(data, allowMalformed: true);
        if (TerminalStartupFailureDetector.looksLikeCliStartupFailure(text)) {
          appLogger.e('[terminal] CLI error: ${text.trim()}');
        }
        if (!_starting || _startFailed) return;
        if (TerminalStartupFailureDetector.looksLikeCliStartupFailure(text)) {
          _handleStartFailure(
            TerminalStartupFailureDetector.launchFailureMessage(
              executable,
              validateLaunch: validateLaunch,
            ),
          );
          return;
        }
        if (TerminalStartupFailureDetector.looksLikeExecFailure(text)) {
          _handleStartFailure(
            TerminalStartupFailureDetector.launchFailureMessage(
              executable,
              validateLaunch: validateLaunch,
            ),
          );
          return;
        }
        _confirmProcessStarted();
      });

      transport.done.then((code) {
        if (_disposed ||
            startGeneration != _transportStartGeneration ||
            _transport != transport) {
          return;
        }
        if (_starting && !_startFailed) {
          _handleStartFailure(
            code == 0
                ? '[process exited unexpectedly during startup]'
                : '[process exited with code $code during startup]',
          );
          return;
        }
        if (_phase != TerminalLaunchPhase.running) {
          return;
        }
        if (code != 0) {
          final message = '[process exited with code $code]';
          appLogger.w(
            '[terminal] $message '
            '(executable: ${CliExecutableValidator.cliDisplayName(executable)})',
          );
          writeToDisplay?.call('\r\n$message\r\n');
          return;
        }
        if (_transport == transport) {
          transport.close();
          _transport = null;
        }
        _teardownPtyState();
        final callback = onProcessExited;
        onProcessExited = null;
        callback?.call();
      });
    } on Object catch (error, stackTrace) {
      if (_startTransportAborted(startGeneration)) {
        return;
      }
      final cliName = CliExecutableValidator.cliDisplayName(executable);
      _handleStartFailure(
        '[Failed to start $cliName: $error]',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void _confirmProcessStarted() {
    if (_phase != TerminalLaunchPhase.confirming ||
        _startFailed ||
        _transport == null) {
      return;
    }
    _phase = TerminalLaunchPhase.running;
    activityTracker.reset();
    _cancelStartupTimers();
    final cliExecutable = _startupExecutable ?? defaultExecutable;
    appLogger.d(
      '[terminal] started ${CliExecutableValidator.cliDisplayName(cliExecutable)}',
    );
    onConfirmedRunning?.call();
    final callback = onProcessStarted;
    onProcessStarted = null;
    callback?.call();
  }

  void _handleStartFailure(
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (_startFailed) return;
    _startFailed = true;
    _phase = TerminalLaunchPhase.failed;
    _spawnRequested = false;
    _cancelStartupTimers();
    _outputSubscription?.cancel();
    _outputSubscription = null;
    onProcessStarted = null;
    onProcessExited = null;
    _transport?.close();
    _transport = null;
    _startupExecutable = null;
    appLogger.e('[terminal] $message', error: error, stackTrace: stackTrace);
    writeToDisplay?.call('\r\n$message\r\n');
    onProcessFailed?.call(message);
    onProcessFailed = null;
  }

  void _teardownPtyState() {
    _spawnRequested = false;
    _pendingPtyResizeCols = null;
    _pendingPtyResizeRows = null;
    _cancelStartupTimers();
    _outputSubscription?.cancel();
    _outputSubscription = null;
    _phase = TerminalLaunchPhase.idle;
    _startupExecutable = null;
    onProcessStarted = null;
    activityTracker.reset();
    final recorder = _scrollbackRecorder;
    if (recorder != null) unawaited(recorder.flush());
  }
}
