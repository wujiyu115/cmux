import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../models/runtime_target.dart';
import 'rpc_chat.dart';

/// A `pi --mode rpc` response object. Only `success`/`data`/`error` matter here.
typedef PiRpcResponse = Map<String, Object?>;

/// The commands a branch needs from one independent Pi process. Events and
/// extension UI requests are never forwarded, so the child cannot start a turn.
abstract class PiBranchSession {
  Future<PiRpcResponse> getState();
  Future<PiRpcResponse> cloneBranch();

  /// User messages of the active branch that a fork may start from.
  Future<PiRpcResponse> getForkMessages();

  /// Forks the active branch at the user message [entryId].
  Future<PiRpcResponse> forkFrom(String entryId);
  Future<void> setSessionName(String name);
  Future<void> close({bool force = false});
}

/// Minimal JSONL client for one `pi --mode rpc --session <id>` child.
class PiBranchRpc implements PiBranchSession {
  PiBranchRpc(
    this._process, {
    Duration requestTimeout = const Duration(seconds: 20),
  }) : _requestTimeout = requestTimeout {
    _process.stderr.drain<void>().catchError((Object _) {});
    _process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          _onLine,
          onDone: () => _fail(),
          onError: (Object _) => _fail(),
          cancelOnError: true,
        );
  }

  static Future<PiBranchRpc> spawn({
    required RuntimeTarget target,
    required String directory,
    required String sessionId,
    Map<String, String>? environment,
    Duration requestTimeout = const Duration(seconds: 20),
  }) async {
    final process = await NativeChatCommand.pi.spawn(
      target,
      directory,
      environment: environment,
      resumeId: sessionId,
    );
    return PiBranchRpc(process, requestTimeout: requestTimeout);
  }

  final Process _process;
  final Duration _requestTimeout;
  final Map<String, Completer<PiRpcResponse>> _pending = {};
  int _seq = 0;
  bool _closed = false;

  @override
  Future<PiRpcResponse> getState() => _request('get_state');

  @override
  Future<PiRpcResponse> cloneBranch() => _request('clone');

  @override
  Future<PiRpcResponse> getForkMessages() => _request('get_fork_messages');

  @override
  Future<PiRpcResponse> forkFrom(String entryId) =>
      _request('fork', {'entryId': entryId});

  @override
  Future<void> setSessionName(String name) async {
    await _request('set_session_name', {'name': name});
  }

  Future<PiRpcResponse> _request(
    String type, [
    Map<String, Object?> fields = const {},
  ]) {
    if (_closed) return Future.error(StateError('Pi branch process closed'));
    final id = 'tp-branch-${++_seq}';
    final completer = Completer<PiRpcResponse>();
    _pending[id] = completer;
    try {
      _process.stdin.writeln(jsonEncode({'type': type, 'id': id, ...fields}));
    } on Object catch (error, stackTrace) {
      _pending.remove(id);
      return Future.error(error, stackTrace);
    }
    return completer.future.timeout(
      _requestTimeout,
      onTimeout: () {
        _pending.remove(id);
        throw TimeoutException('Pi $type timed out');
      },
    );
  }

  void _onLine(String line) {
    if (line.trim().isEmpty) return;
    Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on Object {
      return;
    }
    if (decoded is! Map) return;
    if (decoded['type'] != 'response') return;
    final completer = _pending.remove(decoded['id']);
    if (completer == null || completer.isCompleted) return;
    completer.complete(decoded.cast<String, Object?>());
  }

  void _fail() {
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Pi branch process exited'));
      }
    }
    _pending.clear();
  }

  @override
  Future<void> close({bool force = false}) async {
    if (_closed) return;
    _closed = true;
    _fail();
    if (!force) {
      try {
        await _process.stdin.close();
      } on Object {
        // Broken pipe: the child is already gone.
      }
      try {
        await _process.exitCode.timeout(const Duration(seconds: 3));
        return;
      } on Object {
        // Fall through to a hard kill.
      }
    }
    _process.kill();
    try {
      await _process.exitCode.timeout(const Duration(seconds: 3));
    } on Object {
      // Nothing left to reap.
    }
  }
}
