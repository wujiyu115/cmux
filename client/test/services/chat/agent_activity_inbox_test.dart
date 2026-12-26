import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/agent_activity.dart';
import 'package:teampilot/services/chat/agent_activity_inbox.dart';

void main() {
  late DateTime now;
  DateTime clock() => now;

  AgentActivityInbox make({Duration ttl = const Duration(minutes: 5)}) =>
      AgentActivityInbox(clock: clock, finishedTtl: ttl);

  setUp(() => now = DateTime.utc(2025, 1, 1, 12));

  test('running panes come first, then recent outcomes newest first', () {
    final inbox = make();
    addTearDown(inbox.dispose);
    inbox.publish('a', AgentActivityKind.completed);
    now = now.add(const Duration(seconds: 1));
    inbox.publish('b', AgentActivityKind.failed);
    now = now.add(const Duration(seconds: 1));
    inbox.publish('c', AgentActivityKind.running);
    now = now.add(const Duration(seconds: 1));
    inbox.publish('d', AgentActivityKind.cancelled);
    expect(inbox.entries.value.map((e) => e.id).toList(), ['c', 'd', 'b', 'a']);
  });

  test('an unchanged kind keeps its original timestamp', () {
    final inbox = make();
    addTearDown(inbox.dispose);
    inbox.publish('a', AgentActivityKind.completed);
    final first = inbox.entries.value.single.atMs;
    now = now.add(const Duration(seconds: 30));
    inbox.publish('a', AgentActivityKind.completed);
    expect(inbox.entries.value.single.atMs, first);
  });

  test('a null kind and remove both drop the pane', () {
    final inbox = make();
    addTearDown(inbox.dispose);
    inbox.publish('a', AgentActivityKind.running);
    inbox.publish('a', null);
    expect(inbox.entries.value, isEmpty);
    inbox.publish('b', AgentActivityKind.running);
    inbox.remove('b');
    expect(inbox.entries.value, isEmpty);
  });

  test('finished entries expire, running ones never do', () {
    final inbox = make(ttl: const Duration(seconds: 10));
    addTearDown(inbox.dispose);
    inbox.publish('done', AgentActivityKind.completed);
    inbox.publish('live', AgentActivityKind.running);
    now = now.add(const Duration(seconds: 11));
    inbox.prune();
    expect(inbox.entries.value.map((e) => e.id).toList(), ['live']);
  });

  test('every transition is published as one edge', () async {
    final inbox = make();
    addTearDown(inbox.dispose);
    final edges = <AgentActivityEntry?>[];
    final sub = inbox.changes.listen(edges.add);
    addTearDown(sub.cancel);
    inbox.publish('a', AgentActivityKind.running);
    inbox.publish('a', AgentActivityKind.completed);
    inbox.publish('a', null);
    await Future<void>.delayed(Duration.zero);
    expect(edges.map((e) => e?.kind).toList(), [
      AgentActivityKind.running,
      AgentActivityKind.completed,
      null,
    ]);
  });

  test('turnOutcome maps onto known kinds only', () {
    expect(
      AgentActivityKind.fromOutcome('completed'),
      AgentActivityKind.completed,
    );
    expect(AgentActivityKind.fromOutcome('failed'), AgentActivityKind.failed);
    expect(
      AgentActivityKind.fromOutcome('cancelled'),
      AgentActivityKind.cancelled,
    );
    expect(
      AgentActivityKind.fromOutcome('unconfirmed'),
      AgentActivityKind.unconfirmed,
    );
    expect(AgentActivityKind.fromOutcome(null), isNull);
    expect(AgentActivityKind.fromOutcome('running'), isNull);
    expect(AgentActivityKind.fromOutcome('hibernating'), isNull);
  });

  test('wire round trip drops unknown kinds and missing ids', () {
    final entry = AgentActivityEntry.tryFromWire({
      'catalogId': 'ws:p1',
      'kind': 'running',
      'atMs': 42,
    });
    expect(entry?.kind, AgentActivityKind.running);
    expect(entry?.id, 'ws:p1');
    expect(entry?.atMs, 42);
    expect(
      AgentActivityEntry.tryFromWire({
        'catalogId': 'ws:p1',
        'kind': 'sleeping',
      }),
      isNull,
    );
    expect(AgentActivityEntry.tryFromWire({'kind': 'failed'}), isNull);
    expect(
      AgentActivityEntry.listFromWire([
        {'catalogId': 'ws:p1', 'kind': 'failed', 'atMs': 1},
        'nope',
        {'catalogId': 'ws:p2', 'kind': 'sleeping'},
      ]).map((e) => e.id).toList(),
      ['ws:p1'],
    );
  });
}
