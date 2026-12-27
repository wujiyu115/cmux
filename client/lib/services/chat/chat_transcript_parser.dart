import 'dart:convert';

import '../cli/sessions/agent_cli_sessions.dart';
import 'chat_transcript_row.dart';
import 'tool_interruption.dart';

part 'codex_chat_transcript_parser.dart';
part 'opencode_chat_transcript_parser.dart';

/// Turns one agent CLI session store into rendered rows.
///
/// A parser is called with the whole session file on every change: agent CLIs
/// rewrite early records (titles, costs, streaming assistant blocks), so an
/// incremental append-only parse would drift. Files are a few hundred KB in
/// practice and the caller polls at human speed, so a full pass is cheaper
/// than reconciling patches.
abstract interface class ChatTranscriptParser {
  /// Store family this parser understands.
  AgentCliFamily get family;

  /// Rows in conversation order, oldest first.
  List<ChatTranscriptRow> parse(List<int> bytes);
}

/// The parser for a family, or null when its store has no parser yet.
ChatTranscriptParser? chatTranscriptParserFor(AgentCliFamily family) =>
    switch (family) {
      AgentCliFamily.claude || AgentCliFamily.qoder =>
        const ClaudeStyleChatTranscriptParser(AgentCliFamily.claude),
      AgentCliFamily.pi ||
      AgentCliFamily.ohMyPi => const PiChatTranscriptParser(),
      AgentCliFamily.codex => const CodexChatTranscriptParser(),
      AgentCliFamily.opencode => const OpencodeChatTranscriptParser(),
    };

/// Claude Code / Qoder session JSONL (`~/.claude/projects/…/*.jsonl`).
///
/// Records are `{type, message, uuid, timestamp, isSidechain, …}` where
/// `message.content` is either a string or a block list of `text`,
/// `thinking`, `tool_use`, `tool_result`. Everything else in the file is
/// bookkeeping (`attachment`, `file-history-snapshot`, `mode`,
/// `permission-mode`, `cost-state`, `last-prompt`, hook summaries) and is
/// skipped rather than shown as conversation.
class ClaudeStyleChatTranscriptParser implements ChatTranscriptParser {
  const ClaudeStyleChatTranscriptParser(this.family);

  @override
  final AgentCliFamily family;

  /// Tool output is context, not conversation: long results are clipped so one
  /// `cat` of a big file cannot dominate the transcript (and the wire payload
  /// to the phone).
  static const int maxToolText = 4000;

  /// One-line tool target length.
  static const int maxDetail = 120;

  @override
  List<ChatTranscriptRow> parse(List<int> bytes) {
    final rows = <ChatTranscriptRow>[];
    final openTools = <String, List<int>>{};

    for (final line in _jsonLines(bytes)) {
      // Subagent traffic belongs to the subagent's own conversation.
      if (line['isSidechain'] == true) continue;
      final at = _timestamp(line['timestamp']);
      switch (line['type']) {
        case 'user':
          if (line['isMeta'] == true) continue;
          _appendUser(line, at, rows, openTools);
        case 'assistant':
          _appendAssistant(line, at, rows, openTools);
        case 'system':
          if (line['subtype'] == 'compact_boundary') {
            _add(
              rows,
              ChatTranscriptRow(
                id: 'system:${line['uuid'] ?? rows.length}',
                kind: ChatTranscriptRowKind.notice,
                text: 'compacted',
                at: at,
              ),
            );
          }
      }
    }

    // A tool call with no result yet is still running.
    for (final indices in openTools.values) {
      for (final index in indices) {
        if (index < 0 || index >= rows.length) continue;
        rows[index] = rows[index].copyWith(running: true);
      }
    }
    return rows;
  }

  void _appendUser(
    Map<String, Object?> line,
    DateTime? at,
    List<ChatTranscriptRow> rows,
    Map<String, List<int>> openTools,
  ) {
    final message = line['message'];
    if (message is! Map<String, Object?>) return;
    final content = message['content'];
    final baseId = _idOf(line, message);
    if (content is String) {
      if (content.trim().isEmpty) return;
      _add(
        rows,
        ChatTranscriptRow(
          id: '$baseId#text',
          kind: ChatTranscriptRowKind.user,
          text: content,
          at: at,
        ),
      );
      return;
    }
    if (content is! List) return;
    final toolResultCount = content
        .where((block) => block is Map && block['type'] == 'tool_result')
        .length;
    var index = 0;
    for (final block in content) {
      if (block is! Map<String, Object?>) continue;
      switch (block['type']) {
        case 'text':
          final text = _asString(block['text']);
          if (text.trim().isEmpty) continue;
          _add(
            rows,
            ChatTranscriptRow(
              id: '$baseId#text$index',
              kind: ChatTranscriptRowKind.user,
              text: text,
              at: at,
            ),
          );
        case 'tool_result':
          final toolUseId = _asString(block['tool_use_id']);
          final rowIndex = _takeOpenTool(openTools, toolUseId);
          if (rowIndex == null) continue;
          final metadata = _claudeToolUseResult(
            line['toolUseResult'],
            toolUseId,
            single: toolResultCount == 1,
          );
          final failed = block['is_error'] == true || block['failed'] == true;
          final interrupted =
              !failed &&
              (toolWasInterrupted(block) || toolWasInterrupted(metadata));
          final output = _toolResultText(block['content']);
          rows[rowIndex] = rows[rowIndex].copyWith(
            text: _clip(output, maxToolText),
            running: false,
            failed: failed,
            interrupted: interrupted,
            durationMs: _explicitDurationMs(block, metadata),
          );
      }
      index++;
    }
  }

  void _appendAssistant(
    Map<String, Object?> line,
    DateTime? at,
    List<ChatTranscriptRow> rows,
    Map<String, List<int>> openTools,
  ) {
    final message = line['message'];
    if (message is! Map<String, Object?>) return;
    final content = message['content'];
    final baseId = _idOf(line, message);
    if (content is String) {
      if (content.trim().isEmpty) return;
      _replaceOrAdd(
        rows,
        ChatTranscriptRow(
          id: '$baseId#text',
          kind: ChatTranscriptRowKind.assistant,
          text: content,
          at: at,
        ),
      );
      return;
    }
    if (content is! List) return;

    // Streaming rewrites the same message id as more blocks land, so rows are
    // keyed by block position kind and replaced in place. Consecutive text (or
    // thinking) blocks of one message read as one paragraph run, and a tool
    // call interrupts that run, so the block order is preserved.
    final runs = <String, List<String>>{};
    var runIndex = 0;
    String? runKind;
    void flushRun() {
      final kind = runKind;
      if (kind == null) return;
      final parts = runs.remove(kind) ?? const <String>[];
      runKind = null;
      final text = _joinBlocks(parts);
      if (text.isEmpty) return;
      _replaceOrAdd(
        rows,
        ChatTranscriptRow(
          id: '$baseId#$kind${runIndex - 1}',
          kind: kind == 'thinking'
              ? ChatTranscriptRowKind.thought
              : ChatTranscriptRowKind.assistant,
          text: text,
          at: at,
        ),
      );
    }

    var anonTools = 0;
    for (final block in content) {
      if (block is! Map<String, Object?>) continue;
      final type = _asString(block['type']);
      if (type == 'text' || type == 'thinking') {
        if (runKind != type) {
          flushRun();
          runKind = type;
          runIndex++;
          runs[type] = [];
        }
        runs[type]!.add(
          _asString(type == 'text' ? block['text'] : block['thinking']),
        );
        continue;
      }
      if (type != 'tool_use') continue;
      flushRun();
      final toolId = _asString(block['id']);
      final row = ChatTranscriptRow(
        id: '$baseId#tool:${toolId.isEmpty ? 'anon${anonTools++}' : toolId}',
        kind: ChatTranscriptRowKind.tool,
        toolName: _asString(block['name']),
        detail: _toolDetail(block['input']),
        running: true,
        at: at,
      );
      final existing = rows.indexWhere((r) => r.id == row.id);
      if (existing >= 0) {
        // Streaming rewrites the same tool call: keep whatever state was
        // already recorded, so a known failure never looks alive again.
        final previous = rows[existing];
        rows[existing] = row.copyWith(
          text: previous.text,
          detail: previous.detail,
          running: previous.running,
          failed: previous.failed,
          interrupted: previous.interrupted,
          durationMs: previous.durationMs,
        );
        if (previous.running) _enqueueOpenTool(openTools, toolId, existing);
      } else {
        rows.add(row);
        _enqueueOpenTool(openTools, toolId, rows.length - 1);
      }
    }
    flushRun();
  }

  /// Rows keyed by id are replaced in place; a brand-new id appends.
  void _replaceOrAdd(List<ChatTranscriptRow> rows, ChatTranscriptRow row) {
    final existing = rows.indexWhere((r) => r.id == row.id);
    if (existing >= 0) {
      rows[existing] = row;
      return;
    }
    rows.add(row);
  }

  void _add(List<ChatTranscriptRow> rows, ChatTranscriptRow row) {
    if (row.isEmpty) return;
    rows.add(row);
  }

  /// Assistant records carry `message.id`; fall back to the record uuid so a
  /// store that omits it still gets stable ids.
  String _idOf(Map<String, Object?> line, Map<String, Object?> message) {
    final id = _asString(message['id']);
    if (id.isNotEmpty) return id;
    final uuid = _asString(line['uuid']);
    return uuid.isNotEmpty ? uuid : 'row';
  }
}

/// pi / oh-my-pi session JSONL (`~/.pi/agent/sessions/…/*.jsonl`).
///
/// Every entry is `{type, id, parentId, timestamp}`; conversation lives in
/// `message` entries whose `message.role` is `user`, `assistant`, or
/// `toolResult`. Assistant content is a block list of `text`, `thinking`, and
/// `toolCall` (`{id, name, arguments}`); a `toolResult` carries the matching
/// `toolCallId`, so tool output is attached to the call it answers.
/// `session`, `model_change`, `thinking_level_change` are bookkeeping;
/// `compaction` is shown as the same notice Claude's `compact_boundary` gets.
class PiChatTranscriptParser implements ChatTranscriptParser {
  const PiChatTranscriptParser();

  static const int maxToolText = ClaudeStyleChatTranscriptParser.maxToolText;
  static const int maxDetail = ClaudeStyleChatTranscriptParser.maxDetail;

  @override
  AgentCliFamily get family => AgentCliFamily.pi;

  /// Walk from the newest message so a long session only materializes its
  /// visible tail. Keep results until the matching earlier tool call is seen.
  List<ChatTranscriptRow> parseHistory(
    List<dynamic> messages, {
    int limit = 160,
  }) {
    final reversed = <ChatTranscriptRow>[];
    // Multiple results can share a provider call id; walking backwards means
    // they are pushed newest-first and consumed last-first per open call.
    final results = <String, List<Map<String, Object?>>>{};
    for (var i = messages.length - 1; i >= 0 && reversed.length < limit; i--) {
      final message = messages[i];
      if (message is! Map<String, Object?>) continue;
      if (message['role'] == 'toolResult') {
        final id = message['toolCallId'];
        if (id is String && id.isNotEmpty) {
          results.putIfAbsent(id, () => []).add(message);
        }
        continue;
      }
      final rows = <ChatTranscriptRow>[];
      final tools = <String, List<int>>{};
      _appendMessage({'id': 'history-$i', 'message': message}, rows, tools);
      for (final id in tools.keys.toList()) {
        final pending = results[id];
        if (pending == null) continue;
        while (pending.isNotEmpty && (tools[id]?.isNotEmpty ?? false)) {
          final result = pending.removeLast();
          _appendMessage({'message': result}, rows, tools);
        }
        if (pending.isEmpty) results.remove(id);
      }
      reversed.addAll(rows.reversed.take(limit - reversed.length));
    }
    return reversed.reversed.toList();
  }

  List<ChatTranscriptRow> parseMessage(Map message, String id) {
    final rows = <ChatTranscriptRow>[];
    _appendMessage(
      {'id': id, 'message': message, 'timestamp': message['timestamp']},
      rows,
      {},
    );
    return rows;
  }

  @override
  List<ChatTranscriptRow> parse(List<int> bytes) {
    final rows = <ChatTranscriptRow>[];
    final openTools = <String, List<int>>{};

    for (final line in _jsonLines(bytes)) {
      switch (line['type']) {
        case 'message':
          _appendMessage(line, rows, openTools);
        case 'compaction':
          rows.add(
            ChatTranscriptRow(
              id: 'compaction:${line['id'] ?? rows.length}',
              kind: ChatTranscriptRowKind.notice,
              text: 'compacted',
              at: _timestamp(line['timestamp']),
            ),
          );
      }
    }

    // A call with no result entry yet is still running.
    for (final indices in openTools.values) {
      for (final index in indices) {
        if (index < 0 || index >= rows.length) continue;
        rows[index] = rows[index].copyWith(running: true);
      }
    }
    return rows;
  }

  void _appendMessage(
    Map<String, Object?> line,
    List<ChatTranscriptRow> rows,
    Map<String, List<int>> openTools,
  ) {
    final message = line['message'];
    if (message is! Map) return;
    final baseId = _asString(line['id']);
    final at =
        _timestamp(line['timestamp']) ?? _timestamp(message['timestamp']);
    final content = message['content'];

    switch (_asString(message['role'])) {
      case 'user':
        if (content is String) {
          if (content.trim().isEmpty) return;
          rows.add(
            ChatTranscriptRow(
              id: '$baseId#text',
              kind: ChatTranscriptRowKind.user,
              text: content,
              at: at,
            ),
          );
          return;
        }
        if (content is! List) return;
        var index = 0;
        for (final block in content) {
          if (block is! Map) continue;
          if (block['type'] != 'text') continue;
          final text = _asString(block['text']);
          if (text.trim().isEmpty) continue;
          rows.add(
            ChatTranscriptRow(
              id: '$baseId#text$index',
              kind: ChatTranscriptRowKind.user,
              text: text,
              at: at,
            ),
          );
          index++;
        }
      case 'assistant':
        if (content is String) {
          if (content.trim().isEmpty) return;
          rows.add(
            ChatTranscriptRow(
              id: '$baseId#text',
              kind: ChatTranscriptRowKind.assistant,
              text: content,
              at: at,
            ),
          );
          return;
        }
        if (content is! List) return;
        // Consecutive text (or thinking) blocks of one message are one
        // paragraph run; a tool call interrupts the run.
        final runs = <String, List<String>>{};
        var runIndex = 0;
        String? runKind;
        void flushRun() {
          final kind = runKind;
          if (kind == null) return;
          final parts = runs.remove(kind) ?? const <String>[];
          runKind = null;
          final text = _joinBlocks(parts);
          if (text.isEmpty) return;
          rows.add(
            ChatTranscriptRow(
              id: '$baseId#$kind${runIndex - 1}',
              kind: kind == 'thinking'
                  ? ChatTranscriptRowKind.thought
                  : ChatTranscriptRowKind.assistant,
              text: text,
              at: at,
            ),
          );
        }

        var anonTools = 0;
        for (final block in content) {
          if (block is! Map) continue;
          final type = _asString(block['type']);
          if (type == 'text' || type == 'thinking') {
            if (runKind != type) {
              flushRun();
              runKind = type;
              runIndex++;
              runs[type] = [];
            }
            runs[type]!.add(
              _asString(type == 'text' ? block['text'] : block['thinking']),
            );
            continue;
          }
          if (type != 'toolCall') continue;
          flushRun();
          final toolId = _asString(block['id']);
          final row = ChatTranscriptRow(
            id: '$baseId#tool:${toolId.isEmpty ? 'anon${anonTools++}' : toolId}',
            kind: ChatTranscriptRowKind.tool,
            toolName: _asString(block['name']),
            detail: _toolDetail(block['arguments']),
            running: true,
            at: at,
          );
          final existing = rows.indexWhere((r) => r.id == row.id);
          if (existing >= 0) {
            final previous = rows[existing];
            rows[existing] = row.copyWith(
              text: previous.text,
              detail: previous.detail,
              running: previous.running,
              failed: previous.failed,
              interrupted: previous.interrupted,
              durationMs: previous.durationMs,
            );
            if (previous.running) {
              _enqueueOpenTool(openTools, toolId, existing);
            }
          } else {
            rows.add(row);
            _enqueueOpenTool(openTools, toolId, rows.length - 1);
          }
        }
        flushRun();
        // A turn ended by the user/cancellation is an explicit structured
        // interruption signal for calls that were still open.
        final stopReason = _asString(message['stopReason']).toLowerCase();
        if (isToolInterruptionStatus(stopReason)) {
          _interruptOpenTools(rows, openTools);
        }
      case 'toolResult':
        final toolId = _asString(message['toolCallId']);
        final rowIndex = _takeOpenTool(openTools, toolId);
        if (rowIndex == null) return;
        final output = _toolResultText(content);
        final failed =
            message['isError'] == true ||
            message['is_error'] == true ||
            message['failed'] == true;
        final interrupted = !failed && toolWasInterrupted(message);
        final durationMs = _explicitDurationMs(message, line);
        if (output.isEmpty) {
          rows[rowIndex] = rows[rowIndex].copyWith(
            running: false,
            failed: failed,
            interrupted: interrupted,
            durationMs: durationMs,
          );
          return;
        }
        rows[rowIndex] = rows[rowIndex].copyWith(
          text: _clip(output, maxToolText),
          running: false,
          failed: failed,
          interrupted: interrupted,
          durationMs: durationMs,
        );
    }
  }
}

// ---------------------------------------------------------------------------
// Field helpers
// ---------------------------------------------------------------------------
String _asString(Object? raw) => raw is String ? raw : '';

/// pi stores epoch numbers (seconds or milliseconds), Claude an ISO string.
DateTime? _timestamp(Object? raw) {
  if (raw is num) {
    final ms = raw.abs() < 100000000000 ? (raw * 1000).round() : raw.round();
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }
  if (raw is! String || raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toUtc();
}

/// Consecutive text blocks of one message are one paragraph run.
String _joinBlocks(List<String> parts) {
  final kept = [
    for (final part in parts)
      if (part.trim().isNotEmpty) part.trimRight(),
  ];
  return kept.join('\n\n');
}

/// Tool result content is a string or a block list of `{type: text, text: …}`.
String _toolResultText(Object? raw) {
  if (raw is String) return raw;
  if (raw is! List) return '';
  final parts = <String>[];
  for (final block in raw) {
    if (block is Map && block['type'] == 'text') {
      parts.add(_asString(block['text']));
    }
  }
  return _joinBlocks(parts);
}

/// One-line summary of a tool call, chosen by the argument that identifies its
/// target for this CLI family.
String _toolDetail(Object? input) {
  if (input is! Map<String, Object?>) return '';
  for (final key in const [
    'command',
    'cmd',
    'file_path',
    'notebook_path',
    'path',
    'pattern',
    'url',
    'query',
    'description',
    'prompt',
    'skill',
  ]) {
    final value = input[key];
    if (value is String && value.trim().isNotEmpty) {
      return _clip(
        value.trim().split('\n').first,
        ClaudeStyleChatTranscriptParser.maxDetail,
      );
    }
  }
  if (input.isEmpty) return '';
  return _clip(jsonEncode(input), ClaudeStyleChatTranscriptParser.maxDetail);
}

String _clip(String value, int limit) {
  final collapsed = value.replaceAll('\r\n', '\n').trimRight();
  return collapsed.length > limit
      ? '${collapsed.substring(0, limit)}…'
      : collapsed;
}

/// Provider-supplied timing only. A missing or subsecond value is unknown.
int? _explicitDurationMs([Map? primary, Map? metadata]) {
  for (final source in [primary, metadata]) {
    if (source == null) continue;
    for (final key in const [
      'durationMs',
      'duration_ms',
      'elapsedMs',
      'elapsed_ms',
      'duration',
    ]) {
      final value = ChatTranscriptRow.normalizeDurationMs(source[key]);
      if (value != null) return value;
    }
  }
  return null;
}

Map? _claudeToolUseResult(
  Object? raw,
  String toolUseId, {
  required bool single,
}) {
  if (raw is! Map) return null;
  if (single) return raw;
  for (final key in const ['tool_use_id', 'toolUseId', 'toolUseID']) {
    final id = _asString(raw[key]);
    if (id.isNotEmpty) return id == toolUseId ? raw : null;
  }
  return null;
}

/// Open calls are queued per provider id: a reused id must keep each call's
/// result distinct, and a streaming/replayed rewrite must not enqueue twice.
void _enqueueOpenTool(Map<String, List<int>> openTools, String id, int index) {
  if (id.isEmpty) return;
  final queue = openTools.putIfAbsent(id, () => <int>[]);
  if (!queue.contains(index)) queue.add(index);
}

int? _takeOpenTool(Map<String, List<int>> openTools, String id) {
  if (id.isEmpty) return null;
  final queue = openTools[id];
  if (queue == null || queue.isEmpty) return null;
  final index = queue.removeAt(0);
  if (queue.isEmpty) openTools.remove(id);
  return index;
}

void _interruptOpenTools(
  List<ChatTranscriptRow> rows,
  Map<String, List<int>> openTools,
) {
  for (final queue in openTools.values) {
    for (final index in queue) {
      if (index < 0 || index >= rows.length) continue;
      rows[index] = rows[index].copyWith(running: false, interrupted: true);
    }
  }
  openTools.clear();
}

List<Map<String, Object?>> _jsonLines(List<int> bytes) {
  final text = utf8.decode(bytes, allowMalformed: true);
  return [
    for (final line in const LineSplitter().convert(text))
      if (_tryJsonLine(line) case final json?) json,
  ];
}

Map<String, Object?>? _tryJsonLine(String line) {
  if (line.isEmpty) return null;
  try {
    final decoded = jsonDecode(line);
    return decoded is Map<String, Object?> ? decoded : null;
  } on Object {
    return null;
  }
}
