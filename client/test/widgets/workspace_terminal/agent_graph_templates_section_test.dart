import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/agent_graph_template_store.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_graph_templates_section.dart';

RpcChat? _noChat(String id) => null;

/// Real graph, so applying a template exercises the production add/rollback path.
AgentTaskGraph _graph() => AgentTaskGraph(workspaceId: 'work', lookup: _noChat);

class _RunningGraph extends AgentTaskGraph {
  _RunningGraph() : super(workspaceId: 'work', lookup: _noChat);

  @override
  bool get stopped => false;
}

class _MutatingGraph extends AgentTaskGraph {
  _MutatingGraph() : super(workspaceId: 'work', lookup: _noChat);

  @override
  bool get workspaceMutation => true;
}

/// In-memory store double: the persistence side is covered by the store's own
/// tests, here it only needs deterministic success/failure/pending control.
class _FakeStore extends Mock implements AgentGraphTemplateStore {
  final List<AgentGraphTemplate> templates = [];
  int saveCalls = 0;
  int deleteCalls = 0;
  bool failSave = false;
  bool failDelete = false;
  Completer<AgentGraphTemplate?>? pendingSave;
  int _seq = 0;

  @override
  List<AgentGraphTemplate> list() => [...templates];

  @override
  Future<AgentGraphTemplate?> save({
    required String name,
    required List<AgentGraphTask> tasks,
    String? id,
    bool Function()? active,
  }) async {
    saveCalls++;
    if (pendingSave case final pending?) {
      final result = await pending.future;
      if (active?.call() == false) return null;
      if (result != null) templates.add(result);
      return result;
    }
    if (failSave) return null;
    final template = _template(id ?? 'id${++_seq}', name, [
      for (final task in tasks)
        AgentGraphTemplateTask(
          id: task.id,
          title: task.title,
          prompt: task.prompt,
          dependsOn: task.dependsOn,
          includeSummaries: task.includeSummaries,
          requireApproval: task.requireApproval,
        ),
    ]);
    templates.add(template);
    return template;
  }

  @override
  Future<bool> deleteTemplate(String id, {bool Function()? active}) async {
    deleteCalls++;
    if (failDelete) return false;
    if (active?.call() == false) return false;
    templates.removeWhere((template) => template.id == id);
    return true;
  }
}

AgentGraphTemplate _template(
  String id,
  String name,
  List<AgentGraphTemplateTask> tasks,
) => AgentGraphTemplate(id: id, name: name, tasks: tasks);

AgentGraphTemplateTask _task(
  String id, {
  String? title,
  String? prompt,
  List<String> dependsOn = const [],
}) => AgentGraphTemplateTask(
  id: id,
  title: title ?? 'Task $id',
  prompt: prompt ?? 'Do $id',
  dependsOn: dependsOn,
);

const _nameKey = ValueKey('agentGraphTemplateName');
const _saveKey = ValueKey('agentGraphTemplateSave');
const _noticeKey = ValueKey('agentGraphTemplateNotice');
const _emptyKey = ValueKey('agentGraphTemplateEmpty');
const _plaintextKey = ValueKey('agentGraphTemplatePlaintext');
ValueKey<String> _applyKey(String id) =>
    ValueKey('agentGraphTemplateApply-$id');
ValueKey<String> _deleteKey(String id) =>
    ValueKey('agentGraphTemplateDelete-$id');
ValueKey<String> _countKey(String id) =>
    ValueKey('agentGraphTemplateCount-$id');

Widget _app(AgentTaskGraph graph, AgentGraphTemplateStore store) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: AgentGraphTemplatesSection(graph: graph, store: store),
    ),
  ),
);

void _tallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

String _l10nString(
  WidgetTester tester,
  String Function(AppLocalizations) pick,
) => pick(AppLocalizations.of(tester.element(find.byType(Scaffold))));

void main() {
  testWidgets('saves the current graph as a template and lists it', (
    tester,
  ) async {
    _tallSurface(tester);
    final graph = _graph()
      ..add(title: 'Rename', prompt: 'Rename things')
      ..add(title: 'Verify', prompt: 'Verify things');
    final store = _FakeStore();
    await tester.pumpWidget(_app(graph, store));
    expect(find.byKey(_emptyKey), findsOneWidget);

    await tester.enterText(find.byKey(_nameKey), '  Review flow  ');
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(store.templates, hasLength(1));
    expect(store.templates.single.name, 'Review flow');
    expect(store.templates.single.tasks, hasLength(2));
    expect(store.templates.single.tasks.first.title, 'Rename');
    // The graph itself is never modified by saving.
    expect(graph.tasks, hasLength(2));
    // The list refreshed and the name field was cleared.
    expect(find.byKey(_emptyKey), findsNothing);
    expect(find.text('Review flow'), findsOneWidget);
    expect(find.byKey(_countKey('id1')), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      isEmpty,
    );
    expect(find.byKey(_noticeKey), findsNothing);
  });

  testWidgets('shows the plaintext notice', (tester) async {
    _tallSurface(tester);
    final store = _FakeStore();
    await tester.pumpWidget(_app(_graph(), store));
    expect(find.byKey(_plaintextKey), findsOneWidget);
    expect(
      find.text(_l10nString(tester, (l) => l.agentGraphTemplatePlaintext)),
      findsOneWidget,
    );
    expect(
      find.text(_l10nString(tester, (l) => l.agentGraphTemplates)),
      findsOneWidget,
    );
  });

  testWidgets('lists no templates when the store is empty', (tester) async {
    _tallSurface(tester);
    final store = _FakeStore();
    await tester.pumpWidget(
      _app(_graph()..add(title: 'A', prompt: 'B'), store),
    );
    expect(
      find.text(_l10nString(tester, (l) => l.agentGraphTemplateEmpty)),
      findsOneWidget,
    );
  });

  testWidgets('rejects an empty name without touching the graph', (
    tester,
  ) async {
    _tallSurface(tester);
    final graph = _graph()..add(title: 'Rename', prompt: 'Rename things');
    final store = _FakeStore();
    await tester.pumpWidget(_app(graph, store));

    await tester.enterText(find.byKey(_nameKey), '   ');
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 0);
    expect(graph.tasks, hasLength(1));
    expect(
      find.text(_l10nString(tester, (l) => l.agentGraphTemplateInvalid)),
      findsOneWidget,
    );
  });

  testWidgets('rejects an empty graph', (tester) async {
    _tallSurface(tester);
    final graph = _graph();
    final store = _FakeStore();
    await tester.pumpWidget(_app(graph, store));

    await tester.enterText(find.byKey(_nameKey), 'Empty');
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 0);
    expect(graph.tasks, isEmpty);
    expect(
      find.text(_l10nString(tester, (l) => l.agentGraphTemplateInvalid)),
      findsOneWidget,
    );
  });

  testWidgets('reports a failed save and keeps the graph', (tester) async {
    _tallSurface(tester);
    final graph = _graph()..add(title: 'Rename', prompt: 'Rename things');
    final store = _FakeStore()..failSave = true;
    await tester.pumpWidget(_app(graph, store));

    await tester.enterText(find.byKey(_nameKey), 'Review flow');
    await tester.tap(find.byKey(_saveKey));
    await tester.pumpAndSettle();

    expect(store.saveCalls, 1);
    expect(graph.tasks, hasLength(1));
    expect(find.byKey(_emptyKey), findsOneWidget);
    expect(
      find.text(_l10nString(tester, (l) => l.agentGraphTemplateSaveFailed)),
      findsOneWidget,
    );
  });

  testWidgets('applies a template to a stopped graph without starting it', (
    tester,
  ) async {
    _tallSurface(tester);
    final graph = _graph();
    final store = _FakeStore()
      ..templates.add(
        _template('tpl', 'Review flow', [
          _task('a'),
          _task('b', dependsOn: const ['a']),
        ]),
      );
    await tester.pumpWidget(_app(graph, store));

    await tester.tap(find.byKey(_applyKey('tpl')));
    await tester.pumpAndSettle();

    expect(graph.tasks, hasLength(2));
    expect(graph.stopped, isTrue);
    final second = graph.tasks.firstWhere((task) => task.title == 'Task b');
    final first = graph.tasks.firstWhere((task) => task.title == 'Task a');
    expect(second.dependsOn, [first.id]);
    expect(
      find.text(_l10nString(tester, (l) => l.agentGraphTemplateApplied)),
      findsOneWidget,
    );
    // Template rows stay limited to name + task count.
    expect(tester.widget<Text>(find.byKey(_countKey('tpl'))).data, '2');
  });

  testWidgets('keeps apply disabled while the graph is running', (
    tester,
  ) async {
    _tallSurface(tester);
    final graph = _RunningGraph();
    final store = _FakeStore()
      ..templates.add(_template('tpl', 'Review flow', [_task('a')]));
    await tester.pumpWidget(_app(graph, store));

    final button = tester.widget<TpButton>(find.byKey(_applyKey('tpl')));
    expect(button.onPressed, isNull);
    await tester.tap(find.byKey(_applyKey('tpl')));
    await tester.pumpAndSettle();

    expect(graph.tasks, isEmpty);
    expect(find.byKey(_noticeKey), findsNothing);
  });

  testWidgets('keeps apply disabled during a workspace mutation', (
    tester,
  ) async {
    _tallSurface(tester);
    final graph = _MutatingGraph();
    final store = _FakeStore()
      ..templates.add(_template('tpl', 'Review flow', [_task('a')]));
    await tester.pumpWidget(_app(graph, store));

    expect(
      tester.widget<TpButton>(find.byKey(_applyKey('tpl'))).onPressed,
      isNull,
    );
  });

  testWidgets('reports a failed apply and leaves the graph alone', (
    tester,
  ) async {
    _tallSurface(tester);
    final graph = _graph()..add(title: 'Existing', prompt: 'Keep me');
    final store = _FakeStore()
      // Dependency outside the template: the applier refuses the whole batch.
      ..templates.add(
        _template('tpl', 'Broken', [
          _task('a', dependsOn: const ['ghost']),
        ]),
      );
    await tester.pumpWidget(_app(graph, store));

    await tester.tap(find.byKey(_applyKey('tpl')));
    await tester.pumpAndSettle();

    expect(graph.tasks, hasLength(1));
    expect(graph.tasks.single.title, 'Existing');
    expect(
      find.text(_l10nString(tester, (l) => l.agentGraphTemplateApplyFailed)),
      findsOneWidget,
    );
  });

  testWidgets('deletes a template and refreshes the list', (tester) async {
    _tallSurface(tester);
    final store = _FakeStore()
      ..templates.add(_template('tpl', 'Review flow', [_task('a')]));
    await tester.pumpWidget(_app(_graph(), store));
    expect(find.text('Review flow'), findsOneWidget);

    await tester.tap(find.byKey(_deleteKey('tpl')));
    await tester.pumpAndSettle();

    expect(store.deleteCalls, 1);
    expect(store.templates, isEmpty);
    expect(find.text('Review flow'), findsNothing);
    expect(find.byKey(_emptyKey), findsOneWidget);
  });

  testWidgets('ignores repeated taps while a save is in flight', (
    tester,
  ) async {
    _tallSurface(tester);
    final graph = _graph()..add(title: 'Rename', prompt: 'Rename things');
    final store = _FakeStore()
      ..templates.add(_template('tpl', 'Review flow', [_task('a')]))
      ..pendingSave = Completer<AgentGraphTemplate?>();
    await tester.pumpWidget(_app(graph, store));

    await tester.enterText(find.byKey(_nameKey), 'Review flow');
    await tester.tap(find.byKey(_saveKey));
    await tester.tap(find.byKey(_saveKey));
    await tester.pump();

    expect(store.saveCalls, 1);
    expect(tester.widget<TpButton>(find.byKey(_saveKey)).onPressed, isNull);
    expect(
      tester.widget<TpButton>(find.byKey(_deleteKey('tpl'))).onPressed,
      isNull,
    );

    store.pendingSave!.complete(_template('tpl2', 'Second', [_task('a')]));
    await tester.pumpAndSettle();

    expect(find.text('Review flow'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(tester.widget<TpButton>(find.byKey(_saveKey)).onPressed, isNotNull);
  });

  testWidgets('drops a stale save result after the section is disposed', (
    tester,
  ) async {
    _tallSurface(tester);
    final graph = _graph()..add(title: 'Rename', prompt: 'Rename things');
    final store = _FakeStore()..pendingSave = Completer<AgentGraphTemplate?>();
    await tester.pumpWidget(_app(graph, store));

    await tester.enterText(find.byKey(_nameKey), 'Review flow');
    await tester.tap(find.byKey(_saveKey));
    await tester.pump();

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    store.pendingSave!.complete(_template('tpl', 'Review flow', [_task('a')]));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(store.templates, isEmpty);
  });
}
