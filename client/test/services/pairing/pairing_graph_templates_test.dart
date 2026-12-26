import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/services/chat/agent_graph_template_store.dart';
import 'package:teampilot/services/pairing/pairing_graph.dart';
import 'package:teampilot/services/pairing/pairing_graph_templates.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';

void main() {
  late SharedPreferences prefs;
  late WorkspaceTerminalRegistry registry;
  late AgentGraphTemplateStore root;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    registry = WorkspaceTerminalRegistry();
    root = AgentGraphTemplateStore(prefs, 'local');
    registry.chatTranscripts.tasks.templateStore = root;
  });
  tearDown(() => registry.disposeAll());

  Map<String, Object?> state([String workspace = 'a']) => pairingGraphCall(
    registry.groupFor(workspace),
    registry.chatTranscripts,
    const {'op': 'state'},
  );
  Future<Map<String, Object?>> call(
    String op, {
    String workspace = 'a',
    String? id,
    String? ticket,
    String? name,
    bool Function()? active,
  }) => pairingGraphTemplates(registry.chatTranscripts.tasks, workspace, {
    'op': op,
    if (id != null) 'id': id,
    if (ticket != null) 'ticket': ticket,
    if (name != null) 'name': name,
  }, active ?? () => true);
  String token([String workspace = 'a']) =>
      state(workspace)['templateTicket']! as String;

  test(
    'shared libraries are opt-in and scoped by home and workspace',
    () async {
      final graph = registry.chatTranscripts.tasks.graphFor('a');
      graph.add(title: 'Private task', prompt: 'do not put on list');
      final private = await root.save(name: 'private', tasks: graph.tasks);
      final shared = root.forWorkspace('a');
      expect(root.forWorkspace('a'), same(shared));
      final ticket = token();
      expect((await call('list'))['items'], isEmpty);
      expect(
        (await call('apply', id: private!.id, ticket: ticket))['ok'],
        isFalse,
      );
      expect(
        (await call('delete', id: private.id, ticket: ticket))['ok'],
        isFalse,
      );
      expect(
        (await call('save', name: 'Visible', ticket: ticket))['ok'],
        isTrue,
      );
      final item = shared.list().single;
      expect(shared.revision.value, 1);
      expect(token(), isNot(ticket));
      final listing = await call('list');
      expect(listing['templateTicket'], token());
      expect(listing['items'], [
        {'id': item.id, 'name': 'Visible', 'count': 1},
      ]);
      expect(jsonEncode(listing), isNot(contains('Private task')));
      expect(jsonEncode(listing), isNot(contains('do not put on list')));
      expect(
        AgentGraphTemplateStore(prefs, 'other').forWorkspace('a').list(),
        isEmpty,
      );
      expect(
        AgentGraphTemplateStore(
          prefs,
          'local',
        ).forWorkspace('a').list().single.name,
        'Visible',
      );
      expect((await call('list', workspace: 'b'))['items'], isEmpty);
      expect(
        (await call(
          'apply',
          workspace: 'b',
          id: item.id,
          ticket: token(),
        ))['ok'],
        isFalse,
      );
      expect(
        (await call(
          'delete',
          workspace: 'b',
          id: item.id,
          ticket: token('b'),
        ))['ok'],
        isFalse,
      );
      expect(shared.list(), hasLength(1));
      expect(
        (await call('delete', id: item.id, ticket: token()))['ok'],
        isTrue,
      );
      expect(shared.revision.value, 2);
      expect(root.list().single.id, private.id);
      expect(shared.list(), isEmpty);
    },
  );

  test(
    'apply remaps dependencies, keeps approval requirements, never starts or restores workers',
    () async {
      final board = registry.chatTranscripts.tasks;
      final graph = board.graphFor('a');
      final parent = graph.add(title: 'Plan', prompt: 'Plan', workerId: 'p1')!;
      graph.add(
        title: 'Review',
        prompt: 'Review',
        workerId: 'p2',
        dependsOn: [parent],
        includeSummaries: true,
        requireApproval: true,
      );
      expect((await call('save', ticket: token(), name: 'Pair'))['ok'], isTrue);
      final id = root.forWorkspace('a').list().single.id;
      final before = token();
      expect((await call('apply', ticket: before, id: id))['ok'], isTrue);
      expect((await call('apply', ticket: before, id: id))['ok'], isFalse);
      expect(graph.stopped, isTrue);
      expect(graph.tasks, hasLength(4));
      final newParent = graph.tasks[2];
      final newChild = graph.tasks[3];
      expect(newParent.id, isNot(parent));
      expect(newChild.dependsOn, [newParent.id]);
      expect(newChild.includeSummaries, isTrue);
      expect(newChild.requireApproval, isTrue);
      for (final task in [newParent, newChild]) {
        expect(task.workerId, isNull);
        expect(task.approved, isFalse);
        expect(task.workspace, isNull);
        expect(task.attempts, isEmpty);
      }
      await graph.start();
      expect((await call('apply', ticket: token(), id: id))['ok'], isFalse);
      graph.pause();
      for (var i = 4; i < 49; i++) {
        graph.add(title: 'task$i', prompt: 'run');
      }
      expect((await call('apply', ticket: token(), id: id))['ok'], isFalse);
      expect(graph.tasks, hasLength(49));
    },
  );

  test(
    'a workspace template can populate an empty graph after restart',
    () async {
      final graph = registry.chatTranscripts.tasks.graphFor('a');
      graph.add(title: 'Task', prompt: 'work');
      final saved = await root
          .forWorkspace('a')
          .save(name: 'Saved', tasks: graph.tasks);
      final before = token();
      registry.disposeAll();
      registry = WorkspaceTerminalRegistry();
      final board = registry.chatTranscripts.tasks;
      board.templateStore = AgentGraphTemplateStore(prefs, 'local');
      expect(
        (await call('apply', ticket: before, id: saved!.id))['ok'],
        isFalse,
      );
      final current = token();
      expect(board.graphOf('a'), isNull);
      expect(
        (await call('apply', ticket: current, id: saved.id))['ok'],
        isTrue,
      );
      expect(board.graphOf('a')!.tasks.single.prompt, 'work');
      expect(board.graphOf('a')!.stopped, isTrue);
    },
  );

  test(
    'rejects stale graph, concurrent double save, inactive subscription and stale delete',
    () async {
      final graph = registry.chatTranscripts.tasks.graphFor('a');
      final old = token();
      graph.add(title: 'Task', prompt: 'work');
      expect((await call('save', ticket: old, name: 'old'))['ok'], isFalse);
      final current = token();
      for (final name in [' ', 'bad\nname', 'n' * 81]) {
        expect(
          (await call('save', ticket: current, name: name))['ok'],
          isFalse,
        );
      }
      expect(
        (await call(
          'save',
          ticket: current,
          name: 'blocked',
          active: () => false,
        ))['ok'],
        isFalse,
      );
      final result = await Future.wait([
        for (var i = 0; i < 2; i++) call('save', ticket: current, name: 'name'),
      ]);
      expect(result.where((r) => r['ok'] == true), hasLength(1));
      final scoped = root.forWorkspace('a');
      final saved = scoped.list().single;
      final outdated = token();
      await scoped.save(name: 'replaced', tasks: graph.tasks, id: saved.id);
      expect(
        (await call('delete', id: saved.id, ticket: outdated))['ok'],
        isFalse,
      );
      expect(scoped.list().single.name, 'replaced');
      var online = true;
      final deleting = call(
        'delete',
        ticket: token(),
        id: saved.id,
        active: () => online,
      );
      online = false;
      expect((await deleting)['ok'], isFalse);
      expect(scoped.list().single.name, 'replaced');
      expect(scoped.revision.value, 2);
    },
  );

  test('unavailable store offers no controls or fallback', () async {
    registry.chatTranscripts.tasks.templateStore = null;
    expect(state(), isNot(contains('templateVersion')));
    expect((await call('list'))['ok'], isFalse);
    expect(prefs.getKeys(), isEmpty);
  });
}
