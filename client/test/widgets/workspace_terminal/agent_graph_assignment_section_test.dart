import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_graph_assignment_section.dart';

class _Agent extends Mock implements RpcChat {}

class _RunningGraph extends AgentTaskGraph {
  _RunningGraph(Map<String, RpcChat> chats)
    : super(workspaceId: 'work', lookup: (id) => chats[id]);
  @override
  bool get running => true;
}

class _ActiveGraph extends AgentTaskGraph {
  _ActiveGraph(Map<String, RpcChat> chats)
    : super(workspaceId: 'work', lookup: (id) => chats[id]);
  @override
  bool get stopped => false;
}

class _MutatingGraph extends AgentTaskGraph {
  _MutatingGraph(Map<String, RpcChat> chats)
    : super(workspaceId: 'work', lookup: (id) => chats[id]);
  @override
  bool get workspaceMutation => true;
}

const _ready = ChatTranscriptSnapshot(controls: ChatControls(ready: true));

const _sectionKey = ValueKey('agentGraphAssignmentSection');
const _confirmKey = ValueKey('agentGraphAssignmentConfirm');
const _refreshKey = ValueKey('agentGraphAssignmentRefresh');
const _previewEmptyKey = ValueKey('agentGraphAssignmentPreviewEmpty');
const _noticeKey = ValueKey('agentGraphAssignmentNotice');
const _onlyAssignKey = ValueKey('agentGraphAssignmentOnlyAssign');
const _sharedDirKey = ValueKey('agentGraphAssignmentSharedDirectory');
const _noPanesKey = ValueKey('agentGraphAssignmentNoPanes');
ValueKey<String> _paneKey(String id) =>
    ValueKey('agentGraphAssignmentPane-$id');
ValueKey<String> _previewKey(String id) =>
    ValueKey('agentGraphAssignmentPreview-$id');

_Agent _chat([ValueNotifier<ChatTranscriptSnapshot>? state]) {
  final notifier = state ?? ValueNotifier(_ready);
  final chat = _Agent();
  when(() => chat.transcript).thenReturn(notifier);
  when(() => chat.directory).thenReturn('/work');
  return chat;
}

AgentTaskGraph _graph(Map<String, RpcChat> chats) =>
    AgentTaskGraph(workspaceId: 'work', lookup: (id) => chats[id]);

Widget _app(AgentTaskGraph graph, Map<String, RpcChat> chats) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: AgentGraphAssignmentSection(
        graph: graph,
        chats: chats,
        label: (id) => 'Pane $id',
      ),
    ),
  ),
);

void _surface(WidgetTester tester, {double width = 320, double height = 1400}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _expand(WidgetTester tester) async {
  await tester.tap(find.text('Assign idle panes'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('only offers the entry when paused with eligible tasks', (
    tester,
  ) async {
    _surface(tester);
    final chats = {'p1': _chat()};
    await tester.pumpWidget(_app(_graph(chats), chats));
    expect(find.byKey(_sectionKey), findsNothing);

    final bound = _graph(chats)
      ..add(title: 'Bound', prompt: 'do', workerId: 'p1');
    await tester.pumpWidget(_app(bound, chats));
    await tester.pump();
    expect(find.byKey(_sectionKey), findsNothing);

    final graph = _graph(chats)..add(title: 'Free', prompt: 'do');
    await tester.pumpWidget(_app(graph, chats));
    await tester.pump();
    expect(find.byKey(_sectionKey), findsOneWidget);
  });

  testWidgets('is hidden while running, active or mutating workspaces', (
    tester,
  ) async {
    _surface(tester);
    final chats = {'p1': _chat()};
    for (final graph in <AgentTaskGraph>[
      _RunningGraph(chats),
      _ActiveGraph(chats),
      _MutatingGraph(chats),
    ]) {
      graph.add(title: 'Task', prompt: 'do');
      await tester.pumpWidget(_app(graph, chats));
      await tester.pump();
      expect(find.byKey(_sectionKey), findsNothing);
    }
  });

  testWidgets('filters panes, defaults to unchecked and shows the notices', (
    tester,
  ) async {
    _surface(tester);
    final chats = <String, RpcChat>{
      'p1': _chat(),
      'busy': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            busy: true,
            controls: ChatControls(ready: true),
          ),
        ),
      ),
      'dialog': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            controls: ChatControls(ready: true, dialog: {'kind': 'permission'}),
          ),
        ),
      ),
      'outbox': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            controls: ChatControls(ready: true, outbox: ['queued']),
          ),
        ),
      ),
      'steer': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            controls: ChatControls(ready: true, pendingSteers: 1),
          ),
        ),
      ),
      'follow': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            controls: ChatControls(ready: true, pendingFollowUps: 1),
          ),
        ),
      ),
      'unavailable': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            unavailable: ChatTranscriptUnavailable.readFailed,
            controls: ChatControls(ready: true),
          ),
        ),
      ),
      'starting': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(controls: ChatControls(ready: false)),
        ),
      ),
      'failed': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            controls: ChatControls(ready: true, failed: true),
          ),
        ),
      ),
    };
    final graph = _graph(chats)..add(title: 'Task A', prompt: 'do');
    await tester.pumpWidget(_app(graph, chats));
    expect(find.byKey(_sectionKey), findsOneWidget);
    expect(find.byKey(_paneKey('p1')), findsNothing);
    await _expand(tester);
    expect(find.byKey(_paneKey('p1')), findsOneWidget);
    for (final id in [
      'busy',
      'dialog',
      'outbox',
      'steer',
      'follow',
      'unavailable',
      'starting',
      'failed',
    ]) {
      expect(find.byKey(_paneKey(id)), findsNothing);
    }
    final tile = tester.widget<CheckboxListTile>(find.byKey(_paneKey('p1')));
    expect(tile.value, isFalse);
    expect(find.byKey(_previewEmptyKey), findsOneWidget);
    expect(tester.widget<TpButton>(find.byKey(_confirmKey)).onPressed, isNull);
    expect(find.byKey(_onlyAssignKey), findsOneWidget);
    expect(find.byKey(_sharedDirKey), findsOneWidget);
    expect(
      find.textContaining('share the same working directory'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the no idle pane message when every pane is busy', (
    tester,
  ) async {
    _surface(tester);
    final chats = {
      'p1': _chat(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            busy: true,
            controls: ChatControls(ready: true),
          ),
        ),
      ),
    };
    final graph = _graph(chats)..add(title: 'Task A', prompt: 'do');
    await tester.pumpWidget(_app(graph, chats));
    await _expand(tester);
    expect(find.byKey(_noPanesKey), findsOneWidget);
    expect(find.byKey(_previewEmptyKey), findsOneWidget);
    expect(tester.widget<TpButton>(find.byKey(_confirmKey)).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('previews and assigns selected panes without running anything', (
    tester,
  ) async {
    _surface(tester);
    final chatA = _chat();
    final chatB = _chat();
    final chats = {'a': chatA, 'b': chatB};
    final graph = _graph(chats);
    final first = graph.add(
      title: 'First task',
      prompt: 'one',
      requireApproval: true,
    )!;
    final second = graph.add(title: 'Second task', prompt: 'two')!;
    graph.task(first)!.approved = true;
    final ticket = graph.task(first)!.approvalTicket;
    await tester.pumpWidget(_app(graph, chats));
    await _expand(tester);
    await tester.tap(find.byKey(_paneKey('b')));
    await tester.pump();
    await tester.tap(find.byKey(_paneKey('a')));
    await tester.pump();
    expect(find.byKey(_previewKey(first)), findsOneWidget);
    expect(find.text('First task → Pane b'), findsOneWidget);
    expect(find.text('Second task → Pane a'), findsOneWidget);
    expect(find.byKey(_previewEmptyKey), findsNothing);
    expect(
      tester.widget<TpButton>(find.byKey(_confirmKey)).onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(_confirmKey));
    await tester.pumpAndSettle();

    expect(graph.task(first)!.workerId, 'b');
    expect(graph.task(second)!.workerId, 'a');
    expect(graph.task(first)!.approved, isFalse);
    expect(graph.task(first)!.approvalTicket, isNot(ticket));
    expect(graph.task(first)!.running, isFalse);
    expect(graph.task(second)!.running, isFalse);
    expect(graph.stopped, isTrue);
    expect(graph.running, isFalse);
    expect(graph.task(first)!.attempts, isEmpty);
    expect(find.byKey(_sectionKey), findsNothing);
    verifyNever(
      () => chatA.dispatch(any(), any(), requestId: any(named: 'requestId')),
    );
    verifyNever(
      () => chatB.dispatch(any(), any(), requestId: any(named: 'requestId')),
    );
    verifyNever(
      () => chatA.dispatchConfirmed(
        any(),
        any(),
        requestId: any(named: 'requestId'),
      ),
    );
    verifyNever(
      () => chatB.dispatchConfirmed(
        any(),
        any(),
        requestId: any(named: 'requestId'),
      ),
    );
  });

  testWidgets('rejects a stale preview instead of regenerating and applying', (
    tester,
  ) async {
    _surface(tester);
    final chats = {'p1': _chat()};
    final graph = _graph(chats);
    final first = graph.add(title: 'First task', prompt: 'do')!;
    await tester.pumpWidget(_app(graph, chats));
    await _expand(tester);
    await tester.tap(find.byKey(_paneKey('p1')));
    await tester.pump();
    expect(find.byKey(_previewKey(first)), findsOneWidget);

    final second = graph.add(title: 'Second task', prompt: 'more')!;
    await tester.pump();
    expect(find.byKey(_previewKey(second)), findsNothing);

    await tester.tap(find.byKey(_confirmKey));
    await tester.pumpAndSettle();

    expect(graph.task(first)!.workerId, isNull);
    expect(graph.task(second)!.workerId, isNull);
    expect(find.byKey(_noticeKey), findsOneWidget);
    expect(
      find.text(
        'The preview is no longer valid. Regenerate it before assigning.',
      ),
      findsOneWidget,
    );
    expect(tester.widget<TpButton>(find.byKey(_confirmKey)).onPressed, isNull);

    await tester.tap(find.byKey(_refreshKey));
    await tester.pumpAndSettle();
    expect(find.byKey(_noticeKey), findsNothing);
    expect(find.byKey(_previewKey(first)), findsOneWidget);
    expect(find.byKey(_previewKey(second)), findsOneWidget);

    await tester.tap(find.byKey(_confirmKey));
    await tester.pumpAndSettle();
    expect(graph.task(first)!.workerId, 'p1');
    expect(graph.task(second)!.workerId, 'p1');
  });

  testWidgets('revalidates pane state on confirm and rejects stale preview', (
    tester,
  ) async {
    _surface(tester);
    final state = ValueNotifier(_ready);
    final chat = _chat(state);
    final chats = {'p1': chat};
    final graph = _graph(chats);
    final taskId = graph.add(title: 'Task', prompt: 'do')!;
    await tester.pumpWidget(_app(graph, chats));
    await _expand(tester);
    await tester.tap(find.byKey(_paneKey('p1')));
    await tester.pump();
    expect(find.byKey(_previewKey(taskId)), findsOneWidget);

    state.value = const ChatTranscriptSnapshot(
      busy: true,
      controls: ChatControls(ready: true),
    );
    await tester.pump();
    await tester.tap(find.byKey(_confirmKey));
    await tester.pumpAndSettle();

    expect(graph.task(taskId)!.workerId, isNull);
    expect(find.byKey(_noticeKey), findsOneWidget);

    state.value = _ready;
    await tester.pump();
    await tester.tap(find.byKey(_refreshKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_confirmKey));
    await tester.pumpAndSettle();
    expect(graph.task(taskId)!.workerId, 'p1');
  });

  testWidgets('fits a narrow screen with notices and preview', (tester) async {
    _surface(tester, width: 300, height: 1000);
    final chatA = _chat();
    final chatB = _chat();
    final chats = {'p1': chatA, 'p2': chatB};
    final graph = _graph(chats);
    graph.add(
      title: 'A very long task title that should wrap or ellipsize',
      prompt: 'one',
    );
    graph.add(
      title: 'Another long task title for the narrow preview row',
      prompt: 'two',
    );
    await tester.pumpWidget(_app(graph, chats));
    await _expand(tester);
    await tester.tap(find.byKey(_paneKey('p1')));
    await tester.pump();
    await tester.tap(find.byKey(_paneKey('p2')));
    await tester.pump();
    expect(find.byKey(_sharedDirKey), findsOneWidget);
    expect(find.byKey(_onlyAssignKey), findsOneWidget);
    expect(find.textContaining('Pane p1'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
