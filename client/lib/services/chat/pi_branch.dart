import 'dart:async';
import 'dart:io';

import '../../models/runtime_target.dart';
import '../../utils/logging/logger_utils.dart';
import 'pi_branch_rpc.dart';

/// Opens an independent `pi --mode rpc --session <id>` child for [sessionId].
typedef PiBranchOpener = Future<PiBranchSession> Function(String sessionId);

final RegExp _sessionIdPattern = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$');
final RegExp _entryIdPattern = RegExp(r'^\S{1,256}$');

/// Upper bound of the returned fork candidates; a long session must not be able
/// to hand the UI an unbounded payload.
const int _maxForkMessages = 200;

/// Upper bound of one candidate's text, in UTF-16 code units.
const int _maxForkTextLength = 2000;

class _PiBranchAborted implements Exception {
  const _PiBranchAborted();
}

/// One user message a Pi session can fork from.
class PiForkMessage {
  const PiForkMessage({required this.entryId, required this.text});

  /// Session entry id accepted by `fork`.
  final String entryId;

  /// The user message text; bounded when read from a session.
  final String text;

  @override
  bool operator ==(Object other) =>
      other is PiForkMessage && other.entryId == entryId && other.text == text;

  @override
  int get hashCode => Object.hash(entryId, text);

  @override
  String toString() => 'PiForkMessage($entryId, ${text.length} chars)';
}

/// Clones the Pi session [sessionId] of [directory] into a new session and
/// returns the new session id.
///
/// The branch runs in its own `pi --mode rpc --session <exact id>` process, so
/// the pane that owns the original session is untouched and no prompt is sent.
/// Returns null when the target is unsupported, a Pi extension cancelled the
/// clone, the new id cannot be persisted and reopened, the process failed, or
/// [timeout] / [cancel] fired; every child is closed before returning.
///
/// [openSession] replaces process spawning for tests.
Future<String?> clonePiBranch({
  required RuntimeTarget target,
  required String directory,
  required String sessionId,
  Map<String, String>? environment,
  Duration timeout = const Duration(seconds: 45),
  Future<void>? cancel,
  String? sessionName,
  bool verify = true,
  PiBranchOpener? openSession,
}) => _runPiBranch<String>(
  target: target,
  directory: directory,
  sessionId: sessionId,
  environment: environment,
  timeout: timeout,
  cancel: cancel,
  openSession: openSession,
  body: (run) async {
    final newId = await run.withSource(
      sessionId,
      (source) => _cloneIn(run, source, sessionId, sessionName),
    );
    if (newId == null || !verify) return newId;
    return _verifyBranch(run, newId);
  },
);

/// Forks the Pi session [sessionId] of [directory] at the user message
/// [entryId] and returns the new session id.
///
/// The fork is created in its own `pi --mode rpc --session <exact id>` process:
/// the current session id is checked, [entryId] is validated against the
/// process' own `get_fork_messages` list before `fork` is issued, and the new
/// session is proven on disk (and reopened when [verify]). Returns null when the
/// target is unsupported, [entryId] is unknown, a Pi extension cancelled the
/// fork, the new id equals the old one, the receipt failed, the branch is not
/// persisted, the process failed, or [timeout] / [cancel] fired; every child is
/// closed before returning. The original session file is never written.
///
/// [openSession] replaces process spawning for tests.
Future<String?> forkPiBranch({
  required RuntimeTarget target,
  required String directory,
  required String sessionId,
  required String entryId,
  Map<String, String>? environment,
  Duration timeout = const Duration(seconds: 45),
  Future<void>? cancel,
  String? sessionName,
  bool verify = true,
  PiBranchOpener? openSession,
}) {
  if (!_entryIdPattern.hasMatch(entryId)) return Future.value(null);
  return _runPiBranch<String>(
    target: target,
    directory: directory,
    sessionId: sessionId,
    environment: environment,
    timeout: timeout,
    cancel: cancel,
    openSession: openSession,
    body: (run) async {
      final newId = await run.withSource(
        sessionId,
        (source) => _forkIn(run, source, sessionId, entryId, sessionName),
      );
      if (newId == null || !verify) return newId;
      return _verifyBranch(run, newId);
    },
  );
}

/// Lists the user messages of [sessionId] that a fork may start from.
///
/// Returns null when the target is unsupported, the session is unreadable, the
/// process failed, or [timeout] / [cancel] fired. An empty session yields an
/// empty list. The result is bounded ([_maxForkMessages] entries, each text at
/// most [_maxForkTextLength] code units).
Future<List<PiForkMessage>?> listPiForkMessages({
  required RuntimeTarget target,
  required String directory,
  required String sessionId,
  Map<String, String>? environment,
  Duration timeout = const Duration(seconds: 45),
  Future<void>? cancel,
  PiBranchOpener? openSession,
}) => _runPiBranch<List<PiForkMessage>>(
  target: target,
  directory: directory,
  sessionId: sessionId,
  environment: environment,
  timeout: timeout,
  cancel: cancel,
  openSession: openSession,
  body: (run) =>
      run.withSource(sessionId, (source) => _listIn(run, source, sessionId)),
);

/// Shared scaffold: one independent Pi child (plus an optional probe child),
/// abort/timeout handling and unconditional child cleanup.
Future<T?> _runPiBranch<T>({
  required RuntimeTarget target,
  required String directory,
  required String sessionId,
  required Map<String, String>? environment,
  required Duration timeout,
  required Future<void>? cancel,
  required PiBranchOpener? openSession,
  required Future<T?> Function(_BranchRun run) body,
}) async {
  if (target.kind != RuntimeKind.local) return null;
  if (!_sessionIdPattern.hasMatch(sessionId)) return null;
  if (directory.trim().isEmpty) return null;
  final opener =
      openSession ??
      (String id) => PiBranchRpc.spawn(
        target: target,
        directory: directory,
        sessionId: id,
        environment: environment,
        requestTimeout: timeout,
      );
  final run = _BranchRun(opener);
  final work = body(run).then<T?>(
    (value) => value,
    onError: (Object error, StackTrace stackTrace) {
      if (error is! _PiBranchAborted) {
        AppLogger.instance.w(
          'Pi branch failed',
          error: error,
          stackTrace: stackTrace,
        );
      }
      return null;
    },
  );
  Future<void>? cancellation;
  if (cancel != null) {
    cancellation = cancel.then<void>((_) {
      run.abortNow();
    }, onError: (Object _) {});
  }
  T? result;
  try {
    result = await Future.any<T?>([work, run.aborted.then<T?>((_) => null)])
        .timeout(
          timeout,
          onTimeout: () {
            run.abortNow();
            return null;
          },
        );
  } on Object catch (error, stackTrace) {
    AppLogger.instance.w(
      'Pi branch failed',
      error: error,
      stackTrace: stackTrace,
    );
    result = null;
  } finally {
    unawaited(cancellation);
    await run.closeAll(force: true);
  }
  return result;
}

/// State of one branch attempt: the children it spawned and its abort signal.
class _BranchRun {
  _BranchRun(this._opener);

  final PiBranchOpener _opener;
  final List<PiBranchSession> opened = [];
  final Completer<void> _abort = Completer<void>();

  Future<void> get aborted => _abort.future;

  /// Flips the abort signal and force-closes every child already spawned.
  void abortNow() {
    if (!_abort.isCompleted) _abort.complete();
    unawaited(closeAll(force: true));
  }

  Future<PiBranchSession> open(String id) async {
    final session = await _opener(id);
    opened.add(session);
    if (_abort.isCompleted) {
      await session.close(force: true);
      throw const _PiBranchAborted();
    }
    return session;
  }

  /// Opens [id], runs [action] and always closes that child afterwards.
  Future<R> withSource<R>(
    String id,
    Future<R> Function(PiBranchSession session) action,
  ) async {
    final session = await open(id);
    try {
      return await action(session);
    } finally {
      await session.close();
    }
  }

  Future<T> untilAbort<T>(Future<T> future) => Future.any([
    future,
    _abort.future.then<T>((_) => throw const _PiBranchAborted()),
  ]);

  Future<void> closeAll({bool force = false}) async {
    for (final session in opened) {
      try {
        await session.close(force: force);
      } on Object {
        // A child that already exited needs no further cleanup.
      }
    }
  }
}

Future<List<PiForkMessage>?> _listIn(
  _BranchRun run,
  PiBranchSession source,
  String sessionId,
) async {
  final current = _data(await run.untilAbort(source.getState()));
  // Never list candidates of a process that turned out to hold another session.
  if (current?['sessionId'] != sessionId) return null;
  final listed = _data(await run.untilAbort(source.getForkMessages()));
  final messages = _parseForkMessages(listed);
  if (messages == null) return null;
  return _boundedForkMessages(messages);
}

Future<String?> _cloneIn(
  _BranchRun run,
  PiBranchSession source,
  String sessionId,
  String? sessionName,
) async {
  final original = _data(await run.untilAbort(source.getState()));
  // Never clone from a process that turned out to hold another session.
  if (original?['sessionId'] != sessionId) return null;
  final cloned = await run.untilAbort(source.cloneBranch());
  if (cloned['success'] != true) return null;
  if (_data(cloned)?['cancelled'] == true) return null;
  var state = _data(await run.untilAbort(source.getState()));
  final newId = state?['sessionId'];
  if (newId is! String || newId == sessionId) return null;
  if (!_sessionIdPattern.hasMatch(newId)) return null;
  return _persistBranch(run, source, newId, state, sessionName);
}

Future<String?> _forkIn(
  _BranchRun run,
  PiBranchSession source,
  String sessionId,
  String entryId,
  String? sessionName,
) async {
  final original = _data(await run.untilAbort(source.getState()));
  // Never fork from a process that turned out to hold another session.
  if (original?['sessionId'] != sessionId) return null;
  final listed = _data(await run.untilAbort(source.getForkMessages()));
  final candidates = _parseForkMessages(listed);
  if (candidates == null) return null;
  // Only an id the session itself offers may be forked; a stale or forged id
  // would otherwise be accepted or rejected by Pi at random.
  if (!candidates.any((message) => message.entryId == entryId)) return null;
  final forked = await run.untilAbort(source.forkFrom(entryId));
  if (forked['success'] != true) return null;
  if (_data(forked)?['cancelled'] == true) return null;
  var state = _data(await run.untilAbort(source.getState()));
  final newId = state?['sessionId'];
  if (newId is! String || newId == sessionId) return null;
  if (!_sessionIdPattern.hasMatch(newId)) return null;
  return _persistBranch(run, source, newId, state, sessionName);
}

/// Names the branch when asked to and, when Pi has not written the session file
/// yet, forces the smallest explicit write that makes the branch durable.
/// Returns null when the branch still never reaches disk.
Future<String?> _persistBranch(
  _BranchRun run,
  PiBranchSession source,
  String newId,
  Map<String, Object?>? state,
  String? sessionName,
) async {
  final name = sessionName?.trim();
  var current = state;
  if (name != null && name.isNotEmpty) {
    await run.untilAbort(source.setSessionName(name));
    current = _data(await run.untilAbort(source.getState()));
  }
  if (!await _isPersisted(current)) {
    // Pi writes a branch lazily. An explicit session entry is the smallest
    // write that can make the branch durable; if it still leaves no file the
    // new id would not reopen, so the branch fails closed.
    final shortId = newId.substring(0, newId.length < 8 ? newId.length : 8);
    await run.untilAbort(
      source.setSessionName(
        name != null && name.isNotEmpty ? name : 'branch-$shortId',
      ),
    );
    current = _data(await run.untilAbort(source.getState()));
    if (!await _isPersisted(current)) return null;
  }
  return newId;
}

/// A second independent process proves the new id is on disk and opens.
Future<String?> _verifyBranch(_BranchRun run, String newId) async {
  final probe = await run.open(newId);
  try {
    final state = _data(await run.untilAbort(probe.getState()));
    if (state?['sessionId'] != newId) return null;
    final messages = state?['messageCount'];
    if (messages is! int || messages <= 0) return null;
    return newId;
  } finally {
    await probe.close();
  }
}

List<PiForkMessage>? _parseForkMessages(Map<String, Object?>? data) {
  if (data == null) return null;
  final raw = data['messages'];
  if (raw is! List) return null;
  final messages = <PiForkMessage>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final entryId = item['entryId'];
    if (entryId is! String || entryId.isEmpty) continue;
    final text = item['text'];
    messages.add(
      PiForkMessage(entryId: entryId, text: text is String ? text : ''),
    );
  }
  return messages;
}

List<PiForkMessage> _boundedForkMessages(List<PiForkMessage> messages) {
  final limit = messages.length > _maxForkMessages
      ? _maxForkMessages
      : messages.length;
  return [
    for (var i = 0; i < limit; i++)
      messages[i].text.length > _maxForkTextLength
          ? PiForkMessage(
              entryId: messages[i].entryId,
              text: messages[i].text.substring(0, _maxForkTextLength),
            )
          : messages[i],
  ];
}

Map<String, Object?>? _data(PiRpcResponse response) {
  if (response['success'] != true) return null;
  final data = response['data'];
  return data is Map ? data.cast<String, Object?>() : null;
}

Future<bool> _isPersisted(Map<String, Object?>? state) async {
  final path = state?['sessionFile'];
  if (path is! String || path.isEmpty) return false;
  final file = File(path);
  return await file.exists() && await file.length() > 0;
}
