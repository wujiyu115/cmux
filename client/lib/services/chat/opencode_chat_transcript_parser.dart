part of 'chat_transcript_parser.dart';

/// Normalized OpenCode parts from the SQLite and multi-file stores.
class OpencodeChatTranscriptParser implements ChatTranscriptParser {
  const OpencodeChatTranscriptParser();
  @override
  AgentCliFamily get family => AgentCliFamily.opencode;

  @override
  List<ChatTranscriptRow> parse(List<int> bytes) {
    final rows = <ChatTranscriptRow>[];
    for (final line in _jsonLines(bytes)) {
      final part = line['part'];
      final id = _asString(line['id']);
      if (part is! Map<String, Object?> ||
          id.isEmpty ||
          part['synthetic'] == true ||
          part['ignored'] == true) {
        continue;
      }
      final ms = line['at'];
      final at = ms is int
          ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
          : null;
      final role = line['role'];
      if (role != 'user' && role != 'assistant') continue;
      switch (part['type']) {
        case 'text':
        case 'reasoning':
          final text = _asString(part['text']);
          if (text.trim().isEmpty) continue;
          rows.add(
            ChatTranscriptRow(
              id: id,
              at: at,
              text: text,
              kind: part['type'] == 'reasoning'
                  ? ChatTranscriptRowKind.thought
                  : role == 'user'
                  ? ChatTranscriptRowKind.user
                  : ChatTranscriptRowKind.assistant,
            ),
          );
        case 'tool':
          final state = part['state'];
          if (state is! Map) continue;
          rows.add(
            ChatTranscriptRow(
              id: id,
              at: at,
              kind: ChatTranscriptRowKind.tool,
              toolName: _asString(part['tool']),
              detail: _toolDetail(state['input']),
              running:
                  state['status'] == 'pending' || state['status'] == 'running',
              text: _clip(
                _asString(state['output'] ?? state['error']),
                ClaudeStyleChatTranscriptParser.maxToolText,
              ),
            ),
          );
        case 'compaction':
          rows.add(
            ChatTranscriptRow(
              id: id,
              at: at,
              kind: ChatTranscriptRowKind.notice,
              text: 'compacted',
            ),
          );
      }
    }
    return rows;
  }
}
