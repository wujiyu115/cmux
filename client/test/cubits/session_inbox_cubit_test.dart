import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/session_inbox_cubit.dart';
import 'package:teampilot/models/session_inbox_item.dart';

SessionInboxItem _item({
  String id = 's1',
  String workspaceId = 'w1',
  String workspace = 'WS',
  String title = 'title',
  bool chat = true,
  SessionSignal signal = SessionSignal.completed,
  int atMs = 1000,
}) {
  return SessionInboxItem(
    id: id,
    workspaceId: workspaceId,
    workspace: workspace,
    title: title,
    chat: chat,
    signal: signal,
    atMs: atMs,
  );
}

SessionInboxCubit _cubit() {
  final cubit = SessionInboxCubit();
  addTearDown(cubit.close);
  return cubit;
}

List<SessionInboxState> _record(SessionInboxCubit cubit) {
  final states = <SessionInboxState>[];
  final sub = cubit.stream.listen(states.add);
  addTearDown(sub.cancel);
  return states;
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  group('SessionInboxState', () {
    test('starts empty and reports everything unread except running', () {
      final cubit = _cubit();
      final done = _item();
      final running = _item(id: 's2', signal: SessionSignal.running);
      final pending = _item(id: 's3', signal: SessionSignal.pending);

      expect(cubit.state.readKeys, isEmpty);
      expect(cubit.state.dismissedKeys, isEmpty);
      expect(cubit.state.isUnread(done), isTrue);
      expect(cubit.state.isUnread(running), isFalse);
      expect(cubit.state.isUnread(pending), isTrue);
      expect(cubit.state.unreadCount([done, running, pending]), 2);
      expect(cubit.state.visible([done, running, pending]), [
        done,
        running,
        pending,
      ]);
    });

    test('readKeys and dismissedKeys are unmodifiable snapshots', () {
      final cubit = _cubit();
      final item = _item();
      cubit.markRead(item);
      final snapshot = cubit.state;

      expect(() => snapshot.readKeys.add('x'), throwsUnsupportedError);
      expect(() => snapshot.dismissedKeys.add('x'), throwsUnsupportedError);

      cubit.toggleRead(item);
      expect(snapshot.readKeys, contains(item.eventKey));
      expect(cubit.state.readKeys, isEmpty);
    });
  });

  group('SessionInboxCubit markability', () {
    test('needsInput events are never markable or dismissible', () {
      final cubit = _cubit();
      final pending = _item(id: 'a', signal: SessionSignal.pending);
      final waiting = _item(id: 'b', signal: SessionSignal.waiting);
      expect(pending.needsInput, isTrue);

      cubit.markRead(pending);
      cubit.toggleRead(pending);
      cubit.markAllRead([pending]);
      cubit.clearRead([pending]);

      expect(cubit.state.readKeys, isEmpty);
      expect(cubit.state.dismissedKeys, isEmpty);
      expect(cubit.state.isUnread(pending), isTrue);
      expect(cubit.state.isUnread(waiting), isTrue);
      expect(cubit.state.visible([pending, waiting]), [pending, waiting]);
    });

    test('running events are neither unread nor dismissible', () {
      final cubit = _cubit();
      final running = _item(id: 'r', signal: SessionSignal.running);

      expect(running.running, isTrue);
      cubit.markRead(running);
      cubit.toggleRead(running);
      cubit.clearRead([running]);

      expect(cubit.state.readKeys, isEmpty);
      expect(cubit.state.dismissedKeys, isEmpty);
      expect(cubit.state.isUnread(running), isFalse);
      expect(cubit.state.visible([running]), [running]);
      expect(cubit.state.unreadCount([running]), 0);
    });

    test('other signals stay unread until marked', () {
      final cubit = _cubit();
      const signals = [
        SessionSignal.completed,
        SessionSignal.failed,
        SessionSignal.cancelled,
        SessionSignal.unconfirmed,
        SessionSignal.interrupted,
      ];
      final items = [
        for (var i = 0; i < signals.length; i++)
          _item(id: 'i$i', signal: signals[i], atMs: 1000 + i),
      ];

      expect(cubit.state.unreadCount(items), signals.length);

      for (final item in items) {
        expect(item.needsInput, isFalse);
        expect(item.running, isFalse);
      }

      for (final item in items) {
        cubit.markRead(item);
        expect(cubit.state.isUnread(item), isFalse);
      }
      expect(cubit.state.unreadCount(items), 0);
      expect(cubit.state.visible(items), items);
    });

    test('toggleRead flips a read mark both ways', () {
      final cubit = _cubit();
      final item = _item();

      cubit.toggleRead(item);
      expect(cubit.state.isUnread(item), isFalse);
      expect(cubit.state.readKeys, [item.eventKey]);

      cubit.toggleRead(item);
      expect(cubit.state.isUnread(item), isTrue);
      expect(cubit.state.readKeys, isEmpty);
    });

    test('no-op calls do not emit', () async {
      final cubit = _cubit();
      final states = _record(cubit);
      final pending = _item(id: 'p', signal: SessionSignal.pending);
      final done = _item(id: 'd');

      cubit.markRead(pending);
      cubit.toggleRead(pending);
      cubit.markAllRead([pending]);
      cubit.clearRead([pending]);
      cubit.clearRead([done]);
      await _settle();
      expect(states, isEmpty);

      cubit.markRead(done);
      cubit.markRead(done);
      await _settle();
      expect(states, hasLength(1));

      cubit.clearRead([done]);
      cubit.clearRead([done]);
      await _settle();
      expect(states, hasLength(2));
    });
  });

  group('SessionInboxCubit batch operations', () {
    test('markAllRead marks every markable item and skips the rest', () {
      final cubit = _cubit();
      final done = _item(id: 'd', signal: SessionSignal.completed);
      final failed = _item(id: 'f', signal: SessionSignal.failed);
      final running = _item(id: 'r', signal: SessionSignal.running);
      final pending = _item(id: 'p', signal: SessionSignal.pending);

      cubit.markAllRead([done, failed, running, pending]);

      expect(cubit.state.readKeys, [done.eventKey, failed.eventKey]);
      expect(cubit.state.isUnread(done), isFalse);
      expect(cubit.state.isUnread(failed), isFalse);
      expect(cubit.state.isUnread(running), isFalse);
      expect(cubit.state.isUnread(pending), isTrue);
    });

    test('clearRead dismisses only already-read items', () {
      final cubit = _cubit();
      final read = _item(id: 'a', atMs: 10);
      final unread = _item(id: 'b', atMs: 20);
      final pending = _item(id: 'c', signal: SessionSignal.pending, atMs: 30);
      final running = _item(id: 'd', signal: SessionSignal.running, atMs: 40);

      cubit.markRead(read);
      cubit.markAllRead([pending, running]);
      cubit.clearRead([read, unread, pending, running]);

      expect(cubit.state.dismissedKeys, [read.eventKey]);
      expect(cubit.state.readKeys, isEmpty);
      expect(cubit.state.isDismissed(read), isTrue);
      expect(cubit.state.isDismissed(unread), isFalse);
      expect(cubit.state.isDismissed(pending), isFalse);
      expect(cubit.state.isDismissed(running), isFalse);
      expect(cubit.state.visible([read, unread, pending, running]), [
        unread,
        pending,
        running,
      ]);
      expect(cubit.state.unreadCount([read, unread, pending, running]), 2);
    });

    test('dismissed items ignore later mark/toggle calls', () {
      final cubit = _cubit();
      final item = _item();
      cubit.markRead(item);
      cubit.clearRead([item]);

      cubit.markRead(item);
      cubit.toggleRead(item);

      expect(cubit.state.readKeys, isEmpty);
      expect(cubit.state.dismissedKeys, [item.eventKey]);
      expect(cubit.state.isUnread(item), isFalse);
    });

    test('reset clears both sets', () {
      final cubit = _cubit();
      final dismissed = _item(id: 'a', atMs: 1);
      final read = _item(id: 'b', atMs: 2);
      cubit.markRead(dismissed);
      cubit.clearRead([dismissed]);
      cubit.markRead(read);

      cubit.reset();

      expect(cubit.state.readKeys, isEmpty);
      expect(cubit.state.dismissedKeys, isEmpty);
      expect(cubit.state.isUnread(read), isTrue);
      expect(cubit.state.isUnread(dismissed), isTrue);
      expect(cubit.state.unreadCount([read, dismissed]), 2);
    });
  });

  group('SessionInboxCubit keying and memory bounds', () {
    test('a stale key cannot hide the next event on the same id', () {
      final cubit = _cubit();
      final first = _item(id: 'sess-1', atMs: 1000);
      final next = _item(id: 'sess-1', atMs: 2000);
      expect(
        next.eventKey,
        isNot(first.eventKey),
        reason: 'eventKey must distinguish a later event on the same id',
      );

      cubit.markRead(first);
      expect(cubit.state.isUnread(first), isFalse);
      expect(cubit.state.isUnread(next), isTrue);

      cubit.clearRead([first]);
      expect(cubit.state.isDismissed(first), isTrue);
      expect(cubit.state.isDismissed(next), isFalse);
      expect(cubit.state.isUnread(next), isTrue);
      expect(cubit.state.visible([first, next]), [next]);
    });

    test('readKeys keeps at most 512 keys, evicting the oldest', () {
      final cubit = _cubit();
      final items = [
        for (var i = 0; i < kSessionInboxMaxKeys + 1; i++)
          _item(id: 's$i', atMs: 1000 + i),
      ];

      for (final item in items) {
        cubit.markRead(item);
      }

      expect(kSessionInboxMaxKeys, 512);
      expect(cubit.state.readKeys, hasLength(kSessionInboxMaxKeys));
      expect(cubit.state.readKeys, isNot(contains(items.first.eventKey)));
      expect(cubit.state.readKeys, contains(items.last.eventKey));
      expect(cubit.state.isUnread(items.first), isTrue);
      expect(cubit.state.isUnread(items.last), isFalse);
    });

    test('dismissedKeys keeps at most 512 keys, evicting the oldest', () {
      final cubit = _cubit();
      final items = [
        for (var i = 0; i < kSessionInboxMaxKeys + 1; i++)
          _item(id: 's$i', atMs: 1000 + i),
      ];

      for (final item in items) {
        cubit.markRead(item);
        cubit.clearRead([item]);
      }

      expect(cubit.state.dismissedKeys, hasLength(kSessionInboxMaxKeys));
      expect(cubit.state.dismissedKeys, isNot(contains(items.first.eventKey)));
      expect(cubit.state.dismissedKeys, contains(items.last.eventKey));
      expect(cubit.state.isUnread(items.first), isTrue);
      expect(cubit.state.isUnread(items.last), isFalse);
    });
  });
}
