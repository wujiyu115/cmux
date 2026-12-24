import '../../models/runtime_target.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import '../cli/sessions/opencode_store.dart';
import '../storage/runtime_context.dart';
import 'chat_transcript_parser.dart';
import 'chat_transcript_row.dart';

typedef HistoryMatches = ({Set<AgentCliSessionRecord> matches, bool partial});
typedef HistoryMessages = ({List<String> messages, bool partial});

/// Keep online searches and offline indexing on the same visibility boundary.
/// Read only user and assistant messages, most recent first.
Future<HistoryMessages> visibleHistoryMessages(
  RuntimeContext context,
  AgentCliSessionRecord record,
  bool Function() cancelled, {
  int maxBytes = 4 << 20,
}) async {
  final path = record.filePath;
  final parser = chatTranscriptParserFor(record.family);
  if (path == null || !record.canResume || parser == null) {
    throw const FormatException();
  }
  final fs = context.filesystem;
  final List<int>? bytes;
  bool partial;
  if (record.family == AgentCliFamily.opencode) {
    bytes = await OpencodeStore.read(context, path, record.sessionId, maxBytes);
    partial = bytes.length >= maxBytes;
  } else {
    final stat = await fs.stat(path);
    if (!stat.isFile || stat.size == null) throw const FormatException();
    final size = stat.size!;
    final start = size > maxBytes ? size - maxBytes : 0;
    partial = start > 0;
    if (cancelled()) return (messages: <String>[], partial: true);
    bytes = await fs.readBytesRange(path, start, size - start);
  }
  if (bytes == null || cancelled()) {
    return (messages: <String>[], partial: true);
  }
  return (
    messages: [
      for (final row in parser.parse(bytes).reversed)
        if (row.kind == ChatTranscriptRowKind.user ||
            row.kind == ChatTranscriptRowKind.assistant)
          row.text,
    ],
    partial: partial,
  );
}

String? historyExcerpt(String text, String needle) {
  final index = text.toLowerCase().indexOf(needle);
  if (index < 0) return null;
  final start = (index - 48).clamp(0, text.length);
  final end = (index + 112).clamp(start, text.length);
  final excerpt = text
      .substring(start, end)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return '${start > 0 ? '…' : ''}$excerpt${end < text.length ? '…' : ''}';
}

Future<HistoryMatches> searchChatHistory(
  AgentCliSessionService sessions,
  RuntimeTarget target,
  List<AgentCliSessionRecord> records,
  String query,
  bool Function() cancelled, {
  int maxBytes = 4 << 20,
  void Function(AgentCliSessionRecord record, String excerpt)? onMatch,
}) async {
  final needle = query.trim().toLowerCase();
  final matches = <AgentCliSessionRecord>{};
  var partial = false;
  if (needle.isEmpty || cancelled()) return (matches: matches, partial: false);
  final context = await sessions.resolveContextFor(target);
  for (final record in records) {
    if (cancelled()) break;
    if (record.filePath == null ||
        !record.canResume ||
        record.matches(needle)) {
      continue;
    }
    try {
      final data = await visibleHistoryMessages(
        context,
        record,
        cancelled,
        maxBytes: maxBytes,
      );
      partial |= data.partial;
      if (cancelled()) break;
      for (final message in data.messages) {
        final excerpt = historyExcerpt(message, needle);
        if (excerpt == null) continue;
        matches.add(record);
        onMatch?.call(record, excerpt);
        break;
      }
    } on Object {
      partial = true;
    }
    await Future<void>.delayed(Duration.zero);
  }
  return (matches: matches, partial: partial);
}
