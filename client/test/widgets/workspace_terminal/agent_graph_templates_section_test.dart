import 'dart:async';

import 'package:flutter/foundation.dart';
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

/// Revision notifier double: the store bumps it on every successful write or
/// delete, paired devices do the same through the shared workspace store.
class _Revision extends ValueNotifier<int> {
  _Revision() : super(0);

  void bump() => value = value + 1;

  /// Re-notifies with the same value, like a redundant store broadcast.
  void renotify() => notifyListeners();
}

/// In-memory store double: the persistence side is covered by the store's own
/// tests, here it only needs deterministic success/failure/pending control.
class _FakeStore extends Mock implements AgentGraphTemplateStore {
  final List<AgentGraphTemplate> templates = [];
  final _Revision revisionNotifier = _Revision();
  final Map<String, _FakeStore> workspaces = {};
  final List<String> forWorkspaceCalls = [];
  int saveCalls = 0;
  int deleteCalls = 0;
  int listCalls = 0;
  bool failSave = false;
  bool failDelete = false;
  Completer<AgentGraphTemplate?>? pendingSave;
  int _seq = 0;

  @override
  ValueListenable<int> get revision => revisionNotifier;

  @override
  AgentGraphTemplateStore forWorkspace(String workspaceId) {
    forWorkspaceCalls.add(workspaceId);
    return workspaces.putIfAbsent(workspaceId, _FakeStore.new);
  }

  _FakeStore workspace(String id) => workspaces[id]!;

  @override
  List<AgentGraphTemplate> list() {
    listCalls++;
    return [...templates];
  }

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
      if (result != null) {
        templates.add(result);
        revisionNotifier.bump();
      }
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
    revisionNotifier.bump();
    return template;
  }

  @override
  Future<bool> deleteTemplate(String id, {bool Function()? active}) async {
    deleteCalls++;
    if (failDelete) return false;
    if (active?.call() == false) return false;
    templates.removeWhere((template) => template.id == id);
    revisionNotifier.bump();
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
const _scopeHintKey = ValueKey('agentGraphTemplateScopeHint');
const _privateScopeKey = ValueKey('agentGraphTemplateScopePrivate');
const _workspaceScopeKey = ValueKey('agentGraphTemplateScopeWorkspace');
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

/// A very narrow host, to prove the scope switcher wraps instead of overflowing.
Widget _narrowApp(
  AgentTaskGraph graph,
  AgentGraphTemplateStore store,
  double width,
) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: SingleChildScrollView(
      child: SizedBox(
        width: width,
        child: AgentGraphTemplatesSection(graph: graph, store: store),
      ),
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

  group('template scope', () {
    testWidgets('defaults to the private scope without touching workspace', (
      tester,
    ) async {
      _tallSurface(tester);
      final store = _FakeStore()
        ..templates.add(_template('tpl', 'Private flow', [_task('a')]));
      await tester.pumpWidget(_app(_graph(), store));

      expect(store.forWorkspaceCalls, isEmpty);
      expect(store.workspaces, isEmpty);
      expect(find.text('Private flow'), findsOneWidget);
      expect(
        find.text(
          _l10nString(tester, (l) => l.agentGraphTemplateScopePrivateHint),
        ),
        findsOneWidget,
      );
      expect(
        find.text(_l10nString(tester, (l) => l.agentGraphTemplatePlaintext)),
        findsOneWidget,
      );
      expect(
        tester.widget<TpButton>(find.byKey(_privateScopeKey)).onPressed,
        isNull,
      );
      expect(
        tester.widget<TpButton>(find.byKey(_workspaceScopeKey)).onPressed,
        isNotNull,
      );
    });

    testWidgets('switches to the workspace scope and creates its store once', (
      tester,
    ) async {
      _tallSurface(tester);
      final store = _FakeStore()
        ..templates.add(_template('tpl', 'Private flow', [_task('a')]));
      final shared = store.workspaces.putIfAbsent('work', _FakeStore.new)
        ..templates.add(_template('shared', 'Shared flow', [_task('a')]));
      await tester.pumpWidget(_app(_graph(), store));

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();

      expect(store.forWorkspaceCalls, ['work']);
      // Private templates are never copied into the shared scope.
      expect(shared.templates, hasLength(1));
      expect(find.text('Shared flow'), findsOneWidget);
      expect(find.text('Private flow'), findsNothing);
      expect(
        find.text(
          _l10nString(tester, (l) => l.agentGraphTemplateScopeSharedHint),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          _l10nString(tester, (l) => l.agentGraphTemplateScopeSharedPlaintext),
        ),
        findsOneWidget,
      );
      expect(
        find.text(_l10nString(tester, (l) => l.agentGraphTemplatePlaintext)),
        findsNothing,
      );

      // Switching back and forth reuses the same workspace store.
      await tester.tap(find.byKey(_privateScopeKey));
      await tester.pumpAndSettle();
      expect(find.text('Private flow'), findsOneWidget);
      expect(find.text('Shared flow'), findsNothing);

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();
      expect(store.forWorkspaceCalls, ['work']);
      expect(find.text('Shared flow'), findsOneWidget);
    });

    testWidgets('saves into the workspace store only in the shared scope', (
      tester,
    ) async {
      _tallSurface(tester);
      final graph = _graph()
        ..add(title: 'Rename', prompt: 'Rename things')
        ..add(title: 'Verify', prompt: 'Verify things');
      final store = _FakeStore();
      final shared = store.workspaces.putIfAbsent('work', _FakeStore.new);
      await tester.pumpWidget(_app(graph, store));

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(_nameKey), 'Shared flow');
      await tester.tap(find.byKey(_saveKey));
      await tester.pumpAndSettle();

      expect(store.saveCalls, 0);
      expect(store.templates, isEmpty);
      expect(shared.saveCalls, 1);
      expect(shared.templates.single.name, 'Shared flow');
      expect(shared.templates.single.tasks, hasLength(2));
      expect(find.text('Shared flow'), findsOneWidget);
      expect(find.byKey(_emptyKey), findsNothing);

      // Back in private scope the shared template is invisible and only the
      // private store receives new saves.
      await tester.tap(find.byKey(_privateScopeKey));
      await tester.pumpAndSettle();
      expect(find.text('Shared flow'), findsNothing);
      expect(find.byKey(_emptyKey), findsOneWidget);
      await tester.enterText(find.byKey(_nameKey), 'Private flow');
      await tester.tap(find.byKey(_saveKey));
      await tester.pumpAndSettle();
      expect(store.templates.single.name, 'Private flow');
      expect(shared.templates, hasLength(1));
    });

    testWidgets('applies and deletes workspace templates in the shared scope', (
      tester,
    ) async {
      _tallSurface(tester);
      final graph = _graph();
      final store = _FakeStore();
      final shared = store.workspaces.putIfAbsent('work', _FakeStore.new);
      shared.templates.add(
        _template('shared', 'Shared flow', [
          _task('a'),
          _task('b', dependsOn: const ['a']),
        ]),
      );
      await tester.pumpWidget(_app(graph, store));

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_applyKey('shared')));
      await tester.pumpAndSettle();

      expect(graph.tasks, hasLength(2));
      expect(graph.stopped, isTrue);
      expect(
        find.text(_l10nString(tester, (l) => l.agentGraphTemplateApplied)),
        findsOneWidget,
      );

      await tester.tap(find.byKey(_deleteKey('shared')));
      await tester.pumpAndSettle();

      expect(store.deleteCalls, 0);
      expect(shared.deleteCalls, 1);
      expect(shared.templates, isEmpty);
      expect(find.byKey(_emptyKey), findsOneWidget);
    });

    testWidgets('switching scope clears input and notice', (tester) async {
      _tallSurface(tester);
      final graph = _graph()..add(title: 'Rename', prompt: 'Rename things');
      final store = _FakeStore()..failSave = true;
      await tester.pumpWidget(_app(graph, store));

      await tester.enterText(find.byKey(_nameKey), 'Keep me?');
      await tester.tap(find.byKey(_saveKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_noticeKey), findsOneWidget);

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();

      expect(find.byKey(_noticeKey), findsNothing);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
    });

    testWidgets('drops a stale save after switching scope', (tester) async {
      _tallSurface(tester);
      final graph = _graph()..add(title: 'Rename', prompt: 'Rename things');
      final store = _FakeStore()
        ..pendingSave = Completer<AgentGraphTemplate?>()
        ..templates.add(_template('tpl', 'Private flow', [_task('a')]));
      final shared = store.workspaces.putIfAbsent('work', _FakeStore.new);
      await tester.pumpWidget(_app(graph, store));

      await tester.enterText(find.byKey(_nameKey), 'Private save');
      await tester.tap(find.byKey(_saveKey));
      await tester.pump();

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pump();
      store.pendingSave!.complete(
        _template('tpl2', 'Private save', [_task('a')]),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // The stale result neither landed in either store nor refreshed the list
      // shown for the shared scope.
      expect(store.templates, hasLength(1));
      expect(shared.templates, isEmpty);
      expect(find.text('Private save'), findsNothing);
      expect(find.byKey(_emptyKey), findsOneWidget);
      expect(
        tester.widget<TpButton>(find.byKey(_saveKey)).onPressed,
        isNotNull,
      );
    });

    testWidgets('refreshes when the workspace store revision changes', (
      tester,
    ) async {
      _tallSurface(tester);
      final store = _FakeStore();
      final shared = store.workspaces.putIfAbsent('work', _FakeStore.new);
      await tester.pumpWidget(_app(_graph(), store));

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(_emptyKey), findsOneWidget);

      // A paired device saved a template into the shared workspace store.
      shared.templates.add(_template('remote', 'From phone', [_task('a')]));
      final before = shared.listCalls;
      shared.revisionNotifier.bump();
      await tester.pumpAndSettle();

      expect(find.text('From phone'), findsOneWidget);
      expect(shared.listCalls, before + 1);

      // A redundant broadcast with an unchanged revision does not re-read.
      shared.revisionNotifier.renotify();
      await tester.pumpAndSettle();
      expect(shared.listCalls, before + 1);

      // A paired device deleted it again.
      shared.templates.clear();
      shared.revisionNotifier.bump();
      await tester.pumpAndSettle();
      expect(find.text('From phone'), findsNothing);
      expect(find.byKey(_emptyKey), findsOneWidget);

      // Private writes never refresh the shared list.
      final privateListCalls = store.listCalls;
      store.revisionNotifier.bump();
      await tester.pumpAndSettle();
      expect(store.listCalls, privateListCalls);
      expect(shared.listCalls, before + 2);
    });

    testWidgets('detaches the revision listener on scope switch and dispose', (
      tester,
    ) async {
      _tallSurface(tester);
      final store = _FakeStore();
      final shared = store.workspaces.putIfAbsent('work', _FakeStore.new)
        ..templates.add(_template('tpl', 'Shared flow', [_task('a')]));
      await tester.pumpWidget(_app(_graph(), store));

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_privateScopeKey));
      await tester.pumpAndSettle();

      // Back in the private scope the workspace store is no longer watched.
      final sharedListCalls = shared.listCalls;
      shared.templates.add(_template('tpl2', 'Late phone', [_task('a')]));
      shared.revisionNotifier.bump();
      await tester.pumpAndSettle();
      expect(shared.listCalls, sharedListCalls);
      expect(find.text('Late phone'), findsNothing);

      // Dispose leaves no listener behind: notifying is harmless afterwards.
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      shared.revisionNotifier.bump();
      store.revisionNotifier.bump();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('follows the graph workspace and clears pending state', (
      tester,
    ) async {
      _tallSurface(tester);
      final store = _FakeStore();
      final first = store.workspaces.putIfAbsent('work', _FakeStore.new)
        ..templates.add(_template('one', 'First workspace', [_task('a')]));
      final second = store.workspaces.putIfAbsent('other', _FakeStore.new)
        ..templates.add(_template('two', 'Second workspace', [_task('a')]));
      final graph = _graph()..add(title: 'Rename', prompt: 'Rename things');
      await tester.pumpWidget(_app(graph, store));

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(_nameKey), 'Unsaved');
      expect(find.text('First workspace'), findsOneWidget);

      final other = AgentTaskGraph(workspaceId: 'other', lookup: _noChat);
      await tester.pumpWidget(_app(other, store));
      await tester.pumpAndSettle();

      expect(store.forWorkspaceCalls, ['work', 'other']);
      expect(find.text('Second workspace'), findsOneWidget);
      expect(find.text('First workspace'), findsNothing);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
      expect(first.templates, hasLength(1));
      expect(second.templates, hasLength(1));
    });

    testWidgets('lays out the scope switcher on a narrow screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = _FakeStore()
        ..templates.add(_template('tpl', 'Private flow', [_task('a')]));
      await tester.pumpWidget(_narrowApp(_graph(), store, 280));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(_privateScopeKey), findsOneWidget);
      expect(find.byKey(_workspaceScopeKey), findsOneWidget);
      expect(find.byKey(_scopeHintKey), findsOneWidget);
      expect(find.byKey(_saveKey), findsOneWidget);
      expect(find.byKey(_applyKey('tpl')), findsOneWidget);

      await tester.tap(find.byKey(_workspaceScopeKey));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(_emptyKey), findsOneWidget);
      expect(find.byKey(_scopeHintKey), findsOneWidget);
    });
  });
}
