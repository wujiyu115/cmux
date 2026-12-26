import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/pi_outbox_controller.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

void main() {
  late PiOutboxController box;
  late bool ready;
  late List<String> calls;
  late Completer<bool> gate;
  setUp(() {
    ready = false;
    calls = [];
    gate = Completer();
    box = PiOutboxController(
      available: () => ready,
      changed: () {},
      send: (action, message) {
        calls.add('$action/$message');
        return gate.future;
      },
    );
  });
  FutureOr<bool> edit(
    String op, {
    int? index,
    int? to,
    String? text,
    int? version,
  }) => box.edit(
    jsonEncode({
      'op': op,
      'version': version ?? box.revision,
      'index': index,
      'to': to,
      'text': text,
    }),
  );

  test(
    'changes are versioned and ownership transfers only after acceptance',
    () async {
      expect(await edit('add', text: 'one'), isTrue);
      final first = box.items;
      expect(await edit('add', text: 'two'), isTrue);
      expect(await edit('remove', index: 0, version: 1), isFalse);
      expect(await edit('edit', index: 1, text: 'three'), isTrue);
      expect(await edit('move', index: 1, to: 0), isTrue);
      expect(box.items, ['three', 'one']);
      expect(first, ['one']);
      final sending = edit('steer', index: 1);
      expect(box.sending, isTrue);
      expect(await edit('remove', index: 0), isFalse);
      gate.complete(true);
      expect(await sending, isTrue);
      expect(calls, ['steer/one']);
      expect(box.items, ['three']);
    },
  );
  test('failure and disconnect hold all drafts until manual resume', () async {
    await edit('add', text: 'a');
    await edit('add', text: 'b');
    ready = true;
    box.pump();
    box.pump();
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['send/a']);
    gate.complete(false);
    await Future<void>.delayed(Duration.zero);
    expect(box.paused, isTrue);
    gate = Completer();
    final send = edit('sendAll');
    box.disconnect();
    gate.complete(true);
    expect(await send, isFalse);
    expect(box.items, ['a', 'b']);
    expect(box.paused, isTrue);
    expect(calls, ['send/a', 'send/a\n\nb']);
    await edit('resume');
    await Future<void>.delayed(Duration.zero);
    expect(box.items, isEmpty);
  });
  test('bounded drafts and legacy control compatibility', () async {
    expect(await box.edit('not json'), isFalse);
    expect(await edit('add', text: 'x' * 32769), isFalse);
    for (var i = 0; i < 16; i++) {
      expect(await edit('add', text: '$i'), isTrue);
    }
    expect(await edit('add', text: 'x'), isFalse);
    expect(await edit('remove', index: -1), isFalse);
    expect(await edit('move', index: 1, to: 16), isFalse);
    final c = ChatControls(
      outbox: box.items,
      outboxRevision: box.revision,
      outboxSupported: true,
      outboxPaused: true,
      turnOutcome: 'failed',
    );
    final decoded = ChatControls.fromJson(c.toJson());
    expect(decoded.outbox, c.outbox);
    expect(decoded.outboxPaused, isTrue);
    expect(decoded.turnOutcome, 'failed');
    expect(ChatControls.fromJson({}).outboxSupported, isFalse);
  });
}
