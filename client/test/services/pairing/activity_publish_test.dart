import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:teampilot/services/chat/agent_activity.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/services/pairing/session_catalog.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';

class _MockSession extends Mock implements TerminalSession {}

SessionCatalogEntry _entry(String paneId) => SessionCatalogEntry(
  PairedSessionRef(
    catalogId: 'ws:$paneId',
    title: paneId,
    subtitle: '',
    workspaceId: 'w',
    paneId: paneId,
  ),
  _MockSession(),
);

void main() {
  test('catalog publishes only mirrorable panes, body-free and bounded', () {
    final activity = ValueNotifier<List<AgentActivityEntry>>(const [
      AgentActivityEntry(kind: AgentActivityKind.running, id: 'p1', atMs: 5),
      AgentActivityEntry(
        kind: AgentActivityKind.completed,
        id: 'gone',
        atMs: 4,
      ),
      AgentActivityEntry(kind: AgentActivityKind.failed, id: 'p2', atMs: 3),
    ]);
    addTearDown(activity.dispose);
    final catalog = SessionCatalog(activity: activity)
      ..addSource(() => [_entry('p1'), _entry('p2')]);
    addTearDown(catalog.dispose);

    expect(catalog.activityWire(), [
      {'catalogId': 'ws:p1', 'kind': 'running', 'atMs': 5},
      {'catalogId': 'ws:p2', 'kind': 'failed', 'atMs': 3},
    ]);
    expect(catalog.activityWire(limit: 1), [
      {'catalogId': 'ws:p1', 'kind': 'running', 'atMs': 5},
    ]);
  });

  test('a catalog without an activity source publishes nothing', () {
    final catalog = SessionCatalog()..addSource(() => [_entry('p1')]);
    addTearDown(catalog.dispose);
    expect(catalog.activityWire(), isEmpty);
  });

  test('client surfaces activity.state and ignores unknown kinds', () async {
    final client = PairingClient();
    addTearDown(client.close);
    final pending = client.activities.first;
    client.debugHandleJson({
      'method': 'activity.state',
      'params': {
        'entries': [
          {'catalogId': 'ws:p1', 'kind': 'failed', 'atMs': 7},
          {'catalogId': 'ws:p2', 'kind': 'sleeping', 'atMs': 8},
        ],
      },
    });
    final entries = await pending;
    expect(entries.map((e) => e.id).toList(), ['ws:p1']);
    expect(entries.single.kind, AgentActivityKind.failed);
    expect(entries.single.atMs, 7);
  });

  test('an older host that never sends activity.state stays silent', () async {
    final client = PairingClient();
    addTearDown(client.close);
    var received = 0;
    final sub = client.activities.listen((_) => received++);
    addTearDown(sub.cancel);
    client.debugHandleJson({
      'method': 'chat.pending',
      'params': {'catalogIds': []},
    });
    await Future<void>.delayed(Duration.zero);
    expect(received, 0);
  });
}
