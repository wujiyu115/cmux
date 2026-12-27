import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/mobile_chat_breathing.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/mobile_chat_disclosures.dart';

const _call = ChatTranscriptRow(
  id: 'rpc-1#tool:a',
  kind: ChatTranscriptRowKind.tool,
  toolName: 'Bash',
  text: 'details',
);
const _other = ChatTranscriptRow(
  id: 'rpc-2#tool:a',
  kind: ChatTranscriptRowKind.tool,
  toolName: 'Bash',
  text: 'other',
);

Widget _host(
  ValueNotifier<ChatTranscriptSnapshot> data,
  MobileChatDisclosures choices,
) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: ChatTranscriptPane(
      transcript: data,
      mobile: true,
      canSend: true,
      onSend: (_) {},
      label: 'pane',
      mobileDisclosures: choices,
    ),
  ),
);

void main() {
  testWidgets(
    'earlier subagents stay with their turn and opening them ignores later updates',
    (tester) async {
      const earlier = ChatWorkflowState(
        agents: [
          ChatWorkflowAgent(
            id: 'same',
            type: 'review',
            title: 'Previous worker',
            phase: ChatWorkflowPhase.completed,
            summary: 'Previous. Original answer.',
          ),
        ],
      );
      ChatTranscriptSnapshot snapshot(String current) => ChatTranscriptSnapshot(
        sessionId: 'chat',
        family: 'codex',
        rows: [
          _call.copyWith(workflowAfter: earlier),
          const ChatTranscriptRow(
            id: 'question',
            kind: ChatTranscriptRowKind.user,
            text: 'Try again',
          ),
        ],
        controls: ChatControls(
          ready: true,
          workflow: ChatWorkflowState(
            agents: [
              ChatWorkflowAgent(
                id: 'same',
                type: 'review',
                title: 'New worker',
                phase: ChatWorkflowPhase.completed,
                summary: current,
              ),
            ],
          ),
        ),
      );
      final data = ValueNotifier(snapshot('New. Later result.'));
      addTearDown(data.dispose);
      await tester.pumpWidget(_host(data, MobileChatDisclosures()));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Previous worker')).dy,
        lessThan(
          tester.getTopLeft(find.text('Try again', findRichText: true)).dy,
        ),
      );
      await tester.tap(find.text('Previous worker'));
      await tester.pumpAndSettle();
      data.value = snapshot('Changed. Another result.');
      await tester.pumpAndSettle();
      expect(find.text('Previous. Original answer.'), findsOneWidget);
      expect(find.text('Changed. Another result.'), findsNothing);
      expect(find.text('New worker'), findsOneWidget);
    },
  );

  testWidgets(
    'narrow mixed activity wraps both counts and names the current tool once',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final data = ValueNotifier(
        ChatTranscriptSnapshot(
          family: 'pi',
          sessionId: 'narrow',
          busy: true,
          rows: [_call.copyWith(running: true)],
          controls: const ChatControls(
            ready: true,
            workflow: ChatWorkflowState(
              agents: [
                ChatWorkflowAgent(
                  id: 'one',
                  type: 'review',
                  phase: ChatWorkflowPhase.running,
                  startedAtMs: 1000,
                ),
                ChatWorkflowAgent(
                  id: 'two',
                  type: 'test',
                  phase: ChatWorkflowPhase.failed,
                ),
              ],
            ),
          ),
        ),
      );
      addTearDown(data.dispose);
      await tester.pumpWidget(_host(data, MobileChatDisclosures()));
      await tester.pump();
      expect(find.textContaining('Running Bash'), findsOneWidget);
      final counts = tester.widget<Text>(find.text('1 running · 1 failed'));
      expect(counts.maxLines, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('legacy, interrupted and failed rows have distinct wire outcomes', () {
    final stopped = _call.copyWith(interrupted: true, running: true);
    expect(stopped.running, isFalse);
    expect(ChatTranscriptRow.fromJson(stopped.toJson()), stopped);
    expect(ChatTranscriptRow.fromJson(_call.toJson()).interrupted, isFalse);
    expect(stopped.copyWith(running: true).running, isFalse);
    final failed = stopped.copyWith(failed: true);
    expect(failed.interrupted, isFalse);
    expect(failed.failed, isTrue);
    expect(ChatTranscriptRow.normalizeDurationMs(999.9), isNull);
  });

  testWidgets(
    'calls sharing an ID remember separate choices on remount, scoped by session',
    (tester) async {
      final memory = MobileChatDisclosures();
      final data = ValueNotifier(
        const ChatTranscriptSnapshot(sessionId: 's', rows: [_call, _other]),
      );
      addTearDown(data.dispose);
      await tester.pumpWidget(_host(data, memory));
      await tester.tap(find.byKey(const Key('mobileToolRun.rpc-1#tool:a')));
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('mobileChatRow.tool.rpc-2#tool:a')),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      data.value = const ChatTranscriptSnapshot(
        sessionId: 's',
        rows: [
          ChatTranscriptRow(
            id: 'history-1#tool:a',
            kind: ChatTranscriptRowKind.tool,
            toolName: 'Bash',
            text: 'details',
          ),
          _other,
        ],
      );
      await tester.pumpWidget(_host(data, memory));
      await tester.pump();
      expect(find.text('other', findRichText: true), findsOneWidget);
      expect(find.text('details', findRichText: true), findsNothing);
      data.value = const ChatTranscriptSnapshot(
        sessionId: 'next',
        rows: [_call, _other],
      );
      await tester.pump();
      expect(
        find.byKey(const Key('mobileChatRow.tool.rpc-2#tool:a')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'a busy turn never reopens a stopped tool, failure preview stays visible',
    (tester) async {
      final data = ValueNotifier(
        ChatTranscriptSnapshot(
          sessionId: 's',
          busy: true,
          rows: [
            _call.copyWith(failed: true, text: 'log\nlast line'),
            _other.copyWith(interrupted: true),
          ],
        ),
      );
      addTearDown(data.dispose);
      await tester.pumpWidget(_host(data, MobileChatDisclosures()));
      await tester.pump();
      expect(find.textContaining('1 failed · 1 interrupted'), findsOneWidget);
      expect(find.text('last line'), findsOneWidget);
      expect(find.textContaining('Running Bash'), findsNothing);
      expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
    },
  );

  testWidgets(
    'subagent sheet follows results and closes without losing roster choices',
    (tester) async {
      ChatTranscriptSnapshot frame(bool busy) => ChatTranscriptSnapshot(
        family: 'pi',
        sessionId: 's',
        controls: ChatControls(
          ready: true,
          workflow: ChatWorkflowState(
            agents: [
              ChatWorkflowAgent(
                id: '1',
                type: 'review',
                title: 'Check code',
                phase: busy
                    ? ChatWorkflowPhase.running
                    : ChatWorkflowPhase.completed,
                steps: busy ? ['Look up docs'] : [],
                summary: busy ? '' : 'First sentence. Last sentence.',
              ),
              const ChatWorkflowAgent(
                id: '2',
                type: 'test',
                title: 'Test code',
                phase: ChatWorkflowPhase.completed,
              ),
              const ChatWorkflowAgent(id: '3', title: 'Plain tool'),
            ],
          ),
        ),
      );
      final data = ValueNotifier(frame(true));
      addTearDown(data.dispose);
      final memory = MobileChatDisclosures();
      await tester.pumpWidget(_host(data, memory));
      await tester.tap(find.byKey(const Key('mobileSubagentSummary')));
      await tester.pump();
      expect(find.text('Plain tool'), findsNothing);
      await tester.tap(find.text('Check code'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsOneWidget);
      data.value = frame(false);
      await tester.pumpAndSettle();
      expect(find.text('First sentence. Last sentence.'), findsOneWidget);
      Navigator.pop(tester.element(find.byType(BottomSheet)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_host(data, memory));
      expect(find.text('First sentence.'), findsOneWidget);
    },
  );

  testWidgets('breathing respects reduced motion and hidden panes', (
    tester,
  ) async {
    Widget pulse(bool reduced, bool enabled) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: TickerMode(
        enabled: enabled,
        child: const MobileChatBreathing(active: true, child: SizedBox()),
      ),
    );
    await tester.pumpWidget(pulse(false, true));
    await tester.pump(const Duration(milliseconds: 400));
    double opacity() => tester
        .widget<FadeTransition>(find.byType(FadeTransition))
        .opacity
        .value;
    expect(opacity(), lessThan(1));
    await tester.pumpWidget(pulse(true, true));
    expect(opacity(), 1);
    await tester.pumpWidget(pulse(false, false));
    expect(opacity(), 1);
    await tester.pumpAndSettle();
  });
}
