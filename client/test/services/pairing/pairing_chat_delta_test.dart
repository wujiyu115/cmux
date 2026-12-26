import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/pairing/pairing_chat_delta.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';

ChatTranscriptRow row(int id, [String? text]) => ChatTranscriptRow(
  id: 'm$id',
  kind: ChatTranscriptRowKind.assistant,
  text: text ?? 'Row $id',
);
ChatTranscriptSnapshot snap(
  List<ChatTranscriptRow> rows, {
  String id = 'one',
  bool busy = true,
}) =>
    ChatTranscriptSnapshot(sessionId: id, family: 'pi', rows: rows, busy: busy);

void main() {
  test(
    '10k rows and 100 streamed updates share old pages and transmit only suffixes',
    () {
      var server = snap(List.generate(10000, row));
      var client = server;
      final original = client;
      for (var i = 0; i < 100; i++) {
        final next = snap([
          ...server.rows.take(9999),
          row(9999, '中文${'A' * (100 + i)}'),
        ]);
        final patch = PairingChatDelta.encode(server, next, i)!;
        expect(utf8.encode(jsonEncode(patch)).length, lessThan(380));
        final result = PairingChatDelta.apply(client, i, patch);
        expect(result.length, 10000);
        expect(result.first, same(original.rows.first));
        expect(result.last, next.rows.last);
        expect(original.rows.last.text, 'Row 9999');
        client = snap(result);
        server = next;
      }
      final next = snap([
        ...server.rows.take(9999),
        row(9999, '${server.rows.last.text}!'),
      ]);
      final patch = PairingChatDelta.encode(server, next, 101)!;
      expect((patch['rows'] as List).single['appendText'], '!');
      expect(
        PairingChatDelta.apply(client, 101, patch).last.text,
        next.rows.last.text,
      );
    },
  );

  test(
    'append across a page boundary, delete, status change, mismatch and reorder',
    () {
      final old = snap(List.generate(126, row));
      final appended = snap([...old.rows, row(126), row(127), row(128)]);
      final patch = PairingChatDelta.encode(old, appended, 3)!;
      final result = PairingChatDelta.apply(old, 3, patch);
      expect(result, appended.rows);
      expect(() => result.add(row(1)), throwsUnsupportedError);
      final shrink = PairingChatDelta.encode(appended, old, 4)!;
      expect(PairingChatDelta.apply(snap(result), 4, shrink), old.rows);
      final meta = PairingChatDelta.encode(
        old,
        snap(old.rows, busy: false),
        5,
      )!;
      expect(PairingChatDelta.apply(old, 5, meta), same(old.rows));
      expect(
        () => PairingChatDelta.apply(old, 2, patch),
        throwsFormatException,
      );
      expect(
        () => PairingChatDelta.apply(old, 3, {...patch, 'keep': -1}),
        throwsFormatException,
      );
      expect(
        PairingChatDelta.encode(old, snap(old.rows.reversed.toList()), 5),
        isNull,
      );
      expect(
        PairingChatDelta.encode(old, snap(old.rows, id: 'other'), 5),
        isNull,
      );
      expect(PairingChatDelta.encode(old, snap([row(0)]), 5), isNull);
    },
  );

  test(
    'client applies patches, rejects a stale base and recovers by full response',
    () async {
      final client = PairingClient();
      addTearDown(client.close);
      var id = 0;
      Future<PairingChatView> read(Map<String, Object?> response) {
        final result = client.chatView('a');
        client.debugHandleJson({
          'id': ++id,
          'result': {'mode': 'chat', ...response},
        });
        return result;
      }

      final a = snap([row(0)]);
      final b = snap([row(0), row(1)], busy: false);
      final patch = PairingChatDelta.encode(a, b, 1)!;
      await read({'revision': 1, 'transcript': a.toJson()});
      final view = await read({'revision': 2, 'delta': patch});
      expect(view.transcript, b);
      await expectLater(
        read({'revision': 3, 'delta': patch}),
        throwsFormatException,
      );
      await expectLater(
        read({'revision': 2, 'unchanged': true}),
        throwsFormatException,
      );
      expect(
        (await read({'revision': 4, 'transcript': b.toJson()})).transcript,
        b,
      );
    },
  );
}
