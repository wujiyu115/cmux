import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_workflow_strip.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

Widget _host(ChatWorkflowState? workflow, {int maxRows = 3}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: ChatWorkflowStrip(workflow: workflow, maxRows: maxRows),
  ),
);

const _running = ChatWorkflowAgent(
  id: 'toolu_a',
  title: 'Refactor the parser',
  phase: ChatWorkflowPhase.running,
  lastTool: 'Read',
  usage: ChatWorkflowUsage(totalTokens: 700, toolUses: 3, durationMs: 4200),
  steps: ['Read lib/a.dart', 'Grep startChatAgent'],
);

const _done = ChatWorkflowAgent(
  id: 'toolu_b',
  title: 'Find callers',
  phase: ChatWorkflowPhase.completed,
  summary: 'Three call sites.',
);

void main() {
  testWidgets('stays out of the way when there is no workflow', (tester) async {
    await tester.pumpWidget(_host(null));
    expect(find.text('Subagents'), findsNothing);
    await tester.pumpWidget(_host(const ChatWorkflowState()));
    expect(find.text('Subagents'), findsNothing);
  });

  testWidgets('shows counts and one row per task', (tester) async {
    await tester.pumpWidget(
      _host(const ChatWorkflowState(agents: [_running, _done])),
    );
    expect(find.text('Subagents'), findsOneWidget);
    expect(find.text('1 running · 1 done'), findsOneWidget);
    expect(find.text('Refactor the parser'), findsOneWidget);
    expect(find.text('Find callers'), findsOneWidget);
    expect(find.text('Working'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    // Detail rows are not built until the row is opened.
    expect(find.text('Read lib/a.dart'), findsNothing);
    expect(find.text('Three call sites.'), findsNothing);
  });

  testWidgets('a row opens its previews and closes again', (tester) async {
    await tester.pumpWidget(
      _host(const ChatWorkflowState(agents: [_running, _done])),
    );
    await tester.tap(find.text('Refactor the parser'));
    await tester.pump();
    expect(find.text('Read lib/a.dart'), findsOneWidget);
    expect(find.text('Grep startChatAgent'), findsOneWidget);
    expect(find.text('3 tool calls · 700 tokens · 4s'), findsOneWidget);
    expect(find.text('Three call sites.'), findsNothing);

    await tester.tap(find.text('Refactor the parser'));
    await tester.pump();
    expect(find.text('Read lib/a.dart'), findsNothing);
  });

  testWidgets('a finished task is reviewed by its summary', (tester) async {
    await tester.pumpWidget(_host(const ChatWorkflowState(agents: [_done])));
    await tester.tap(find.text('Find callers'));
    await tester.pump();
    expect(find.text('Three call sites.'), findsOneWidget);
    expect(find.textContaining('tool calls'), findsNothing);
  });

  testWidgets('extra tasks stay behind the header toggle', (tester) async {
    final agents = [
      for (var i = 0; i < 5; i++)
        ChatWorkflowAgent(
          id: 't$i',
          title: 'task $i',
          phase: ChatWorkflowPhase.running,
        ),
    ];
    await tester.pumpWidget(
      _host(ChatWorkflowState(agents: agents), maxRows: 2),
    );
    expect(find.text('task 0'), findsOneWidget);
    expect(find.text('task 1'), findsOneWidget);
    expect(find.text('task 4'), findsNothing);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);

    await tester.tap(find.text('Subagents'));
    await tester.pump();
    expect(find.text('task 4'), findsOneWidget);
    expect(find.byIcon(Icons.expand_less), findsOneWidget);
  });

  testWidgets('a task without detail says so instead of guessing', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'toolu_c',
              title: 'Queued',
              type: 'Explore',
              phase: ChatWorkflowPhase.starting,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Queued'));
    await tester.pump();
    expect(find.text('No details yet'), findsOneWidget);
    expect(find.text('Starting'), findsOneWidget);
  });
}
