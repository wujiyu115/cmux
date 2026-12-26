import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/runtime_target.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import '../cli/sessions/opencode_store.dart';
import '../storage/runtime_context.dart';
import 'chat_transcript_parser.dart';
import 'chat_transcript_row.dart';
import 'chat_turn_monitor.dart';
import 'pending_chat_prompt.dart';
import 'rpc_chat.dart';

/// Live chat transcript of one pane's agent CLI session.
///
/// Native chat delegates to [rpc]. Other agents run in the terminal and publish
/// session files through their runtime's filesystem.
///
/// Polling at human speed rather than watching the file keeps WSL cheap — every
/// `WslFilesystem` stat is a `wsl.exe` spawn, so a native watch would be a
/// process per event.
class ChatTranscriptSession {
  ChatTranscriptSession({
    required this.paneId,
    required Future<RuntimeContext> Function(RuntimeTarget target)
    resolveContext,
    required RuntimeTarget Function() target,
    required String Function() directory,
    required DateTime startedAt,
    this.expectOwnSession = false,
    this.sameTerminalCommand,
    this.expectedFamily,
    this.resume,
    this.rpc,
    AgentCliSessionService? sessionService,
    this.pollInterval = const Duration(milliseconds: 800),
    this.maxBytes = 4 << 20,
    this.slack = const Duration(minutes: 2),
  }) : _resolveContext = resolveContext,
       _target = target,
       _directory = directory,
       _startedAt = startedAt,
       _sessions =
           sessionService ??
           AgentCliSessionService(resolveContext: resolveContext);

  final String paneId;

  /// Upper bound on one read. A long agent session can reach megabytes of
  /// tool output; the transcript only needs the recent tail.
  final int maxBytes;

  final Duration pollInterval;

  /// How far before the pane started a session file may have been written and
  /// still count as this pane's. Resumed sessions keep their original creation
  /// time but get a fresh mtime.
  final Duration slack;

  /// Set for a pane that started its own agent (see
  /// `WorkspaceTerminalSessionOps.startChatAgent`).
  ///
  /// Such a pane can only own a session it created, so it must never fall back
  /// to borrowing one. Some CLIs (`pi`, `oh-my-pi`) write no session file until
  /// the first prompt, so right after launch there is deliberately nothing to
  /// read; without this the pane would publish — and let the composer type
  /// into — some other window's live conversation while its own agent boots.
  final bool expectOwnSession;

  /// A manually launched command may exit or be replaced while viewing its PTY.
  final bool Function()? sameTerminalCommand;
  final AgentCliFamily? expectedFamily;
  final RpcChat? rpc;
  ChatTurnMonitor? _changes;
  ChatTurnMonitor? get changes => _changes;

  void trackChanges() {
    if (_disposed) return;
    _changes ??= ChatTurnMonitor(
      transcript,
      _target,
      _directory,
      _resolveContext,
    );
  }

  final AgentCliSessionRecord? resume;

  final Future<RuntimeContext> Function(RuntimeTarget target) _resolveContext;
  final RuntimeTarget Function() _target;
  final String Function() _directory;
  final DateTime _startedAt;
  final AgentCliSessionService _sessions;

  final _transcript = ValueNotifier<ChatTranscriptSnapshot>(
    const ChatTranscriptSnapshot(
      unavailable: ChatTranscriptUnavailable.noSessionFile,
    ),
  );

  Timer? _timer;
  ChatTranscriptParser? _parser;
  String? _path;
  String? _sessionId;
  AgentCliFamily? _family;
  bool _borrowed = false;
  (String, int, DateTime)? _lastRead;
  bool _resolving = false;

  /// The prompt the user just typed, until the store shows it landing.
  ///
  /// Resolution can only guess before the first prompt: two panes in one
  /// directory, or a session another window keeps writing, look identical to a
  /// resumed session. Sending settles it — the CLI records the prompt in the
  /// file its pane's agent is actually appending to, so a prompt that shows up
  /// in a different file than the one being read is proof of the real owner.
  PendingChatPrompt? _pendingPrompt;
  bool _refreshing = false;
  bool _disposed = false;

  /// Rows for the UI and the paired phone; identical payload either way.
  ValueListenable<ChatTranscriptSnapshot> get transcript =>
      rpc?.transcript ?? _transcript;

  /// Store file being read, once resolved.
  String? get resolvedPath => _path;

  /// Announces a prompt that was just written to the pane's PTY, so the next
  /// polls can follow it to the session file that receives it.
  void markPromptSent(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || resume != null) return;
    _pendingPrompt = PendingChatPrompt(trimmed, _transcript.value);
  }

  /// Keep the resolved file and any pending delivery check across view changes.
  void pausePolling() {
    _timer?.cancel();
    _timer = null;
  }

  /// Starts polling. Idempotent.
  void start() {
    if (_disposed || _timer != null) return;
    if (rpc != null) {
      unawaited(rpc!.start());
      return;
    }
    unawaited(_refresh());
    _timer = Timer.periodic(pollInterval, (_) => unawaited(_refresh()));
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _changes?.dispose();
    _changes = null;
    rpc?.dispose();
    _transcript.dispose();
  }

  /// One poll, awaited. The poll timer cannot be awaited; tests and the
  /// "refresh now" affordance need the deterministic form.
  Future<void> refreshNow() => _refresh();

  Future<void> _refresh() async {
    if (_disposed || _refreshing || rpc != null) return;
    _refreshing = true;
    try {
      final family = expectedFamily;
      if (family != null && chatTranscriptParserFor(family) == null) {
        _emit(
          const ChatTranscriptSnapshot(
            unavailable: ChatTranscriptUnavailable.unsupportedFamily,
          ),
        );
        return;
      }
      if (_path == null) await _resolveFile();
      if (_disposed) return;
      final path = _path;
      if (path == null || _parser == null) {
        _emit(
          ChatTranscriptSnapshot(
            rows: _transcript.value.rows,
            unavailable: _unavailable(),
          ),
        );
        return;
      }
      final context = await _resolveContext(_target());
      if (_disposed) return;
      final fs = context.filesystem;
      final stat = await fs.stat(path);
      if (_disposed) return;
      if (!stat.isFile) {
        // The CLI removed or rotated the file; look again from scratch.
        _forget();
        _emit(
          const ChatTranscriptSnapshot(
            unavailable: ChatTranscriptUnavailable.noSessionFile,
          ),
        );
        return;
      }
      final size = stat.size ?? 0;
      final modified = stat.mtime;
      // OpenCode updates sibling files or the WAL without touching metadata.
      final version = modified == null || _family == AgentCliFamily.opencode
          ? null
          : (path, size, modified);
      // A pending prompt can land in another file even if this file is idle.
      if (version != null &&
          version == _lastRead &&
          _pendingPrompt == null &&
          _transcript.value.unavailable == null) {
        return;
      }
      final offset = size > maxBytes ? size - maxBytes : 0;
      final bytes = _family == AgentCliFamily.opencode
          ? await OpencodeStore.read(context, path, _sessionId!, maxBytes)
          : size == 0
          ? const <int>[]
          : await fs.readBytesRange(path, offset, size - offset) ??
                const <int>[];
      if (_disposed) return;
      var rows = _parser!.parse(bytes);
      _lastRead = bytes.length == size - offset ? version : null;
      final pending = _pendingPrompt;
      if (pending != null &&
          pending.landed(
            ChatTranscriptSnapshot(
              rows: rows,
              family: _family?.name,
              sessionId: _sessionId,
            ),
          )) {
        _pendingPrompt = null;
        _borrowed = false;
      } else if (pending != null) {
        // The prompt went into some other file, so that file — not this one —
        // is the pane's session. Render it now rather than one poll later.
        rows = await _followPendingPrompt(context, path: path) ?? rows;
        if (_disposed) return;
      }
      _emit(
        ChatTranscriptSnapshot(
          rows: rows,
          sessionId: _sessionId,
          family: _family?.name,
          busy: _isBusy(rows),
          borrowed: _borrowed,
        ),
      );
    } on Object {
      if (_disposed) return;
      _emit(
        ChatTranscriptSnapshot(
          rows: _transcript.value.rows,
          unavailable: ChatTranscriptUnavailable.readFailed,
        ),
      );
    } finally {
      _refreshing = false;
    }
  }

  /// Rebinds to whichever session file the prompt actually landed in, and
  /// returns the rows of that file so they can be shown on the same poll.
  ///
  /// Check files modified since submission (allowing for coarse mtimes).
  /// Only the newest prompt in each candidate can establish a new binding.
  Future<List<ChatTranscriptRow>?> _followPendingPrompt(
    RuntimeContext context, {
    required String path,
  }) async {
    final prompt = _pendingPrompt;
    if (prompt == null) return null;
    if (DateTime.now().difference(prompt.sentAt).inSeconds > 20) {
      _pendingPrompt = null;
      return null;
    }
    final directory = _directory().trim();
    if (directory.isEmpty) return null;
    final List<AgentCliSessionRecord> records;
    try {
      records = await _sessions.listSessions(
        target: _target(),
        directory: directory,
        family: expectedFamily,
      );
    } on Object {
      return null;
    }
    if (_disposed) return null;
    final recent = prompt.sentAt.subtract(const Duration(seconds: 2));
    for (final record in records) {
      final candidate = record.filePath;
      if (candidate == null ||
          (candidate == path && record.sessionId == _sessionId)) {
        continue;
      }
      final parser = chatTranscriptParserFor(record.family);
      if (parser == null) continue;
      final updated = record.updatedAt;
      if (updated != null && updated.isBefore(recent)) continue;
      final int size;
      try {
        final stat = await context.filesystem.stat(candidate);
        if (!stat.isFile) continue;
        size = stat.size ?? 0;
      } on Object {
        continue;
      }
      if (size == 0) continue;
      final offset = size > maxBytes ? size - maxBytes : 0;
      final List<int> bytes;
      try {
        bytes = record.family == AgentCliFamily.opencode
            ? await OpencodeStore.read(
                context,
                candidate,
                record.sessionId,
                maxBytes,
              )
            : await context.filesystem.readBytesRange(
                    candidate,
                    offset,
                    size - offset,
                  ) ??
                  const <int>[];
      } on Object {
        continue;
      }
      if (_disposed || _pendingPrompt != prompt) return null;
      final rows = parser.parse(bytes);
      if (!prompt.landed(
        ChatTranscriptSnapshot(
          rows: rows,
          family: record.family.name,
          sessionId: record.sessionId,
        ),
      )) {
        continue;
      }
      _path = candidate;
      _sessionId = record.sessionId;
      _family = record.family;
      // A prompt that landed here settles the question the guess could not.
      _borrowed = false;
      _parser = parser;
      _pendingPrompt = null;
      return rows;
    }
    return null;
  }

  /// Newest session file bound to this pane's cwd that a parser understands.
  Future<void> _resolveFile() async {
    if (_resolving) return;
    if (resume case final chosen?) {
      _path = chosen.filePath;
      _sessionId = chosen.sessionId;
      _family = chosen.family;
      _parser = chatTranscriptParserFor(chosen.family);
      return;
    }
    final directory = _directory().trim();
    if (directory.isEmpty) return;
    _resolving = true;
    try {
      final records = await _sessions.listSessions(
        target: _target(),
        directory: directory,
        family: expectedFamily,
      );
      if (_disposed) return;
      final floor = expectOwnSession ? _startedAt : _startedAt.subtract(slack);
      AgentCliSessionRecord? own;
      AgentCliSessionRecord? borrowed;
      for (final record in records) {
        if (record.filePath == null) continue;
        if (chatTranscriptParserFor(record.family) == null) continue;
        // A pane can only own a session its PTY started. A session another
        // window is still writing keeps a fresh mtime forever, so mtime alone
        // would let one pane publish — and answer for — another's conversation.
        final created = record.createdAt;
        if (created != null && !created.isBefore(floor)) {
          own = record;
          break;
        }
        // Borrowed means "this file moved after the pane existed": a resumed
        // session appends its startup records, while another window's session
        // was already running when the pane launched and proves nothing here.
        // A pane whose own agent is starting has nothing to borrow: its file
        // simply does not exist yet.
        if (expectOwnSession) continue;
        final updated = record.updatedAt;
        if (updated != null && updated.isBefore(_startedAt)) continue;
        borrowed ??= record;
      }
      final chosen = own ?? borrowed;
      if (chosen == null) return;
      _path = chosen.filePath;
      _sessionId = chosen.sessionId;
      _family = chosen.family;
      _borrowed = own == null;
      _parser = chatTranscriptParserFor(chosen.family);
    } on Object {
      // A backend that cannot scan (SSH without the agent installed, a WSL
      // distro that stopped) just leaves the pane unresolved.
    } finally {
      _resolving = false;
    }
  }

  void _forget() {
    _lastRead = null;
    _path = null;
    _sessionId = null;
    _family = null;
    _borrowed = false;
    _parser = null;
  }

  ChatTranscriptUnavailable _unavailable() {
    if (_directory().trim().isEmpty) {
      return ChatTranscriptUnavailable.noDirectory;
    }
    if (_path != null) return ChatTranscriptUnavailable.unsupportedFamily;
    return ChatTranscriptUnavailable.noSessionFile;
  }

  /// A turn is in flight while the newest row is a prompt with no answer yet,
  /// or while a tool call has no result.
  static bool _isBusy(List<ChatTranscriptRow> rows) {
    if (rows.isEmpty) return false;
    for (final row in rows.reversed) {
      if (row.kind == ChatTranscriptRowKind.user) return true;
      if (row.kind == ChatTranscriptRowKind.tool && row.running) return true;
      if (row.kind == ChatTranscriptRowKind.thought) return true;
      if (row.kind == ChatTranscriptRowKind.assistant) {
        return false;
      }
    }
    return false;
  }

  void _emit(ChatTranscriptSnapshot snapshot) {
    if (_disposed) return;
    if (_transcript.value == snapshot) return;
    _transcript.value = snapshot;
  }
}
