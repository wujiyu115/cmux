part of 'chat_transcript_parser.dart';

/// Codex rollouts contain both UI events and model messages. A single turn
/// can contain both copies in either order, plus non-conversation context.
class CodexChatTranscriptParser implements ChatTranscriptParser {
  const CodexChatTranscriptParser();

  @override
  AgentCliFamily get family => AgentCliFamily.codex;

  @override
  List<ChatTranscriptRow> parse(List<int> bytes) {
    final rows = <ChatTranscriptRow>[];
    final tools = <String, List<int>>{};
    String? lastSource;
    final occurrences = <String, int>{};
    for (final line in _jsonLines(bytes)) {
      final source = _asString(line['type']);
      final at = _timestamp(line['timestamp']);
      final stamp = '${line['timestamp'] ?? ''}:$source';
      final index = occurrences.update(stamp, (i) => i + 1, ifAbsent: () => 0);
      final id = 'codex:$stamp:$index';
      if (source == 'compacted') {
        rows.add(
          ChatTranscriptRow(
            id: id,
            kind: ChatTranscriptRowKind.notice,
            text: 'compacted',
            at: at,
          ),
        );
        continue;
      }
      final payload = line['payload'];
      if (payload is! Map<String, Object?>) continue;
      void message(ChatTranscriptRowKind kind, String text) {
        final body = text.trim();
        if (body.isEmpty) return;
        if (kind == ChatTranscriptRowKind.user &&
            (body.startsWith('<environment_context>') ||
                body.startsWith('# AGENTS.md instructions for ') ||
                body.startsWith('<permissions instructions>') ||
                body.startsWith('<turn_aborted>'))) {
          return;
        }
        final last = rows.lastOrNull;
        if (lastSource != null &&
            lastSource != source &&
            last?.kind == kind &&
            last?.text == body) {
          lastSource = null;
          return;
        }
        rows.add(ChatTranscriptRow(id: id, kind: kind, text: body, at: at));
        lastSource = source;
      }

      final type = payload['type'];
      if (source == 'event_msg') {
        switch (type) {
          case 'user_message':
            message(ChatTranscriptRowKind.user, _asString(payload['message']));
          case 'agent_message':
            message(
              ChatTranscriptRowKind.assistant,
              _asString(payload['message']),
            );
          case 'agent_reasoning':
            message(ChatTranscriptRowKind.thought, _asString(payload['text']));
          case 'turn_aborted':
            // Explicit structured end of an aborted turn: any tool still
            // waiting for output was interrupted, not failed.
            _interruptOpenTools(rows, tools);
        }
        continue;
      }
      if (source != 'response_item') continue;
      final call = _asString(payload['call_id']);
      switch (type) {
        case 'message':
          final role = payload['role'];
          if (role != 'user' && role != 'assistant') continue;
          message(
            role == 'user'
                ? ChatTranscriptRowKind.user
                : ChatTranscriptRowKind.assistant,
            _content(payload['content']),
          );
        case 'reasoning':
          message(ChatTranscriptRowKind.thought, _content(payload['summary']));
        case 'function_call':
        case 'custom_tool_call':
          if (call.isEmpty) continue;
          // A repeated call record for an id that is still open is a replay
          // of the same call; keep the existing row and its state.
          if (tools[call]?.isNotEmpty ?? false) continue;
          final args = payload['arguments'];
          rows.add(
            ChatTranscriptRow(
              id: '$id#tool:$call',
              kind: ChatTranscriptRowKind.tool,
              toolName: _asString(payload['name']),
              detail: _toolDetail(args is String ? _tryJsonLine(args) : args),
              running: true,
              at: at,
            ),
          );
          _enqueueOpenTool(tools, call, rows.length - 1);
        case 'function_call_output':
        case 'custom_tool_call_output':
          final row = _takeOpenTool(tools, call);
          if (row == null) continue;
          final failed = _toolFailed(payload);
          rows[row] = rows[row].copyWith(
            running: false,
            failed: failed,
            interrupted: !failed && toolWasInterrupted(payload),
            durationMs: _explicitDurationMs(payload),
            text: _clip(
              _content(payload['output']),
              ClaudeStyleChatTranscriptParser.maxToolText,
            ),
          );
      }
    }
    return rows;
  }

  /// Codex rollouts do not always carry a result status. Only an explicit
  /// failure marker from the payload counts; anything else stays optimistic.
  bool _toolFailed(Map<String, Object?> payload) {
    if (payload['is_error'] == true || payload['failed'] == true) return true;
    if (payload['status'] == 'failed' || payload['status'] == 'declined') {
      return true;
    }
    final error = payload['error'];
    return error != null && error != '' && error != false;
  }

  String _content(Object? value) {
    if (value is String) return value;
    if (value is! List) return '';
    return _joinBlocks([
      for (final block in value)
        if (block is Map<String, Object?>) _asString(block['text']),
    ]);
  }
}
