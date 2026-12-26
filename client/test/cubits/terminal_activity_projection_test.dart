import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/agent_attention_cubit.dart';
import 'package:teampilot/cubits/terminal_activity_projection.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/agent_status/agent_attention_state.dart';
import 'package:teampilot/services/agent_status/agent_status_event.dart';
import 'package:teampilot/services/agent_status/agent_turn_outcome.dart';
import 'package:teampilot/services/chat/agent_activity.dart';
import 'package:teampilot/services/chat/agent_activity_inbox.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';
import 'package:teampilot/widgets/workspace_terminal/pending_agents.dart';

class _Harness {
  _Harness({DateTime Function()? clock})
    : attention = AgentAttentionCubit(clock: clock, pruneInterval: null),
      registry = WorkspaceTerminalRegistry();

  final AgentAttentionCubit attention;
  final WorkspaceTerminalRegistry registry;

  AgentActivityInbox get inbox => registry.chatTranscripts.activity;

  Future<void> dispose() async {
    await attention.close();
    registry.disposeAll();
    inbox.dispose();
  }
}

WorkspaceTerminalEntry _addPane(
  WorkspaceTerminalRegistry registry,
  String workspace, {
  String title = 'pane',
}) {
  final group = registry.groupFor(workspace);
  return group.addEntry(
    cwd: '/work',
    spec: const WorkspaceTerminalLocalSpec('/bin/bash'),
    session: TerminalSession(
      executable: '/bin/bash',
      validateLaunch: false,
      parseExecutable: false,
    ),
    select: true,
    titleLabel: title,
  );
}

Future<void> _apply(
  AgentAttentionCubit attention, {
  required String sessionId,
  required String memberId,
  required AgentStatusEvent event,
}) async {
  attention.applyEvent(
    sessionId: sessionId,
    memberId: memberId,
    event: event,
    skipPermissions: false,
  );
  await Future<void>.delayed(Duration.zero);
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('waiting is a live kind while interrupted is a finished edge', () {
    expect(AgentActivityKind.running.isFinished, isFalse);
    expect(AgentActivityKind.waiting.isFinished, isFalse);
    expect(AgentActivityKind.completed.isFinished, isTrue);
    expect(AgentActivityKind.cancelled.isFinished, isTrue);
    expect(AgentActivityKind.interrupted.isFinished, isTrue);
    expect(AgentActivityKind.parse('waiting'), AgentActivityKind.waiting);
    expect(
      AgentActivityKind.parse('interrupted'),
      AgentActivityKind.interrupted,
    );
    final roundTrip = AgentActivityEntry.tryFromWire({
      'catalogId': 'ws:p1',
      'kind': 'waiting',
      'atMs': 9,
    });
    expect(roundTrip?.kind, AgentActivityKind.waiting);
    expect(roundTrip?.atMs, 9);
  });

  test(
    'projects fresh live ws seats with priority and the original seat time',
    () async {
      var now = DateTime.now();
      final harness = _Harness(clock: () => now);
      addTearDown(() => harness.dispose());
      final pane = _addPane(harness.registry, 'work');
      final group = harness.registry.groupFor('work');
      bindTerminalActivity(harness.attention, harness.registry);

      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(state: AgentSeatAttention.working),
      );
      final t0 = now.millisecondsSinceEpoch;
      expect(harness.inbox.entries.value, hasLength(1));
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.running,
      );
      expect(harness.inbox.entries.value.single.id, pane.id);
      expect(harness.inbox.entries.value.single.atMs, t0);

      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm2',
        event: const AgentStatusEvent(state: AgentSeatAttention.waiting),
      );
      final t1 = now.millisecondsSinceEpoch;
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.waiting,
      );
      expect(harness.inbox.entries.value.single.atMs, t1);

      now = now.add(const Duration(seconds: 5));
      group.renamePane(pane.id, 'renamed');
      await _settle();
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.waiting,
      );
      expect(
        harness.inbox.entries.value.single.atMs,
        t1,
        reason: 'a repeated snapshot must not reset the timestamp',
      );

      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm2',
        event: const AgentStatusEvent(
          state: AgentSeatAttention.done,
          turnOutcome: AgentTurnOutcome.cancelled,
        ),
      );
      // m1 is still working, which outranks m2's interrupted edge; its own
      // original time is kept rather than the snapshot time.
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.running,
      );
      expect(harness.inbox.entries.value.single.atMs, t0);

      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(
          state: AgentSeatAttention.done,
          turnOutcome: AgentTurnOutcome.completed,
        ),
      );
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.interrupted,
      );
      expect(harness.inbox.entries.value.single.atMs, t1 + 6000);

      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm2',
        event: const AgentStatusEvent(
          state: AgentSeatAttention.done,
          turnOutcome: AgentTurnOutcome.completed,
        ),
      );
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.completed,
      );
      expect(
        harness.inbox.entries.value.single.atMs,
        t1 + 7000,
        reason: 'completed ties keep the older original edge time',
      );
    },
  );

  test(
    'maps only live panes and prunes removed and stale seats without revival',
    () async {
      var now = DateTime.now();
      final harness = _Harness(clock: () => now);
      addTearDown(() => harness.dispose());
      final first = _addPane(harness.registry, 'work', title: 'first');
      final second = _addPane(harness.registry, 'work', title: 'second');
      final group = harness.registry.groupFor('work');
      bindTerminalActivity(harness.attention, harness.registry);

      await _apply(
        harness.attention,
        sessionId: 'ws:${first.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(state: AgentSeatAttention.working),
      );
      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'ws:${second.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(state: AgentSeatAttention.waiting),
      );
      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'not-a-pane',
        memberId: 'm1',
        event: const AgentStatusEvent(state: AgentSeatAttention.waiting),
      );
      await _apply(
        harness.attention,
        sessionId: 'ws:missing-pane',
        memberId: 'm1',
        event: const AgentStatusEvent(state: AgentSeatAttention.waiting),
      );
      final byId = {
        for (final entry in harness.inbox.entries.value) entry.id: entry,
      };
      expect(byId.keys.toSet(), {first.id, second.id});
      expect(byId[first.id]!.kind, AgentActivityKind.running);
      expect(byId[second.id]!.kind, AgentActivityKind.waiting);

      group.removeEntry(first.id);
      await _settle();
      expect(harness.inbox.entries.value.map((e) => e.id).toList(), [
        second.id,
      ]);

      now = now.add(const Duration(minutes: 31));
      harness.attention.pruneStale();
      await _settle();
      expect(harness.inbox.entries.value, isEmpty);

      group.renamePane(second.id, 'still-renamed');
      await _settle();
      expect(
        harness.inbox.entries.value,
        isEmpty,
        reason: 'a repeated snapshot must not revive a pruned stale seat',
      );
    },
  );

  test(
    'native chat activity wins without duplicates and new terminal edges appear after removal',
    () async {
      var now = DateTime.now();
      final harness = _Harness(clock: () => now);
      addTearDown(() => harness.dispose());
      final pane = _addPane(harness.registry, 'work');
      final group = harness.registry.groupFor('work');
      bindTerminalActivity(harness.attention, harness.registry);
      harness.inbox.publish(pane.id, AgentActivityKind.running);
      final nativeAt = harness.inbox.entries.value.single.atMs;

      now = now.add(const Duration(milliseconds: 5));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(state: AgentSeatAttention.waiting),
      );
      expect(harness.inbox.entries.value, hasLength(1));
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.running,
      );
      expect(harness.inbox.entries.value.single.atMs, nativeAt);

      now = now.add(const Duration(milliseconds: 5));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(
          state: AgentSeatAttention.done,
          turnOutcome: AgentTurnOutcome.completed,
        ),
      );
      expect(harness.inbox.entries.value, hasLength(1));
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.running,
      );
      expect(harness.inbox.entries.value.single.atMs, nativeAt);

      harness.inbox.remove(pane.id);
      group.renamePane(pane.id, 'renamed');
      await _settle();
      expect(
        harness.inbox.entries.value,
        isEmpty,
        reason: 'the same projected edge must not revive a removed entry',
      );

      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(state: AgentSeatAttention.waiting),
      );
      expect(
        harness.inbox.entries.value.single.kind,
        AgentActivityKind.waiting,
      );
    },
  );

  test(
    'same-kind later done edge gets a new key while snapshots stay inert',
    () async {
      var now = DateTime.now();
      final harness = _Harness(clock: () => now);
      addTearDown(() => harness.dispose());
      final pane = _addPane(harness.registry, 'work');
      final group = harness.registry.groupFor('work');
      bindTerminalActivity(harness.attention, harness.registry);

      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(state: AgentSeatAttention.working),
      );
      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(
          state: AgentSeatAttention.done,
          turnOutcome: AgentTurnOutcome.completed,
        ),
      );
      final first = harness.inbox.entries.value.single;
      expect(first.kind, AgentActivityKind.completed);
      final firstAt = first.atMs;
      final firstKey = first.key;
      expect(firstKey, isNotNull);

      now = now.add(const Duration(seconds: 5));
      group.renamePane(pane.id, 'renamed-1');
      await _settle();
      expect(harness.inbox.entries.value.single.atMs, firstAt);
      expect(harness.inbox.entries.value.single.key, firstKey);

      now = now.add(const Duration(seconds: 1));
      await _apply(
        harness.attention,
        sessionId: 'ws:${pane.id}',
        memberId: 'm1',
        event: const AgentStatusEvent(
          state: AgentSeatAttention.done,
          turnOutcome: AgentTurnOutcome.completed,
        ),
      );
      final second = harness.inbox.entries.value.single;
      expect(second.kind, AgentActivityKind.completed);
      expect(second.atMs, now.millisecondsSinceEpoch);
      expect(second.key, isNot(firstKey));

      harness.inbox.clear();
      group.renamePane(pane.id, 'renamed-2');
      await _settle();
      expect(harness.inbox.entries.value, isEmpty);
    },
  );

  test('mergeTerminal keeps native entries, TTLs, and edge tombstones', () {
    var now = DateTime.utc(2026, 1, 1, 12);
    DateTime clock() => now;
    final inbox = AgentActivityInbox(
      finishedTtl: const Duration(seconds: 10),
      clock: clock,
    );
    addTearDown(inbox.dispose);

    final base = now.millisecondsSinceEpoch;
    inbox.mergeTerminal([
      AgentActivityEntry(
        kind: AgentActivityKind.completed,
        id: 'done',
        atMs: base,
        key: 'done-1',
      ),
      AgentActivityEntry(
        kind: AgentActivityKind.waiting,
        id: 'waiting',
        atMs: base,
        key: 'waiting-1',
      ),
      AgentActivityEntry(
        kind: AgentActivityKind.interrupted,
        id: 'native',
        atMs: base,
        key: 'native-1',
      ),
    ]);
    inbox.publish('native', AgentActivityKind.running);
    final nativeAt = inbox.entries.value
        .firstWhere((e) => e.id == 'native')
        .atMs;
    expect(nativeAt, base);

    now = now.add(const Duration(seconds: 11));
    inbox.prune();
    final ids = inbox.entries.value.map((e) => e.id).toSet();
    expect(ids, {'waiting', 'native'});
    expect(
      inbox.entries.value.firstWhere((e) => e.id == 'native').kind,
      AgentActivityKind.running,
    );

    inbox.mergeTerminal([
      AgentActivityEntry(
        kind: AgentActivityKind.completed,
        id: 'done',
        atMs: base,
        key: 'done-1',
      ),
      AgentActivityEntry(
        kind: AgentActivityKind.waiting,
        id: 'waiting',
        atMs: base,
        key: 'waiting-1',
      ),
      AgentActivityEntry(
        kind: AgentActivityKind.waiting,
        id: 'native',
        atMs: base + 11000,
        key: 'native-2',
      ),
    ]);
    expect(inbox.entries.value.map((e) => e.id).toSet(), {'waiting', 'native'});
    expect(
      inbox.entries.value.firstWhere((e) => e.id == 'native').kind,
      AgentActivityKind.running,
    );

    inbox.clear();
    inbox.mergeTerminal([
      AgentActivityEntry(
        kind: AgentActivityKind.waiting,
        id: 'waiting',
        atMs: base,
        key: 'waiting-1',
      ),
    ]);
    expect(
      inbox.entries.value,
      isEmpty,
      reason: 'cleared entries keep their consumed edge keys',
    );

    inbox.mergeTerminal([
      AgentActivityEntry(
        kind: AgentActivityKind.completed,
        id: 'done',
        atMs: now.millisecondsSinceEpoch,
        key: 'done-2',
      ),
    ]);
    expect(inbox.entries.value.single.id, 'done');
    expect(inbox.entries.value.single.kind, AgentActivityKind.completed);
  });

  testWidgets(
    'pending_agents waiting row focuses the pane without flipping to chat',
    (tester) async {
      final registry = WorkspaceTerminalRegistry();
      addTearDown(() {
        registry.disposeAll();
        registry.chatTranscripts.activity.dispose();
      });
      final group = registry.groupFor('work');
      final first = _addPane(registry, 'work', title: 'first');
      final second = _addPane(registry, 'work', title: 'second');
      group.activeId = second.id;
      registry.chatTranscripts.activity.publish(
        first.id,
        AgentActivityKind.waiting,
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: PendingAgents(
              group: group,
              registry: registry.chatTranscripts,
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.hourglass_top), findsOneWidget);
      await tester.tap(find.byIcon(Icons.hourglass_top));
      await tester.pump();
      expect(group.activeId, first.id);
      expect(first.view, PaneMode.terminal);
    },
  );
}
