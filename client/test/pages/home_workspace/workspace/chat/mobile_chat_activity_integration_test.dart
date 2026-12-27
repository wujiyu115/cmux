import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

Widget _host(ValueListenable<ChatTranscriptSnapshot> transcript) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: ChatTranscriptPane(
      transcript: transcript,
      mobile: true,
      canSend: true,
      onSend: (_) {},
    ),
  ),
);

ChatTranscriptRow _tool(
  String id, {
  String name = 'Bash',
  bool running = false,
  bool failed = false,
}) => ChatTranscriptRow(
  id: id,
  kind: ChatTranscriptRowKind.tool,
  toolName: name,
  detail: 'echo $id',
  text: 'output $id',
  running: running,
  failed: failed,
);

void main() {
  testWidgets(
    'adjacent tools fold into a run and the live header names the current tool',
    (tester) async {
      final transcript = ValueNotifier(
        ChatTranscriptSnapshot(
          family: 'claude',
          sessionId: 's1',
          busy: true,
          rows: [
            _tool('t1'),
            _tool('t2', name: 'Edit', running: true),
          ],
        ),
      );
      addTearDown(transcript.dispose);
      await tester.pumpWidget(_host(transcript));
      await tester.pump();

      expect(find.byKey(const ValueKey('mobileToolRun.t1')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mobileToolRun.t1')),
          matching: find.textContaining('Running Edit'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Running Edit'), findsOneWidget);
      expect(find.byKey(const ValueKey('mobileToolRunRow.t1')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('mobileToolRun.t1')));
      await tester.pump();
      expect(find.byKey(const ValueKey('mobileToolRunRow.t1')), findsOneWidget);
      expect(find.byKey(const ValueKey('mobileToolRunRow.t2')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('a trailing settled run stays live while the turn works', (
    tester,
  ) async {
    final transcript = ValueNotifier(
      ChatTranscriptSnapshot(
        family: 'claude',
        sessionId: 's1',
        busy: true,
        rows: [
          _tool('t1'),
          _tool('t2', name: 'Read'),
        ],
      ),
    );
    addTearDown(transcript.dispose);
    await tester.pumpWidget(_host(transcript));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('mobileToolRun.t1')),
        matching: find.textContaining('Running Read'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Ran 2 tools'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failed tool run opens by default and can be collapsed', (
    tester,
  ) async {
    final transcript = ValueNotifier(
      ChatTranscriptSnapshot(
        family: 'claude',
        sessionId: 's1',
        rows: [
          _tool('t1', failed: true),
          _tool('t2', name: 'Read'),
        ],
      ),
    );
    addTearDown(transcript.dispose);
    await tester.pumpWidget(_host(transcript));
    await tester.pump();

    expect(find.textContaining('Ran 2 tools'), findsOneWidget);
    expect(find.textContaining('1 failed'), findsOneWidget);
    expect(find.byKey(const ValueKey('mobileToolRunRow.t1')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobileChatRow.tool.t1')), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('mobileToolRun.t1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('mobileToolRunRow.t1')), findsNothing);
  });

  testWidgets(
    'mobile renders a subagent roster inline and keeps workflow off the pinned footer',
    (tester) async {
      final transcript = ValueNotifier(
        const ChatTranscriptSnapshot(
          family: 'claude',
          sessionId: 's1',
          rows: [
            ChatTranscriptRow(
              id: 'a1',
              kind: ChatTranscriptRowKind.assistant,
              text: 'Working on it.',
            ),
          ],
          controls: ChatControls(
            workflow: ChatWorkflowState(
              agents: [
                ChatWorkflowAgent(
                  id: 'task1',
                  title: 'Inspect parser',
                  type: 'Explore',
                  phase: ChatWorkflowPhase.completed,
                  summary: 'Found the parser.',
                  usage: ChatWorkflowUsage(durationMs: 65000, toolUses: 2),
                ),
                ChatWorkflowAgent(
                  id: 'task2',
                  title: 'Patch UI',
                  phase: ChatWorkflowPhase.failed,
                  summary: 'Tests failed.',
                ),
              ],
            ),
          ),
        ),
      );
      addTearDown(transcript.dispose);
      await tester.pumpWidget(_host(transcript));
      await tester.pump();

      expect(find.byKey(const ValueKey('mobileWorkflow.s1')), findsOneWidget);
      expect(find.textContaining('Ran 2 subagents'), findsOneWidget);
      expect(find.byKey(const ValueKey('mobileSubagent.task1')), findsNothing);
      // The desktop workflow strip is not shown a second time on mobile.
      expect(find.text('Subagents'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('mobileSubagentSummary')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('mobileSubagent.task1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('mobileSubagent.task2')),
        findsOneWidget,
      );
      expect(find.text('Inspect parser'), findsOneWidget);
      expect(find.text('Patch UI'), findsOneWidget);
    },
  );

  testWidgets(
    'empty mobile transcript still shows subagent activity and progress',
    (tester) async {
      final transcript = ValueNotifier(
        const ChatTranscriptSnapshot(
          family: 'claude',
          sessionId: 's2',
          busy: true,
          controls: ChatControls(
            workflow: ChatWorkflowState(
              agents: [
                ChatWorkflowAgent(
                  id: 'task1',
                  title: 'Live worker',
                  phase: ChatWorkflowPhase.running,
                  startedAtMs: 1000,
                ),
              ],
            ),
          ),
        ),
      );
      addTearDown(transcript.dispose);
      await tester.pumpWidget(_host(transcript));
      await tester.pump();

      expect(find.byKey(const ValueKey('mobileWorkflow.s2')), findsOneWidget);
      expect(find.text('Subagent running'), findsOneWidget);
      expect(find.text('Working…'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('mobileSubagentSingle.task1')),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
