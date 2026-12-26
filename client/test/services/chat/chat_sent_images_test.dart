import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/chat_sent_images.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import '../../support/chat_image_test_bytes.dart' show pngBytes;

void main() {
  test(
    'a local preview matches only the next accepted message and leaves with the session',
    () {
      final cache = ChatSentImages();
      final file = ChatAttachment.parse('s.png', pngBytes(20, 20));
      const first = ChatTranscriptRow(
        id: 'old',
        kind: ChatTranscriptRowKind.user,
        text: '[s.png]',
      );
      const second = ChatTranscriptRow(
        id: 'new',
        kind: ChatTranscriptRowKind.user,
        text: '[s.png]',
      );
      cache.sent('', [file], 1, 'one');
      cache.sync(const ChatTranscriptSnapshot(sessionId: 'one', rows: [first]));
      expect(cache['old'], isNull);
      cache.sync(
        const ChatTranscriptSnapshot(sessionId: 'one', rows: [first, second]),
      );
      expect(cache['new']!.single.bytes, same(file.bytes));
      cache.sync(
        const ChatTranscriptSnapshot(sessionId: 'two', rows: [first, second]),
      );
      expect(cache['new'], isNull);
      cache.sent('other', [file], 0, 'two');
      cache.sync(
        const ChatTranscriptSnapshot(sessionId: 'two', rows: [first, second]),
      );
      expect(cache['old'], isNull);
    },
  );
}
