import 'chat_transcript_row.dart';

/// Delivery is a new user record with matching text. The total number of
/// records can decrease when the reader finds the right file or trims its tail.
class PendingChatPrompt {
  PendingChatPrompt(this.text, ChatTranscriptSnapshot before)
    : _sessionId = before.sessionId,
      _family = before.family,
      _known = {
        for (final row in before.rows)
          if (row.kind == ChatTranscriptRowKind.user) (row.id, row.at),
      };

  final String text;
  final String? _sessionId;
  final String? _family;
  final Set<(String, DateTime?)> _known;
  final sentAt = DateTime.now();

  static String _normalize(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  bool landed(ChatTranscriptSnapshot snapshot) {
    final sameFile =
        snapshot.sessionId == _sessionId && snapshot.family == _family;
    for (final row in snapshot.rows.reversed) {
      if (row.kind != ChatTranscriptRowKind.user) continue;
      if (sameFile && _known.contains((row.id, row.at))) continue;
      if (_normalize(row.text) == _normalize(text)) return true;
      // When changing files only the newest user record is evidence.
      if (!sameFile) break;
    }
    return false;
  }
}
