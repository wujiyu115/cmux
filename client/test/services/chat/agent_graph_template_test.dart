import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_graph_runner.dart';
import 'package:teampilot/services/chat/agent_graph_template_store.dart';

class _FailingPrefs extends Mock implements SharedPreferences {
  _FailingPrefs(this.values);

  final Map<String, Object> values;

  @override
  Set<String> getKeys() => values.keys.toSet();

  @override
  Object? get(String key) => values[key];

  @override
  bool containsKey(String key) => values.containsKey(key);

  @override
  Future<bool> setString(String key, String value) async => false;

  @override
  Future<bool> remove(String key) async {
    values.remove(key);
    return true;
  }
}

class _FailingGraph extends AgentTaskGraph {
  _FailingGraph({required this.failAt})
    : super(workspaceId: 'ws', lookup: (_) => null);

  final int failAt;
  int calls = 0;
  final List<String> removed = <String>[];

  @override
  String? add({
    required String title,
    required String prompt,
    List<String> dependsOn = const [],
    String? workerId,
    bool includeSummaries = false,
    bool requireApproval = false,
  }) {
    calls++;
    if (calls == failAt) return null;
    return super.add(
      title: title,
      prompt: prompt,
      dependsOn: dependsOn,
      workerId: workerId,
      includeSummaries: includeSummaries,
      requireApproval: requireApproval,
    );
  }

  @override
  bool remove(String id) {
    removed.add(id);
    return super.remove(id);
  }
}

String _prefix(String home) =>
    'chat.graph_template.v1.${base64Url.encode(utf8.encode(home))}.';

AgentGraphTask _task(
  String id, {
  String? title,
  String? prompt,
  List<String> deps = const [],
  bool includeSummaries = false,
  bool requireApproval = false,
}) {
  return AgentGraphTask(
    id: id,
    title: title ?? 'Title $id',
    prompt: prompt ?? 'Prompt $id',
    dependsOn: deps,
    includeSummaries: includeSummaries,
    requireApproval: requireApproval,
  );
}

AgentTaskGraph _graph() {
  final graph = AgentTaskGraph(workspaceId: 'ws', lookup: (_) => null);
  addTearDown(graph.dispose);
  return graph;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late AgentGraphTemplateStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    store = AgentGraphTemplateStore(prefs, 'home-a');
  });

  test('saves, restores and round-trips without runtime task fields', () async {
    final runtime =
        _task(
            'a',
            title: 'A',
            prompt: 'Prompt A',
            includeSummaries: true,
            requireApproval: true,
          )
          ..workerId = 'pane-1'
          ..status = AgentNodeStatus.running
          ..resultSummary = 'secret'
          ..attempts.add(
            AgentAttempt(number: 1, workerId: 'pane-1', worktree: '/private'),
          );
    final saved = await store.save(
      name: '  Plan  ',
      tasks: [
        runtime,
        _task('b', title: 'B', deps: ['a']),
      ],
    );
    expect(saved, isNotNull);
    expect(saved!.id, isNotEmpty);
    expect(saved.name, 'Plan');
    expect(saved.tasks.length, 2);
    expect(saved.tasks.first.includeSummaries, isTrue);
    expect(saved.tasks.first.requireApproval, isTrue);

    final key = prefs.getKeys().single;
    expect(key.startsWith(_prefix('home-a')), isTrue);
    final raw = prefs.get(key) as String;
    expect(raw.contains('workerId'), isFalse);
    expect(raw.contains('worktree'), isFalse);
    expect(raw.contains('attempts'), isFalse);
    expect(raw.contains('status'), isFalse);
    expect(raw.contains('secret'), isFalse);

    final restored = AgentGraphTemplateStore(prefs, 'home-a').list();
    expect(restored, hasLength(1));
    final template = restored.single;
    expect(template.id, saved.id);
    expect(template.name, 'Plan');
    expect(template.tasks, hasLength(2));
    expect(template.tasks[0].title, 'A');
    expect(template.tasks[0].prompt, 'Prompt A');
    expect(template.tasks[0].dependsOn, isEmpty);
    expect(template.tasks[0].includeSummaries, isTrue);
    expect(template.tasks[0].requireApproval, isTrue);
    expect(template.tasks[1].dependsOn, ['a']);

    final round = AgentGraphTemplate.fromJson(
      jsonDecode(jsonEncode(template.toJson())),
    );
    expect(round, isNotNull);
    expect(round!.id, template.id);
    expect(round.name, template.name);
    expect(round.tasks[1].dependsOn, ['a']);

    final graph = _graph();
    expect(applyAgentGraphTemplate(graph, template), isTrue);
    expect(graph.tasks, hasLength(2));
    final parent = graph.tasks.firstWhere((t) => t.title == 'A');
    final child = graph.tasks.firstWhere((t) => t.title == 'B');
    expect(child.dependsOn, [parent.id]);
  });

  test(
    'fromJson is forgiving about compatible extras but rejects bad data',
    () {
      final compatible = AgentGraphTemplate.fromJson({
        'id': 'x',
        'name': '  Legacy  ',
        'updatedAt': 123,
        'version': 1,
        'tasks': [
          {'id': 'a', 'title': 'A', 'prompt': 'PA', 'unknown': true},
          {
            'id': 'b',
            'title': 'B',
            'prompt': 'PB',
            'dependsOn': ['a'],
            'includeSummaries': true,
          },
        ],
      });
      expect(compatible, isNotNull);
      expect(compatible!.name, 'Legacy');
      expect(compatible.tasks[0].dependsOn, isEmpty);
      expect(compatible.tasks[0].includeSummaries, isFalse);
      expect(compatible.tasks[1].includeSummaries, isTrue);
      expect(compatible.tasks[1].requireApproval, isFalse);

      expect(AgentGraphTemplate.fromJson(null), isNull);
      expect(AgentGraphTemplate.fromJson('nope'), isNull);
      expect(
        AgentGraphTemplate.fromJson({'id': '', 'name': 'N', 'tasks': []}),
        isNull,
      );
      expect(
        AgentGraphTemplate.fromJson({'id': 'x', 'name': 'N', 'tasks': []}),
        isNull,
      );
      expect(
        AgentGraphTemplate.fromJson({
          'id': 'x',
          'name': 'N',
          'tasks': [
            {'id': 'a', 'title': 'A'},
          ],
        }),
        isNull,
      );
      expect(
        AgentGraphTemplate.fromJson({
          'id': 'x',
          'name': 'N',
          'tasks': [
            {'id': 'a', 'title': 'A', 'prompt': 'P', 'dependsOn': 'bad'},
          ],
        }),
        isNull,
      );
    },
  );

  test('templates are isolated by home', () async {
    final first = await store.save(
      name: 'Home A',
      tasks: [_task('a')],
      id: 'shared',
    );
    expect(first, isNotNull);
    final other = AgentGraphTemplateStore(prefs, 'home-b');
    expect(other.list(), isEmpty);
    final second = await other.save(
      name: 'Home B',
      tasks: [_task('x')],
      id: 'shared',
    );
    expect(second, isNotNull);
    expect(store.list().single.name, 'Home A');
    expect(other.list().single.name, 'Home B');
    expect(prefs.getKeys(), hasLength(2));
    expect(
      prefs.getKeys().every(
        (key) =>
            key.startsWith(_prefix('home-a')) ||
            key.startsWith(_prefix('home-b')),
      ),
      isTrue,
    );
  });

  test('corrupt rows are ignored but never deleted', () async {
    final good = await store.save(name: 'Good', tasks: [_task('a')]);
    expect(good, isNotNull);
    final prefix = _prefix('home-a');
    await prefs.setString('${prefix}bad-json', '{not json');
    await prefs.setString(
      '${prefix}bad-shape',
      jsonEncode({'id': 'x', 'name': '', 'tasks': []}),
    );
    await prefs.setString(
      '${prefix}bad-cycle',
      jsonEncode({
        'id': 'cycle',
        'name': 'Cycle',
        'tasks': [
          {
            'id': 'a',
            'title': 'A',
            'prompt': 'P',
            'dependsOn': ['b'],
          },
          {
            'id': 'b',
            'title': 'B',
            'prompt': 'P',
            'dependsOn': ['a'],
          },
        ],
      }),
    );
    await prefs.setInt('${prefix}not-string', 7);
    await prefs.setString('other.key', 'ignored');

    final listed = AgentGraphTemplateStore(prefs, 'home-a').list();
    expect(listed.map((t) => t.id), [good!.id]);
    expect(prefs.containsKey('${prefix}bad-json'), isTrue);
    expect(prefs.containsKey('${prefix}bad-shape'), isTrue);
    expect(prefs.containsKey('${prefix}bad-cycle'), isTrue);
    expect(prefs.containsKey('${prefix}not-string'), isTrue);
  });

  test('save validates name, task count, text and dependencies', () async {
    expect(await store.save(name: '   ', tasks: [_task('a')]), isNull);
    expect(await store.save(name: 'a' * 81, tasks: [_task('a')]), isNull);
    expect(
      await store.save(name: 'a' * 80, tasks: [_task('a')], id: 'name80'),
      isNotNull,
    );
    expect(await store.save(name: 'Empty', tasks: []), isNull);
    final tooMany = [for (var i = 0; i < 51; i++) _task('t$i')];
    expect(await store.save(name: 'Too many', tasks: tooMany), isNull);
    expect(
      await store.save(
        name: 'Empty title',
        tasks: [_task('a', title: ' ')],
      ),
      isNull,
    );
    expect(
      await store.save(
        name: 'Long title',
        tasks: [_task('a', title: 'x' * 121)],
      ),
      isNull,
    );
    expect(
      await store.save(
        name: 'Empty prompt',
        tasks: [_task('a', prompt: ' ')],
      ),
      isNull,
    );
    expect(
      await store.save(
        name: 'Long prompt',
        tasks: [_task('a', prompt: 'x' * 8001)],
      ),
      isNull,
    );
    expect(
      await store.save(
        name: 'Max text',
        tasks: [_task('a', title: 'x' * 120, prompt: 'y' * 8000)],
        id: 'max',
      ),
      isNotNull,
    );
    expect(
      await store.save(
        name: 'Missing dep',
        tasks: [
          _task('a', deps: ['nope']),
        ],
      ),
      isNull,
    );
    expect(
      await store.save(name: 'Duplicate ids', tasks: [_task('a'), _task('a')]),
      isNull,
    );
    expect(
      await store.save(
        name: 'Duplicate dep',
        tasks: [
          _task('a'),
          _task('b', deps: ['a', 'a']),
        ],
      ),
      isNull,
    );
    expect(
      await store.save(
        name: 'Self dep',
        tasks: [
          _task('a', deps: ['a']),
        ],
      ),
      isNull,
    );
    expect(
      await store.save(
        name: 'Cycle',
        tasks: [
          _task('a', deps: ['b']),
          _task('b', deps: ['a']),
        ],
      ),
      isNull,
    );
    final fifty = [for (var i = 0; i < 50; i++) _task('f$i')];
    expect(
      await store.save(name: 'Fifty', tasks: fifty, id: 'fifty'),
      isNotNull,
    );
    expect(
      AgentGraphTemplateStore(prefs, 'home-a').list().map((t) => t.name),
      containsAll(['a' * 80, 'Max text', 'Fifty']),
    );
  });

  test(
    'save caps templates at 20 and replacing an existing id does not grow',
    () async {
      for (var i = 0; i < 20; i++) {
        expect(
          await store.save(name: 'Plan $i', tasks: [_task('a')], id: 'p$i'),
          isNotNull,
        );
      }
      expect(store.list(), hasLength(20));
      expect(
        await store.save(name: 'Extra', tasks: [_task('a')], id: 'p20'),
        isNull,
      );
      expect(
        await store.save(name: 'Generated extra', tasks: [_task('a')]),
        isNull,
      );
      final replaced = await store.save(
        name: 'Plan 0 updated',
        tasks: [_task('a')],
        id: 'p0',
      );
      expect(replaced, isNotNull);
      final listed = store.list();
      expect(listed, hasLength(20));
      expect(listed.first.id, 'p0');
      expect(listed.first.name, 'Plan 0 updated');
    },
  );

  test('deleteTemplate removes persisted rows and honors active', () async {
    final saved = await store.save(name: 'Delete me', tasks: [_task('a')]);
    expect(saved, isNotNull);
    expect(await store.deleteTemplate(''), isFalse);
    expect(await store.deleteTemplate('missing'), isFalse);
    var active = false;
    expect(
      await store.deleteTemplate(saved!.id, active: () => active),
      isFalse,
    );
    expect(store.list(), hasLength(1));
    active = true;
    expect(await store.deleteTemplate(saved.id, active: () => active), isTrue);
    expect(store.list(), isEmpty);
    expect(prefs.getKeys(), isEmpty);
    expect(await store.deleteTemplate(saved.id), isFalse);
  });

  test('save skips writes when active turns false', () async {
    var active = false;
    expect(
      await store.save(name: 'Skip', tasks: [_task('a')], active: () => active),
      isNull,
    );
    expect(store.list(), isEmpty);
    active = true;
    final saved = await store.save(
      name: 'Keep',
      tasks: [_task('a')],
      active: () => active,
    );
    expect(saved, isNotNull);
    expect(store.list(), hasLength(1));
  });

  test(
    'failed persistence returns null and preserves the previous list',
    () async {
      final saved = await store.save(
        name: 'Keep',
        tasks: [_task('a')],
        id: 'keep',
      );
      expect(saved, isNotNull);
      final values = <String, Object>{
        for (final key in prefs.getKeys()) key: prefs.get(key)!,
      };
      final failingStore = AgentGraphTemplateStore(
        _FailingPrefs(values),
        'home-a',
      );
      expect(failingStore.list().single.name, 'Keep');
      expect(
        await failingStore.save(
          name: 'Overwrite',
          tasks: [_task('a')],
          id: 'keep',
        ),
        isNull,
      );
      expect(failingStore.list().single.name, 'Keep');
      expect(
        await failingStore.save(name: 'New', tasks: [_task('a')], id: 'new'),
        isNull,
      );
      expect(failingStore.list(), hasLength(1));
      expect(
        values.keys.where(
          (key) => key.endsWith(base64Url.encode(utf8.encode('new'))),
        ),
        isEmpty,
      );
    },
  );

  test('concurrent saves are serialized, unique and capped', () async {
    final results = await Future.wait([
      for (var i = 0; i < 30; i++)
        store.save(name: 'Concurrent $i', tasks: [_task('a')]),
    ]);
    final saved = [
      for (final result in results)
        if (result != null) result,
    ];
    expect(saved, hasLength(20));
    expect(saved.map((t) => t.id).toSet(), hasLength(20));
    final listed = store.list();
    expect(listed, hasLength(20));
    expect(listed.map((t) => t.name).toSet(), hasLength(20));
  });

  test('apply requires a stopped graph without workspace mutation', () async {
    const template = AgentGraphTemplate(
      id: 'p',
      name: 'P',
      tasks: [AgentGraphTemplateTask(id: 'a', title: 'A', prompt: 'PA')],
    );
    final running = _graph();
    await running.start();
    expect(running.stopped, isFalse);
    expect(applyAgentGraphTemplate(running, template), isFalse);
    expect(running.tasks, isEmpty);

    final mutating = _graph();
    final existing = mutating.add(title: 'Existing', prompt: 'P');
    expect(existing, isNotNull);
    mutating.task(existing!)!.creatingWorkspace = true;
    expect(mutating.workspaceMutation, isTrue);
    expect(applyAgentGraphTemplate(mutating, template), isFalse);
    expect(mutating.tasks, hasLength(1));
  });

  test('apply topologically remaps ids and reapply keeps edges distinct', () {
    final graph = _graph();
    final existing = graph.add(title: 'Existing', prompt: 'Keep me');
    expect(existing, 't1');
    const template = AgentGraphTemplate(
      id: 'plan',
      name: 'Plan',
      tasks: [
        AgentGraphTemplateTask(
          id: 't2',
          title: 'Ship',
          prompt: 'Ship it',
          dependsOn: ['t1'],
          includeSummaries: true,
          requireApproval: true,
        ),
        AgentGraphTemplateTask(id: 't1', title: 'Build', prompt: 'Build it'),
      ],
    );
    expect(applyAgentGraphTemplate(graph, template), isTrue);
    expect(graph.stopped, isTrue);
    expect(graph.tasks, hasLength(3));
    final build = graph.tasks.firstWhere((t) => t.title == 'Build');
    final ship = graph.tasks.firstWhere((t) => t.title == 'Ship');
    expect(build.id, isNot('t1'));
    expect(ship.id, isNot('t2'));
    expect(ship.dependsOn, [build.id]);
    expect(ship.includeSummaries, isTrue);
    expect(ship.requireApproval, isTrue);
    expect(graph.task('t1')!.title, 'Existing');
    expect(graph.task('t1')!.dependsOn, isEmpty);

    expect(applyAgentGraphTemplate(graph, template), isTrue);
    expect(graph.tasks, hasLength(5));
    expect(graph.stopped, isTrue);
    final builds = graph.tasks.where((t) => t.title == 'Build').toList();
    final ships = graph.tasks.where((t) => t.title == 'Ship').toList();
    expect(builds, hasLength(2));
    expect(ships, hasLength(2));
    expect(ships[0].dependsOn, [builds[0].id]);
    expect(ships[1].dependsOn, [builds[1].id]);
    expect(ships[1].dependsOn.toSet(), hasLength(1));
    expect(ships[1].dependsOn.contains('t1'), isFalse);
  });

  test('apply refuses to exceed 50 total tasks and leaves graph untouched', () {
    final graph = _graph();
    for (var i = 0; i < 49; i++) {
      expect(graph.add(title: 'E$i', prompt: 'P'), isNotNull);
    }
    const two = AgentGraphTemplate(
      id: 'two',
      name: 'Two',
      tasks: [
        AgentGraphTemplateTask(id: 'a', title: 'A', prompt: 'PA'),
        AgentGraphTemplateTask(
          id: 'b',
          title: 'B',
          prompt: 'PB',
          dependsOn: ['a'],
        ),
      ],
    );
    expect(applyAgentGraphTemplate(graph, two), isFalse);
    expect(graph.tasks, hasLength(49));
    const one = AgentGraphTemplate(
      id: 'one',
      name: 'One',
      tasks: [AgentGraphTemplateTask(id: 'a', title: 'A', prompt: 'PA')],
    );
    expect(applyAgentGraphTemplate(graph, one), isTrue);
    expect(graph.tasks, hasLength(50));
    expect(applyAgentGraphTemplate(graph, one), isFalse);
  });

  test('apply rejects cyclic or dangling templates without adding tasks', () {
    final graph = _graph();
    const cyclic = AgentGraphTemplate(
      id: 'c',
      name: 'C',
      tasks: [
        AgentGraphTemplateTask(
          id: 'a',
          title: 'A',
          prompt: 'PA',
          dependsOn: ['b'],
        ),
        AgentGraphTemplateTask(
          id: 'b',
          title: 'B',
          prompt: 'PB',
          dependsOn: ['a'],
        ),
      ],
    );
    expect(applyAgentGraphTemplate(graph, cyclic), isFalse);
    const dangling = AgentGraphTemplate(
      id: 'd',
      name: 'D',
      tasks: [
        AgentGraphTemplateTask(
          id: 'a',
          title: 'A',
          prompt: 'PA',
          dependsOn: ['missing'],
        ),
      ],
    );
    expect(applyAgentGraphTemplate(graph, dangling), isFalse);
    expect(graph.tasks, isEmpty);
  });

  test('apply rolls back added tasks in reverse order on failure', () {
    final graph = _FailingGraph(failAt: 4);
    addTearDown(graph.dispose);
    expect(graph.add(title: 'Existing', prompt: 'Keep'), 't1');
    const template = AgentGraphTemplate(
      id: 't',
      name: 'T',
      tasks: [
        AgentGraphTemplateTask(id: 'a', title: 'A', prompt: 'PA'),
        AgentGraphTemplateTask(
          id: 'b',
          title: 'B',
          prompt: 'PB',
          dependsOn: ['a'],
        ),
        AgentGraphTemplateTask(
          id: 'c',
          title: 'C',
          prompt: 'PC',
          dependsOn: ['b'],
        ),
      ],
    );
    expect(applyAgentGraphTemplate(graph, template), isFalse);
    expect(graph.tasks.map((t) => t.id), ['t1']);
    expect(graph.task('t1')!.title, 'Existing');
    expect(graph.removed, ['t3', 't2']);
    expect(graph.stopped, isTrue);
  });
}
