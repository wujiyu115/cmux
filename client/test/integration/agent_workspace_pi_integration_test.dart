@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_workspace.dart';
import 'package:teampilot/services/chat/chat_transcript_session.dart';
import 'package:teampilot/services/chat/local_agent_workspaces.dart';
import 'package:teampilot/services/chat/pi_rpc_chat.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/cli/cli_tool_locator.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/pairing/pairing_graph.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_shell_connector.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';
import 'package:teampilot/services/workbench/workbench_shell_launcher.dart';
import 'support/pi_rpc_local_provider.dart';

class _Launcher extends Mock implements WorkbenchShellLauncher {}

class _Connector extends Mock implements WorkspaceShellConnector {}

class _Sessions extends Mock implements AgentCliSessionService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'isolated task launches Pi inside its own checkout and publishes a filtered snapshot',
    () async {
      final path = await const CliToolLocator(
        'pi',
      ).locate(includeShellFallback: false);
      if (path == null) {
        markTestSkipped('pi not on PATH');
        return;
      }
      final provider = await PiRpcLocalProvider.start(
        CliToolLocator.resolveSpawnExecutable(path),
      );
      provider.firstDeltaSeen.complete();
      addTearDown(provider.dispose);
      final repo = provider.workDir.path;
      Future<void> git(String dir, List<String> args) async {
        final result = await Process.run('git', [
          '-c',
          'core.hooksPath=${provider.homeDir.path}/no-hooks',
          '-c',
          'commit.gpgsign=false',
          '-c',
          'user.name=Probe',
          '-c',
          'user.email=test@example.invalid',
          ...args,
        ], workingDirectory: dir);
        expect(result.exitCode, 0, reason: result.stderr.toString());
      }

      await git(repo, ['init', '-q', '-b', 'main']);
      await git(repo, ['commit', '--allow-empty', '-qm', 'base']);
      final registry = WorkspaceTerminalRegistry();
      final transcripts = registry.chatTranscripts;
      final group = registry.groupFor('unit');
      final launcher = _Launcher();
      final connector = _Connector();
      const spec = WorkspaceTerminalLocalSpec('shell');
      when(
        () => connector.runtimeTargetFor(spec),
      ).thenReturn(RuntimeTarget.local());
      Process? child;
      addTearDown(() async {
        registry.disposeAll();
        transcripts.dispose();
        await child?.exitCode.timeout(const Duration(seconds: 8));
      });
      WorkspaceTerminalEntry register(String dir, PiRpcChat chat) {
        final entry = group.addEntry(
          cwd: dir,
          spec: spec,
          session: TerminalSession(
            executable: 'shell',
            validateLaunch: false,
            parseExecutable: false,
          ),
          select: true,
          mode: PaneMode.chat,
          chatAgentCommand: NativeChatCommand.pi.setting,
        );
        transcripts.register(
          entry.id,
          ChatTranscriptSession(
            paneId: entry.id,
            resolveContext: (_) async => throw StateError('unused'),
            target: RuntimeTarget.local,
            directory: () => dir,
            startedAt: DateTime.now(),
            rpc: chat,
          ),
        );
        return entry;
      }

      final source = register(
        repo,
        PiRpcChat(
          target: RuntimeTarget.local(),
          directory: repo,
          spawn: (_, _) async => throw StateError('must not start the source'),
        ),
      );
      late PiRpcChat worker;
      String? launched;
      // Substitute only the UI shell handoff. The app's graph, local workspace
      // service, Git commands, CLI process, transcript and pairing view are real.
      when(
        () => launcher.openAndSelect(
          workspaceId: 'unit',
          tabScopeId: 'unit',
          cwd: any(named: 'cwd'),
          spec: spec,
          launch: 'pi',
          profile: null,
          followWorkspace: false,
          mounted: any(named: 'mounted'),
        ),
      ).thenAnswer((invocation) async {
        final dir = invocation.namedArguments[#cwd] as String;
        worker = PiRpcChat(
          target: RuntimeTarget.local(),
          directory: dir,
          spawn: (_, cwd) async {
            launched = cwd;
            return child = await provider.spawn(cwd);
          },
        );
        final entry = register(dir, worker);
        await worker.start();
        return entry;
      });
      transcripts.tasks.workspaceOps = LocalAgentWorkspaces(
        registry: registry,
        launcher: launcher,
        connector: connector,
        sessions: _Sessions(),
        nativeRoot: p.join(provider.homeDir.path, 'app data'),
      );
      final graph = transcripts.tasks.graphFor('unit');
      final id = graph.add(
        title: 'test',
        prompt: 'probe',
        workerId: source.id,
      )!;
      expect(await graph.isolate(id), isTrue);
      final task = graph.task(id)!;
      final checkout = task.workspace!;
      expect(launched, checkout.directory);
      expect(task.workerId, isNot(source.id));
      expect(group.entries, hasLength(2));
      expect(transcripts[source.id], isNotNull);
      expect(p.isWithin(provider.homeDir.path, checkout.directory), isTrue);
      Future<void> waitFor(bool Function() condition) async {
        final watch = Stopwatch()..start();
        while (!condition()) {
          if (watch.elapsed > const Duration(seconds: 30)) {
            fail('Timeout with status ${task.status}');
          }
          await Future<void>.delayed(const Duration(milliseconds: 30));
        }
      }

      await graph.start();
      await waitFor(() => worker.transcript.value.controls?.dialog != null);
      final dialog = worker.transcript.value.controls!.dialog!;
      expect(dialog['message'], 'Allow probe?');
      // Deterministic test fixture, no real model writes or credentials.
      await File(
        p.join(checkout.directory, 'review me.txt'),
      ).writeAsString('test');
      await File(
        p.join(checkout.directory, '.env'),
      ).writeAsString('placeholder');
      expect(
        worker.act('answer', 'true', requestId: dialog['id'] as String),
        isTrue,
      );
      await waitFor(() => task.settled && !task.workspaceBusy);
      expect(task.status, AgentNodeStatus.completed);
      expect(task.attempts.single.worktree, checkout.directory);
      expect(task.report!.pending, containsAll(['review me.txt', '.env']));
      expect(await File(p.join(repo, 'review me.txt')).exists(), isFalse);
      final state = pairingGraphCall(group, transcripts, {'op': 'state'});
      final preview = (state['tasks'] as List).single['workspace'] as Map;
      expect(preview['pending'], ['review me.txt']);
      expect(preview.toString(), isNot(contains(repo)));
      expect(preview['merge'], AgentMergeState.unchanged.name);
      graph.pause();
      expect(graph.canMerge(id), isFalse);
      expect(provider.requests, hasLength(2));
    },
  );
}
