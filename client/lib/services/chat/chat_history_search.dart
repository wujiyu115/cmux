import '../../models/runtime_target.dart';
import '../cli/sessions/agent_cli_session_service.dart';
import '../cli/sessions/agent_cli_sessions.dart';
import '../cli/sessions/opencode_store.dart';
import 'chat_transcript_parser.dart';
import 'chat_transcript_row.dart';

typedef HistoryMatches = ({Set<AgentCliSessionRecord> matches, bool partial});

/// Search only records already listed for the chosen directory and profile.
/// Never index tool input, hidden metadata or raw protocol lines.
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
  final fs = context.filesystem;
  for (final record in records) {
    if (cancelled()) break;
    final path = record.filePath;
    if (path == null || !record.canResume || record.matches(needle)) continue;
    final parser = chatTranscriptParserFor(record.family);
    if (parser == null) {
      partial = true;
      continue;
    }
    try {
      final List<int>? bytes;
      if (record.family == AgentCliFamily.opencode) {
        bytes = await OpencodeStore.read(
          context,
          path,
          record.sessionId,
          maxBytes,
        );
        if (bytes.length >= maxBytes) partial = true;
      } else {
        final stat = await fs.stat(path);
        if (!stat.isFile || stat.size == null) {
          partial = true;
          continue;
        }
        final size = stat.size!;
        final start = size > maxBytes ? size - maxBytes : 0;
        if (start > 0) partial = true;
        if (cancelled()) break;
        bytes = await fs.readBytesRange(path, start, size - start);
      }
      if (bytes == null) {
        partial = true;
        continue;
      }
      if (cancelled()) break;
      for (final row in parser.parse(bytes).reversed) {
        if (row.kind != ChatTranscriptRowKind.user &&
            row.kind != ChatTranscriptRowKind.assistant) {
          continue;
        }
        final index = row.text.toLowerCase().indexOf(needle);
        if (index < 0) continue;
        matches.add(record);
        if (onMatch != null) {
          final start = (index - 48).clamp(0, row.text.length);
          final end = (index + 112).clamp(start, row.text.length);
          final excerpt = row.text
              .substring(start, end)
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          onMatch(
            record,
            '${start > 0 ? '…' : ''}$excerpt${end < row.text.length ? '…' : ''}',
          );
        }
        break;
      }
    } on Object {
      partial = true;
    }
    await Future<void>.delayed(Duration.zero);
  }
  return (matches: matches, partial: partial);
}
