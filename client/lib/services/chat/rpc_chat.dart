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

  String remoteCommand(String cwd) {
    if (cwd.trim().isEmpty || cwd.contains('\x00')) {
      throw const FormatException();
    }
    final quoted = cwd.replaceAll("'", "'\\''");
    return "cd '$quoted' && exec $command";
  }

  Future<Process> spawn(
    RuntimeTarget target,
    String cwd, {
    Map<String, String>? environment,
  }) async {
    if (cwd.trim().isEmpty) throw StateError('Missing cwd');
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
          arguments,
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
            arguments: ['-lc', 'exec $command'],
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
  bool dispatch(String action, String value, {String? requestId}) {
    if (action != 'attach') return act(action, value, requestId: requestId);
    final input = ChatAttachment.decode(value);
    if (input == null) return false;
    final (text, attachments) = input;
    if (attachments.isNotEmpty && !supportsImages) return false;
    _images = attachments;
    try {
      return act('send', text);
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
  Timer? _startup, _frame;
  bool _disposed = false, _failed = false;
  bool get failed => _failed;
  bool get connected =>
      (_process != null || _ssh != null) && !_disposed && !_failed;

  Future<void> start() async {
    if (_disposed || _startup != null || _failed) return;
    _startup = Timer(const Duration(seconds: 30), fail);
    try {
      final Stream<List<int>> stdout;
      final Stream<List<int>> stderr;
      if (target.kind == RuntimeKind.ssh) {
        final remote = openRemote;
        if (remote == null) return fail();
        final channel = await remote();
        if (_disposed || _failed) {
          channel.close();
          return;
        }
        _ssh = channel;
        stdout = channel.stdout.cast<List<int>>();
        stderr = channel.stderr;
        unawaited(channel.done.catchError((Object _) => fail()));
      } else {
        final child = await spawn(target, directory);
        if (_disposed || _failed) {
          child.kill();
          return;
        }
        _process = child;
        stdout = child.stdout;
        stderr = child.stderr;
        unawaited(child.stdin.done.catchError((Object _) => fail()));
      }
      unawaited(stderr.drain<void>().catchError((Object _) {}));
      stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (!connected) return;
              try {
                final record = jsonDecode(line);
                if (record is Map<String, Object?>) onRecord(record);
              } on FormatException {
                // An extension may print non-protocol diagnostics on startup.
              } on TypeError {
                // Ignore records from incompatible extension versions.
              }
            },
            onError: (Object _) => fail(),
            onDone: fail,
          );
      initialize();
    } on Object {
      fail();
    }
  }

  @protected
  void handshakeComplete() => _startup?.cancel();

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
    refresh();
  }

  void _shutdown() {
    _startup?.cancel();
    _frame?.cancel();
    final child = _process;
    _process = null;
    _ssh?.close();
    _ssh = null;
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
