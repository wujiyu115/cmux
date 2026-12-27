import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/mobile_chat_workflow.dart';
import 'package:teampilot/services/chat/chat_workflow.dart';

const _fg = Color(0xFFE6E6E6);

DateTime _at(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

Widget _host(
  ChatWorkflowState workflow, {
  bool includesTools = false,
  DateTime Function()? now,
  bool tickerEnabled = true,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  theme: ThemeData(useMaterial3: true),
  home: Scaffold(
    body: TickerMode(
      enabled: tickerEnabled,
      child: MobileChatWorkflow(
        workflow: workflow,
        foreground: _fg,
        includesTools: includesTools,
        now: now,
      ),
    ),
  ),
);

const _detail = ChatWorkflowAgent(
  id: 'a1',
  title: 'Refactor the parser',
  type: 'general-purpose',
  phase: ChatWorkflowPhase.running,
  lastTool: 'Read',
  steps: ['Read lib/a.dart', 'Grep startChatAgent'],
  usage: ChatWorkflowUsage(totalTokens: 700, toolUses: 3),
  startedAtMs: 1000,
);

const _done = ChatWorkflowAgent(
  id: 'a2',
  title: 'Find callers',
  type: 'Explore',
  phase: ChatWorkflowPhase.completed,
  summary: 'Three call sites.',
  usage: ChatWorkflowUsage(durationMs: 4200),
  startedAtMs: 1000,
  settledAtMs: 5200,
);

void main() {
  testWidgets('stays out of the way without subagents', (tester) async {
    await tester.pumpWidget(_host(const ChatWorkflowState()));
    expect(find.byIcon(Icons.smart_toy), findsNothing);
    expect(find.byKey(const ValueKey('mobileSubagentSummary')), findsNothing);
  });

  testWidgets('single subagent renders one row directly, no summary row', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              type: 'Explore',
              phase: ChatWorkflowPhase.running,
              startedAtMs: 1000,
            ),
          ],
        ),
        now: () => _at(5000),
      ),
    );
    expect(find.byKey(const ValueKey('mobileSubagentSummary')), findsNothing);
    expect(
      find.byKey(const ValueKey('mobileSubagentSingle.a1')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('mobileSubagent.a1')), findsOneWidget);
    // Title is empty, so the agent type stands in for it.
    expect(find.text('Explore'), findsOneWidget);
    // Working with no previews yet falls back to the shared working label.
    expect(find.text('Subagent running'), findsOneWidget);
    expect(find.text('4s'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('single subagent falls back to the generic label', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              phase: ChatWorkflowPhase.completed,
              summary: 'All green.',
            ),
          ],
        ),
      ),
    );
    expect(find.text('Subagent'), findsOneWidget);
    expect(find.text('All green.'), findsOneWidget);
  });

  testWidgets('includesTools keeps only agents that name a type', (
    tester,
  ) async {
    const agents = [
      ChatWorkflowAgent(id: 'a1', type: 'Explore', title: 'One'),
      ChatWorkflowAgent(id: 'a2', type: 'general-purpose', title: 'Two'),
      ChatWorkflowAgent(id: 'a3', title: 'Bare tool'),
    ];
    await tester.pumpWidget(
      _host(const ChatWorkflowState(agents: agents), includesTools: true),
    );
    expect(find.text('2 subagents'), findsOneWidget);
    await tester.pumpWidget(
      _host(const ChatWorkflowState(agents: agents), includesTools: false),
    );
    expect(find.text('3 subagents'), findsOneWidget);
  });

  testWidgets('multiple subagents collapse behind a summary row', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(agents: [_detail, _done]),
        now: () => _at(7000),
      ),
    );
    final summary = find.byKey(const ValueKey('mobileSubagentSummary'));
    expect(summary, findsOneWidget);
    expect(find.byIcon(Icons.smart_toy), findsOneWidget);
    expect(find.text('2 subagents'), findsOneWidget);
    expect(find.text('1 running · 1 done'), findsOneWidget);
    // Roster span: first start (1000) to now (7000) while one task still runs.
    expect(find.text('6s'), findsOneWidget);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);
    // Children are not built until the summary row is opened.
    expect(find.byKey(const ValueKey('mobileSubagent.a1')), findsNothing);
    expect(find.byKey(const ValueKey('mobileSubagent.a2')), findsNothing);

    await tester.tap(summary);
    await tester.pump();
    expect(find.byKey(const ValueKey('mobileSubagent.a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobileSubagent.a2')), findsOneWidget);
    expect(find.text('Refactor the parser'), findsOneWidget);
    expect(find.text('Find callers'), findsOneWidget);
    expect(find.byIcon(Icons.expand_less), findsOneWidget);
    // Working rows preview the latest step; finished rows preview the summary.
    expect(find.text('Grep startChatAgent'), findsOneWidget);
    expect(find.text('Three call sites.'), findsOneWidget);

    await tester.tap(summary);
    await tester.pump();
    expect(find.byKey(const ValueKey('mobileSubagent.a1')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('one shared state reads as the singular state label', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              title: 'One',
              phase: ChatWorkflowPhase.running,
            ),
            ChatWorkflowAgent(
              id: 'a2',
              title: 'Two',
              phase: ChatWorkflowPhase.running,
            ),
          ],
        ),
      ),
    );
    expect(find.text('Working'), findsOneWidget);
  });

  testWidgets('a failed state is printed in the theme error color', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              title: 'Checkout',
              phase: ChatWorkflowPhase.failed,
            ),
            ChatWorkflowAgent(
              id: 'a2',
              title: 'Lint',
              phase: ChatWorkflowPhase.completed,
            ),
          ],
        ),
      ),
    );
    final context = tester.element(
      find.byKey(const ValueKey('mobileSubagentSummary')),
    );
    final error = Theme.of(context).colorScheme.error;
    final state = tester.widget<Text>(find.text('1 done · 1 failed'));
    expect(state.style?.color, error);
  });

  testWidgets('a child row toggles its inline details', (tester) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(agents: [_detail, _done]),
        now: () => _at(7000),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('mobileSubagentSummary')));
    await tester.pump();
    expect(find.byKey(const ValueKey('mobileSubagentDetail.a1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('mobileSubagentToggle.a1')));
    await tester.pump();
    final detail = find.byKey(const ValueKey('mobileSubagentDetail.a1'));
    expect(detail, findsOneWidget);
    // Expanding replaces the preview so the latest step appears only once.
    expect(find.text('Grep startChatAgent'), findsOneWidget);
    expect(find.text('Read lib/a.dart'), findsOneWidget);
    expect(find.text('Last: Read'), findsOneWidget);
    expect(find.text('3 tool calls · 700 tokens'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('mobileSubagentToggle.a1')));
    await tester.pump();
    expect(detail, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a row with nothing to show is not tappable', (tester) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              title: 'Bare',
              phase: ChatWorkflowPhase.running,
            ),
            ChatWorkflowAgent(
              id: 'a2',
              title: 'Other',
              phase: ChatWorkflowPhase.completed,
            ),
          ],
        ),
        now: () => _at(7000),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('mobileSubagentSummary')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('mobileSubagent.a1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('mobileSubagentDetail.a1')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finished clock hides under a second and prefers usage', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              title: 'Blink',
              phase: ChatWorkflowPhase.completed,
              startedAtMs: 1000,
              settledAtMs: 1400,
            ),
          ],
        ),
      ),
    );
    expect(find.text('0s'), findsNothing);
    expect(find.text('1s'), findsNothing);

    await tester.pumpWidget(_host(const ChatWorkflowState(agents: [_done])));
    // 4200ms of usage wins over the 4200ms wall-clock span: "4s", not "0s".
    expect(find.text('4s'), findsOneWidget);
    expect(find.text('Find callers'), findsOneWidget);
  });

  testWidgets('a working clock ticks while TickerMode is enabled', (
    tester,
  ) async {
    var nowMs = 5000;
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              type: 'Explore',
              phase: ChatWorkflowPhase.running,
              startedAtMs: 1000,
            ),
          ],
        ),
        now: () => _at(nowMs),
      ),
    );
    expect(find.text('4s'), findsOneWidget);
    nowMs = 8000;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('7s'), findsOneWidget);
    nowMs = 9000;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('8s'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the ticker stops when TickerMode is disabled', (tester) async {
    var nowMs = 5000;
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              type: 'Explore',
              phase: ChatWorkflowPhase.running,
              startedAtMs: 1000,
            ),
          ],
        ),
        now: () => _at(nowMs),
        tickerEnabled: false,
      ),
    );
    expect(find.text('4s'), findsOneWidget);
    nowMs = 9000;
    await tester.pump(const Duration(seconds: 2));
    // No timer ran, so the clock still reads its build-time value.
    expect(find.text('4s'), findsOneWidget);
    expect(find.text('8s'), findsNothing);
  });

  testWidgets('the ticker stops once every task reaches an outcome', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ChatWorkflowState(
          agents: [
            ChatWorkflowAgent(
              id: 'a1',
              type: 'Explore',
              phase: ChatWorkflowPhase.running,
              startedAtMs: 1000,
            ),
          ],
        ),
        now: () => _at(5000),
      ),
    );
    expect(find.text('4s'), findsOneWidget);
    await tester.pumpWidget(
      _host(const ChatWorkflowState(agents: [_done]), now: () => _at(5200)),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('4s'), findsOneWidget);
    expect(find.text('Find callers'), findsOneWidget);
  });
}
