import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/agent_graph_template_store.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_transcript_session.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_graph_board.dart';

class _Agent extends Mock implements RpcChat {}

/// Real graph with the persistence/storage states pinned, so the board's
/// storage UI is tested without touching the app data directory.
class _FakeGraph extends AgentTaskGraph {
  _FakeGraph({this.persistenceAvailable = true})
    : super(workspaceId: 'work', lookup: _noChat);

  static RpcChat? _noChat(String id) => null;

  @override
  bool persistenceAvailable;
  @override
  bool persistent = false;
  @override
  bool restored = false;
  @override
  bool saveFailed = false;

  @override
  void setPersistent(bool value) {
    persistent = value;
    notifyListeners();
  }
}

const _plaintextNotice =
    'Prompts and required result summaries are saved in plain text on this '
    'machine.';

Widget _app(
  WorkspaceTerminalGroup group,
  WorkspaceTerminalRegistry registry, {
  AgentTaskGraph? graph,
  AgentGraphTemplateStore? templateStore,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: AgentGraphBoard(
        group: group,
        registry: registry.chatTranscripts,
        graph: graph,
        templateStore: templateStore,
      ),
    ),
  ),
);

void _tallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Registers one open pane running [agent] on `/wt/a`.
({RpcChat agent, ValueNotifier<ChatTranscriptSnapshot> state}) _openAgent(
  WorkspaceTerminalRegistry registry,
  WorkspaceTerminalGroup group,
) {
  final agent = _Agent();
  final state = ValueNotifier(
    const ChatTranscriptSnapshot(
      family: 'pi',
      controls: ChatControls(ready: true),
    ),
  );
  when(() => agent.transcript).thenReturn(state);
  when(() => agent.directory).thenReturn('/wt/a');
  when(
    () => agent.dispatchConfirmed(
      any(),
      any(),
      requestId: any(named: 'requestId'),
    ),
  ).thenReturn(true);
  final entry = group.addEntry(
    cwd: '/wt/a',
    spec: const WorkspaceTerminalLocalSpec('/bin/bash'),
    session: TerminalSession(
      executable: '/bin/bash',
      validateLaunch: false,
      parseExecutable: false,
    ),
    select: true,
  );
  registry.chatTranscripts.register(
    entry.id,
    ChatTranscriptSession(
      paneId: entry.id,
      resolveContext: (_) async => throw StateError('unused'),
      target: () => RuntimeTarget.local(),
      directory: () => '/wt/a',
      startedAt: DateTime.now(),
      rpc: agent,
    ),
  );
  return (agent: agent, state: state);
}

void main() {
  testWidgets(
    'creates a task on the desktop board and runs it on an open pane',
    (tester) async {
      _tallSurface(tester);
      SharedPreferences.setMockInitialValues({});
      final registry = WorkspaceTerminalRegistry();
      final group = registry.groupFor('work');
      addTearDown(registry.disposeAll);
      final (:agent, :state) = _openAgent(registry, group);
      await tester.pumpWidget(_app(group, registry));
      await tester.pumpAndSettle();
      expect(find.text('No tasks yet'), findsOneWidget);

      await tester.tap(find.textContaining('/wt/a'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).at(0), 'dev');
      await tester.enterText(find.byType(EditableText).at(1), 'do the work');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add task'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ready'), findsOneWidget);

      await tester.tap(find.text('Run graph'));
      await tester.pumpAndSettle();
      verify(
        () => agent.dispatchConfirmed(
          'send',
          'do the work',
          requestId: any(named: 'requestId'),
        ),
      ).called(1);
      expect(find.textContaining('Running'), findsWidgets);

      state.value = const ChatTranscriptSnapshot(
        busy: true,
        controls: ChatControls(ready: true),
      );
      state.value = const ChatTranscriptSnapshot(
        controls: ChatControls(
          ready: true,
          turnOutcome: 'failed',
          error: 'boom',
        ),
      );
      await tester.pumpAndSettle();
      final graph = registry.chatTranscripts.tasks.graphFor('work');
      expect(graph.tasks.single.status, AgentNodeStatus.failed);
      await tester.tap(find.textContaining('Failed').first);
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      registry.chatTranscripts.activity.dispose();
      state.dispose();
    },
  );

  testWidgets('holds a task until it is approved, then dispatches it once', (
    tester,
  ) async {
    _tallSurface(tester);
    SharedPreferences.setMockInitialValues({});
    final registry = WorkspaceTerminalRegistry();
    final group = registry.groupFor('work');
    addTearDown(registry.disposeAll);
    final (:agent, :state) = _openAgent(registry, group);
    await tester.pumpWidget(_app(group, registry));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('/wt/a'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).at(0), 'review');
    await tester.enterText(find.byType(EditableText).at(1), 'check the diff');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pass dependency summaries'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve before dispatch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();

    final graph = registry.chatTranscripts.tasks.graphFor('work');
    final task = graph.tasks.single;
    expect(task.includeSummaries, isTrue);
    expect(task.requireApproval, isTrue);
    expect(task.awaitingApproval, isTrue);
    expect(find.textContaining('Summaries'), findsOneWidget);
    expect(find.textContaining('Needs approval'), findsOneWidget);
    expect(find.textContaining('Awaiting approval'), findsOneWidget);

    await tester.tap(find.text('Run graph'));
    await tester.pumpAndSettle();
    verifyNever(
      () => agent.dispatchConfirmed(
        any(),
        any(),
        requestId: any(named: 'requestId'),
      ),
    );
    expect(find.text('Approve'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    verify(
      () => agent.dispatchConfirmed(
        'send',
        'check the diff',
        requestId: any(named: 'requestId'),
      ),
    ).called(1);
    expect(task.awaitingApproval, isFalse);
    expect(find.text('Approve'), findsNothing);
    expect(find.textContaining('Awaiting approval'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    registry.chatTranscripts.activity.dispose();
    state.dispose();
  });

  testWidgets('shows saved templates when the board owns a template store', (
    tester,
  ) async {
    _tallSurface(tester);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final registry = WorkspaceTerminalRegistry();
    final group = registry.groupFor('work');
    addTearDown(registry.disposeAll);
    final graph = _FakeGraph();
    await tester.pumpWidget(
      _app(
        group,
        registry,
        graph: graph,
        templateStore: AgentGraphTemplateStore(prefs, 'local'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Task templates'), findsOneWidget);
    expect(find.text('No saved templates yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'persistence switch warns that prompts are stored as plain text',
    (tester) async {
      _tallSurface(tester);
      SharedPreferences.setMockInitialValues({});
      final registry = WorkspaceTerminalRegistry();
      final group = registry.groupFor('work');
      addTearDown(registry.disposeAll);
      final graph = _FakeGraph();
      await tester.pumpWidget(_app(group, registry, graph: graph));
      await tester.pumpAndSettle();

      expect(find.text('Persist this graph locally'), findsOneWidget);
      expect(find.text(_plaintextNotice), findsNothing);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNotNull);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(graph.persistent, isTrue);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      expect(find.text(_plaintextNotice), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(graph.persistent, isFalse);
      expect(find.text(_plaintextNotice), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      registry.chatTranscripts.activity.dispose();
    },
  );

  testWidgets('shows unavailable, save failure and restored hints', (
    tester,
  ) async {
    _tallSurface(tester);
    SharedPreferences.setMockInitialValues({});
    final registry = WorkspaceTerminalRegistry();
    final group = registry.groupFor('work');
    addTearDown(registry.disposeAll);
    final graph = _FakeGraph(persistenceAvailable: false)
      ..restored = true
      ..saveFailed = true;
    await tester.pumpWidget(_app(group, registry, graph: graph));
    await tester.pumpAndSettle();

    final toggle = tester.widget<Switch>(find.byType(Switch));
    expect(toggle.onChanged, isNull);
    expect(find.text('Local persistence is unavailable.'), findsOneWidget);
    expect(find.text('Could not save the graph locally.'), findsOneWidget);
    expect(find.textContaining('Graph restored and paused'), findsOneWidget);
    expect(find.textContaining('Assign panes before running'), findsOneWidget);
    // A restored graph stays paused, so the run control is still offered.
    expect(find.text('Run graph'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    registry.chatTranscripts.activity.dispose();
  });
}
