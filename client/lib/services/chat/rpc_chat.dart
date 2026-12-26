import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import '../../models/runtime_target.dart';
import '../cli/cli_tool_locator.dart';
import '../host/host_wsl_argv.dart';
import 'chat_attachment.dart';
import 'chat_transcript_row.dart';

/// Only these exact commands use a dedicated pipe. Never run an arbitrary
/// user-provided command through the login shell used for WSL discovery.
enum NativeChatCommand {
  pi('pi', ['--mode', 'rpc']),
  opencode('opencode', ['acp']),
  omp('omp', ['acp']),
  codex('codex', ['app-server']),
  claude('claude', [
    '--print',
    '--output-format',
    'stream-json',
    '--input-format',
    'stream-json',
    '--verbose',
    '--include-partial-messages',
    '--permission-prompt-tool',
    'stdio',
  ]);

  const NativeChatCommand(this.executable, this.arguments);
  final String executable;
  final List<String> arguments;
  String get command => [executable, ...arguments].join(' ');

  String get setting =>
      this == claude ? 'claude --print --output-format stream-json' : command;
  static NativeChatCommand? parse(String value) => values
      .where((c) => c.setting == value.trim() || c.command == value.trim())
      .firstOrNull;

  String remoteCommand(String cwd, {String? resumeId}) {
    if (cwd.trim().isEmpty || cwd.contains('\x00')) {
      throw const FormatException();
    }
    final quoted = cwd.replaceAll("'", "'\\''");
    var suffix = '';
    if (resumeId != null && (this == claude || this == pi)) {
      if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$').hasMatch(resumeId)) {
        throw const FormatException('Invalid session identifier');
      }
      suffix = ' ${this == pi ? '--session' : '--resume'} $resumeId';
    }
    return "cd '$quoted' && exec $command$suffix";
  }

  Future<Process> spawn(
    RuntimeTarget target,
    String cwd, {
    Map<String, String>? environment,
    String? resumeId,
  }) async {
    if (cwd.trim().isEmpty) throw StateError('Missing cwd');
    final withResume = resumeId == null
        ? arguments
        : [
            ...arguments,
            '--session',
            if (this != pi ||
                !RegExp(
                  r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$',
                ).hasMatch(resumeId))
              throw const FormatException('Invalid Pi session identifier')
            else
              resumeId,
          ];
    switch (target.kind) {
      case RuntimeKind.local:
        var path = executable;
        if (Platform.isWindows) {
          // npm installs a .cmd shim next to a POSIX script of the same name.
          final located = await CliToolLocator(
            executable,
          ).locate(includeShellFallback: false);
          if (located == null) throw ProcessException(executable, arguments);
          path = CliToolLocator.resolveSpawnExecutable(located);
        }
        return Process.start(
          path,
          withResume,
          workingDirectory: cwd,
          environment: environment,
        );
      case RuntimeKind.wsl:
        return Process.start(
          'wsl.exe',
          HostWslArgv.processInvocation(
            distro: target.wslDistro,
            workingDirectory: cwd,
            executable: 'bash',
            arguments: ['-lc', 'exec $executable ${withResume.join(' ')}'],
          ),
        );
      case RuntimeKind.ssh:
        throw UnsupportedError('SSH');
    }
  }
}

typedef ChatSpawn = Future<Process> Function(RuntimeTarget, String);

/// One UTF-8 JSONL process per native chat pane. Protocol adapters own the
/// handshake, conversation state and authorization decisions.
abstract class RpcChat {
  RpcChat({required this.target, required this.directory, required this.spawn});

  final RuntimeTarget target;
  final String directory;
  final ChatSpawn spawn;
  ValueListenable<ChatTranscriptSnapshot> get transcript;
  List<ChatAttachment> _images = const [];
  List<ChatAttachment> get images => _images;
  bool get supportsImages => true;

  /// Session this chat was opened to restore, if any (used before handshake).
  String? get resumeSessionId => null;

  /// Interactive callers can wait for protocol acceptance. Task scheduling
  /// retains the synchronous dispatch contract.
  FutureOr<bool> dispatchConfirmed(
    String action,
    String value, {
    String? requestId,
  }) => dispatch(action, value, requestId: requestId);

  bool dispatch(String action, String value, {String? requestId}) {
    if (action == 'reconnect') return reconnect();
    if (action != 'attach') return act(action, value, requestId: requestId);
    return withAttachments(value, (text) => act('send', text));
  }

  @protected
  bool withAttachments(String value, bool Function(String) send) {
    final input = ChatAttachment.decode(value);
    if (input == null) return false;
    final (text, attachments) = input;
    if (attachments.isNotEmpty && !supportsImages) return false;
    _images = attachments;
    try {
      return send(text);
    } finally {
      _images = const [];
    }
  }

  bool act(String action, String value, {String? requestId});
  @protected
  void initialize();
  @protected
  void onRecord(Map<String, Object?> event);
  @protected
  void onDisconnect();
  @protected
  void publish();

  Process? _process;
  SSHSession? _ssh;
  Future<SSHSession> Function()? openRemote;
  Timer? _startup, _frame, _retry;
  void Function()? releaseRemote;
  int _epoch = 0, _attempts = 0;
  bool get remote => target.kind == RuntimeKind.ssh;
  bool get retrying => _attempts > 0;
  bool isCurrent(int epoch) => !_disposed && !_failed && _epoch == epoch;
  int get epoch => _epoch;

  bool reconnect() {
    if (!remote || _disposed || !_failed) return false;
    _retry?.cancel();
    _attempts++;
    _failed = false;
    _startup = null;
    refresh();
    unawaited(start());
    return true;
  }

  bool _disposed = false, _failed = false;
  bool get failed => _failed;
  bool get connected =>
      (_process != null || _ssh != null) && !_disposed && !_failed;

  /// Adapters with large handshake records can defer decoding while preserving
  /// the stream's order and backpressure. Keep small records synchronous.
  @protected
  FutureOr<Map<String, Object?>?> decodeRecord(String line) => decodeLine(line);

  static Map<String, Object?>? decodeLine(String line) {
    try {
      final record = jsonDecode(line);
      if (record is Map<String, Object?>) return record;
    } on FormatException {
      // An extension may print non-protocol diagnostics on startup.
    }
    return null;
  }

  @protected
  Future<Process> openLocal() => spawn(target, directory);

  @protected
  void suspendLocal() {
    if (!connected || remote) return;
    _epoch++;
    _shutdown();
    _startup = null;
    refresh();
  }

  Future<void> start() async {
    if (_disposed || _startup != null || _failed) return;
    final generation = ++_epoch;
    void disconnected() {
      if (isCurrent(generation)) fail();
    }

    _startup = Timer(const Duration(seconds: 30), disconnected);
    try {
      final Stream<List<int>> stdout;
      final Stream<List<int>> stderr;
      if (target.kind == RuntimeKind.ssh) {
        final remote = openRemote;
        if (remote == null) return fail();
        final channel = await remote();
        if (!isCurrent(generation)) {
          channel.close();
          return;
        }
        _ssh = channel;
        stdout = channel.stdout.cast<List<int>>();
        stderr = channel.stderr;
        unawaited(channel.done.catchError((Object _) => disconnected()));
      } else {
        final child = await openLocal();
        if (!isCurrent(generation)) {
          child.kill();
          return;
        }
        _process = child;
        stdout = child.stdout;
        stderr = child.stderr;
        unawaited(child.stdin.done.catchError((Object _) => disconnected()));
      }
      unawaited(stderr.drain<void>().catchError((Object _) {}));
      stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .asyncMap((line) => isCurrent(generation) ? decodeRecord(line) : null)
          .listen(
            (record) {
              if (record == null || !isCurrent(generation) || !connected) {
                return;
              }
              try {
                onRecord(record);
              } on FormatException {
                // Ignore malformed extension fields.
              } on TypeError {
                // Ignore records from incompatible extension versions.
              }
            },
            onError: (Object _) => disconnected(),
            onDone: disconnected,
          );
      initialize();
    } on Object {
      disconnected();
    }
  }

  @protected
  void handshakeComplete() {
    _startup?.cancel();
    // Count rapid handshake/disconnect loops towards the retry limit.
    if (remote && _attempts > 0) {
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 30), () => _attempts = 0);
    }
  }

  @protected
  void write(Map<String, Object?> data) {
    if (!connected) return;
    try {
      final bytes = utf8.encode('${jsonEncode(data)}\n');
      if (_ssh case final channel?) {
        channel.write(bytes);
      } else {
        _process!.stdin.add(bytes);
      }
    } on Object {
      fail();
    }
  }

  @protected
  void refresh({bool streaming = false}) {
    if (_disposed) return;
    if (streaming) {
      _frame ??= Timer(const Duration(milliseconds: 32), refresh);
      return;
    }
    _frame?.cancel();
    _frame = null;
    publish();
  }

  @protected
  void fail() {
    if (_disposed || _failed) return;
    _failed = true;
    _shutdown();
    const delays = [2, 5, 12];
    if (remote && _attempts < delays.length) {
      _retry = Timer(Duration(seconds: delays[_attempts]), reconnect);
    }
    refresh();
  }

  void _shutdown() {
    _retry?.cancel();
    _startup?.cancel();
    _frame?.cancel();
    final child = _process;
    _process = null;
    _ssh?.close();
    _ssh = null;
    releaseRemote?.call();
    releaseRemote = null;
    onDisconnect();
    if (child != null) unawaited(_close(child));
  }

  Future<void> _close(Process child) async {
    try {
      await child.stdin.close().timeout(const Duration(seconds: 1));
      await child.exitCode.timeout(const Duration(seconds: 3));
    } on Object {
      child.kill();
    }
  }

  @mustCallSuper
  void dispose() {
    _disposed = true;
    _shutdown();
  }
}
