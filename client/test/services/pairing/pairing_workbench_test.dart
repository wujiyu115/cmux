import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/services/chat/agent_graph_template_store.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_transcript_session.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/chat/workspace_chat_transcript.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/io/local_filesystem.dart';
import 'package:teampilot/services/pairing/pairing_workbench.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_shell_connector.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';
import 'package:teampilot/services/workbench/workbench_shell_launcher.dart';

class _Connector extends Mock implements WorkspaceShellConnector {}

class _Launcher extends Mock implements WorkbenchShellLauncher {}

class _Agent extends Mock implements RpcChat {}

void main() {
  late WorkspaceTerminalRegistry registry;
  late PairingWorkbench workbench;
  final target = RuntimeTarget.local();
  const spec = WorkspaceTerminalLocalSpec('shell');
  late Directory temp;
  late _Launcher launcher;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('tp-panel');
    registry = WorkspaceTerminalRegistry();
    final connector = _Connector();
    launcher = _Launcher();
    when(() => connector.runtimeTargetFor(spec)).thenReturn(target);
    workbench = PairingWorkbench(
      registry: registry,
      connector: connector,
      launcher: launcher,
      sessions: AgentCliSessionService(
        resolveContext: (_) async => RuntimeContext(
          target: target,
          filesystem: LocalFilesystem(),
          home: temp.path,
          cwd: temp.path,
          appDataRoot: temp.path,
          paths: AppPaths(temp.path),
        ),
      ),
    );
  });
  tearDown(() async {
    registry.disposeAll();
    await temp.delete(recursive: true);
  });
  WorkspaceTerminalEntry pane(String workspace) => registry
      .groupFor(workspace)
      .addEntry(
        cwd: temp.path,
        spec: spec,
        session: TerminalSession(
          executable: 'shell',
          validateLaunch: false,
          parseExecutable: false,
        ),
        select: true,
        mode: PaneMode.chat,
        chatAgentCommand: NativeChatCommand.codex.setting,
      );
  test(
    'phone and desktop switch just the subscribed PTY and reuse its reader',
    () async {
      final group = registry.groupFor('one');
      final session = TerminalSession(
        executable: 'shell',
        validateLaunch: false,
        parseExecutable: false,
      );
      final shell = group.addEntry(
        cwd: temp.path,
        spec: spec,
        session: session,
        select: true,
      );
      shell.commandTracker!.observeUserInput('pi');
      final other = pane('one');
      var changes = 0;
      group.addListener(() => changes++);
      Future<Map<String, Object?>> view(String mode, {bool active = true}) =>
          workbench.call(shell.id, 'view', {'mode': mode}, () => active);
      expect(await view('chat'), {'mode': 'chat'});
      await view('chat');
      expect(changes, 1);
      expect(shell.startsAgent, isFalse);
      final registryChat = registry.chatTranscripts;
      final reader = registryChat.forChatPane(
        shell,
        sessions: workbench.sessions,
        targetFor: (_) => target,
      );
      expect(reader.rpc, isNull);
      group.setPaneView(shell.id, PaneMode.terminal);
      expect(
        await registryChat.perform(shell, 'send', 'never type into the shell'),
        isFalse,
      );
      await expectLater(view('chat', active: false), throwsStateError);
      expect(shell.view, PaneMode.terminal);
      await view('chat');
      expect(registryChat[shell.id], same(reader));
      await view('terminal');
      shell.commandTracker!.observeUserInput('codex');
      await view('chat');
      expect(registryChat[shell.id], isNull);
      shell.commandTracker!.flush();
      registryChat.forChatPane(
        shell,
        sessions: workbench.sessions,
        targetFor: (_) => target,
      );
      await view('terminal');
      await view('chat');
      expect(
        registryChat[shell.id],
        isNull,
        reason: 'unknown command cannot confirm reader identity',
      );
      expect(other.view, PaneMode.chat);
      expect(group.activeEntry, same(other));
      expect(shell.session, same(session));
      verifyZeroInteractions(launcher);
    },
  );

  test(
    'template actions bind to the subscribed workspace and ignore injected definitions',
    () async {
      SharedPreferences.setMockInitialValues({});
      final templates = AgentGraphTemplateStore(
        await SharedPreferences.getInstance(),
        'local',
      );
      final board = registry.chatTranscripts.tasks..templateStore = templates;
      final a = pane('one');
      final b = pane('two');
      board.graphFor('one').add(title: 'Current', prompt: 'original');
      final state = await workbench.call(a.id, 'graph', {}, () => true);
      expect(state['templateVersion'], 1);
      final args = {
        'op': 'save',
        'ticket': state['templateTicket'],
        'name': 'Plan',
        'workspaceId': 'two',
        'tasks': [
          {'prompt': 'injected'},
        ],
        'workerId': b.id,
      };
      await expectLater(
        workbench.call(a.id, 'graphTemplates', args, () => false),
        throwsStateError,
      );
      expect(templates.forWorkspace('one').list(), isEmpty);
      expect(
        (await workbench.call(a.id, 'graphTemplates', args, () => true))['ok'],
        isTrue,
      );
      expect(
        templates.forWorkspace('one').list().single.tasks.single.prompt,
        'original',
      );
      expect(templates.forWorkspace('two').list(), isEmpty);
      expect(templates.list(), isEmpty);
      final result = await workbench.call(b.id, 'graphTemplates', {
        'op': 'list',
        'workspaceId': 'one',
      }, () => true);
      expect(result['items'], isEmpty);
      verifyZeroInteractions(launcher);
    },
  );

  test(
    'graph assignment previews for one owner and applies bindings without dispatch',
    () async {
      final entry = pane('one');
      final agent = _Agent();
      when(() => agent.transcript).thenReturn(
        ValueNotifier(
          const ChatTranscriptSnapshot(controls: ChatControls(ready: true)),
        ),
      );
      registry.chatTranscripts.register(
        entry.id,
        ChatTranscriptSession(
          paneId: entry.id,
          resolveContext: workbench.sessions.resolveContextFor,
          target: () => target,
          directory: () => temp.path,
          startedAt: DateTime.now(),
          rpc: agent,
        ),
      );
      final graph = registry.chatTranscripts.tasks.graphFor('one');
      final task = graph.add(title: 'Plan', prompt: 'work')!;
      bool firstOwner() => true;

      final preview = await workbench.call(entry.id, 'graphAssignment', {
        'op': 'preview',
        'panes': [entry.id],
        'workerId': 'injected',
      }, firstOwner);
      expect(preview['ok'], isTrue);
      final ticket = preview['ticket'] as String;
      expect((preview['entries'] as List).single, {
        'task': task,
        'pane': entry.id,
        'title': 'Plan',
        'label': '',
      });
      expect(graph.revision, 1);
      final rejected = await workbench.call(entry.id, 'graphAssignment', {
        'op': 'apply',
        'ticket': ticket,
      }, () => true);
      expect(rejected['ok'], isFalse);
      expect(graph.task(task)!.workerId, isNull);
      final applied = await workbench.call(entry.id, 'graphAssignment', {
        'op': 'apply',
        'ticket': ticket,
      }, firstOwner);
      expect(applied['ok'], isTrue);
      expect(graph.task(task)!.workerId, entry.id);
      expect(graph.stopped, isTrue);
      expect(graph.running, isFalse);
      expect(
        (await workbench.call(entry.id, 'graphAssignment', {
          'op': 'apply',
          'ticket': ticket,
        }, firstOwner))['ok'],
        isFalse,
      );
      verifyNever(() => agent.act(any(), any()));
      verifyZeroInteractions(launcher);
    },
  );

  test(
    'agent options only expose chat panes in the same workspace and directory',
    () async {
      final source = pane('ws');
      final sibling = pane('ws');
      final different = pane('ws')..cwd = '${temp.path}/other';
      final hidden = pane('ws');
      final group = registry.groupFor('ws');
      group.setPaneView(hidden.id, PaneMode.terminal);
      for (final entry in [
        source,
        sibling,
        different,
        hidden,
        pane('another'),
      ]) {
        final agent = _Agent();
        when(() => agent.transcript).thenReturn(
          ValueNotifier(
            const ChatTranscriptSnapshot(
              family: 'codex',
              controls: ChatControls(ready: true, model: 'test'),
            ),
          ),
        );
        registry.chatTranscripts.register(
          entry.id,
          ChatTranscriptSession(
            paneId: entry.id,
            resolveContext: workbench.sessions.resolveContextFor,
            target: () => target,
            directory: () => entry.cwd,
            startedAt: entry.startedAt,
            rpc: agent,
          ),
        );
      }
      final options = await workbench.call(
        source.id,
        'agentOptions',
        {},
        () => true,
      );
      expect((options['open'] as List).single, containsPair('model', 'test'));
      expect((options['open'] as List).single, isNot(contains('reply')));
      expect(options['launch'], contains('pi'));
      expect(options['launch'], isNot(contains('terminal')));
      await expectLater(
        workbench.call(source.id, 'agentOptions', {}, () => false),
        throwsStateError,
      );
      verifyZeroInteractions(launcher);
    },
  );

  test(
    'only subscribed workspace agents receive jobs and stale job controls are rejected',
    () async {
      final a = pane('one');
      final b = pane('two');
      final agent = _Agent();
      when(() => agent.transcript).thenReturn(
        ValueNotifier(
          const ChatTranscriptSnapshot(
            family: 'codex',
            controls: ChatControls(ready: true),
          ),
        ),
      );
      when(() => agent.act('send', 'go')).thenReturn(true);
      registry.chatTranscripts.register(
        a.id,
        ChatTranscriptSession(
          paneId: a.id,
          resolveContext: workbench.sessions.resolveContextFor,
          target: () => target,
          directory: () => temp.path,
          startedAt: DateTime.now(),
          rpc: agent,
        ),
      );
      Future<Map<String, Object?>> call(
        String action,
        Map<String, Object?> args,
      ) => workbench.call(a.id, action, args, () => true);
      await expectLater(
        call('dispatch', {
          'ids': [a.id, b.id],
          'prompt': 'go',
        }),
        throwsFormatException,
      );
      verifyNever(() => agent.act('send', 'go'));
      expect(
        (await call('dispatch', {
          'ids': [a.id],
          'prompt': 'go',
        }))['sent'],
        [a.id],
      );
      expect(
        (await call('schedule', {
          'ids': [a.id],
          'prompt': 'go',
          'minutes': 2,
        }))['sent'],
        [a.id],
      );
      final row = ((await call('board', {}))['items'] as List).single as Map;
      final anchor = row['job']['anchor'];
      await expectLater(
        call('job', {'id': a.id, 'anchor': -1, 'remove': true}),
        throwsFormatException,
      );
      await call('job', {'id': a.id, 'anchor': anchor, 'paused': true});
      expect(registry.chatTranscripts.tasks.scheduleFor(a.id)!.paused, isTrue);
      await call('job', {'id': a.id, 'anchor': anchor, 'remove': true});
      expect(registry.chatTranscripts.tasks.scheduleFor(a.id), isNull);
      await call('view', {'mode': 'terminal'});
      await call('view', {'mode': 'terminal'});
      expect(a.view, PaneMode.terminal);
      expect(a.mode, PaneMode.chat);
      expect(registry.chatTranscripts[a.id]!.rpc, same(agent));
      await call('rename', {'name': 'Build'});
      expect(registry.groupFor('one').paneAttribution(a.id), contains('Build'));
      await expectLater(
        workbench.call(a.id, 'rename', {'name': 'stale'}, () => false),
        throwsStateError,
      );
      await expectLater(
        call('launch', {'launch': 'unknown cli'}),
        throwsFormatException,
      );
      final next = pane('one');
      for (final id in ['codex', 'cli:codex', 'terminal']) {
        when(
          () => launcher.openAndSelect(
            workspaceId: 'one',
            tabScopeId: 'one',
            cwd: temp.path,
            spec: spec,
            followWorkspace: false,
            launch: id,
          ),
        ).thenAnswer((_) async => next);
        expect(
          (await call('launch', {'launch': id}))['catalogId'],
          'ws:${next.id}',
        );
      }
    },
  );

  test(
    'stage, unstage and validate one literal file in a temporary Git repository',
    () async {
      Future<String> git(List<String> args) async {
        final result = await Process.run(
          'git',
          args,
          workingDirectory: temp.path,
        );
        expect(result.exitCode, 0, reason: '${result.stderr}');
        return result.stdout as String;
      }

      await git(['init', '-q']);
      await git([
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.invalid',
        '-c',
        'commit.gpgsign=false',
        'commit',
        '--allow-empty',
        '-m',
        'initial',
      ]);
      for (final path in ['file[1].txt', 'file1.txt']) {
        await File('${temp.path}/$path').writeAsString('sample');
      }
      final a = pane('one');
      Future<Map<String, Object?>> call(String action, String path) =>
          workbench.call(a.id, action, {'path': path}, () => true);
      expect((await call('git', ''))['items'], hasLength(2));
      await expectLater(call('stage', 'other.txt'), throwsFormatException);
      await call('stage', 'file[1].txt');
      expect(
        (await git(['diff', '--cached', '--name-only'])).trim(),
        'file[1].txt',
      );
      await call('unstage', 'file[1].txt');
      expect(await git(['diff', '--cached', '--name-only']), isEmpty);
    },
    tags: ['integration'],
  );
}
