@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/services/chat/agent_graph_assignment.dart';
import 'package:teampilot/services/chat/agent_graph_template_store.dart';
import 'package:teampilot/services/pairing/pairing_graph_templates.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/agent_graph.dart';
import 'package:teampilot/services/chat/agent_task_board.dart';
import 'package:teampilot/services/chat/agent_schedule_git.dart';
import 'package:teampilot/services/chat/pi_rpc_chat.dart';
import 'package:teampilot/services/cli/cli_tool_locator.dart';

import 'support/pi_rpc_local_provider.dart';

/// Only the test provider's ask_probe confirmation is answered. A second
/// worker is held at that confirmation until the first has completed.
void main() {
  test('two Pi worktrees gate an independent verification process', () async {
    final path = await const CliToolLocator(
      'pi',
    ).locate(includeShellFallback: false);
    if (path == null) {
      markTestSkipped('pi not on PATH');
      return;
    }
    final root = await Directory.systemTemp.createTemp('tp-graph-');
    addTearDown(() => root.delete(recursive: true));
    final repo = await Directory('${root.path}/repo').create();
    final hooks = await Directory('${root.path}/hooks').create();
    Future<void> git(List<String> args) async {
      final result = await Process.run(
        'git',
        [
          '-c',
          'core.hooksPath=${hooks.path}',
          '-c',
          'commit.gpgSign=false',
          '-c',
          'user.name=Probe',
          '-c',
          'user.email=probe@example.invalid',
          ...args,
        ],
        workingDirectory: repo.path,
        environment: {
          'GIT_CONFIG_NOSYSTEM': '1',
          'GIT_CONFIG_GLOBAL': '${root.path}/gitconfig',
        },
      );
      expect(result.exitCode, 0, reason: result.stderr.toString());
    }

    await git(['init', '-q']);
    await git(['commit', '--allow-empty', '-qm', 'seed']);
    final dirs = {
      'a': '${root.path}/a',
      'b': '${root.path}/b',
      'verify': repo.path,
    };
    for (final key in ['a', 'b']) {
      await git(['worktree', 'add', '--detach', '-q', dirs[key]!, 'HEAD']);
    }
    // A commit in the primary tree must not wake a schedule on a detached tree.
    final guard = AgentScheduleGit();
    final baseline = await guard.check(directory: repo.path, baseline: null);
    expect(baseline.verdict, AgentGitGuardVerdict.baseline);
    await git(['commit', '--allow-empty', '-qm', 'advance main tree']);
    final changed = await guard.check(
      directory: repo.path,
      baseline: baseline.head,
    );
    final untouched = await guard.check(
      directory: dirs['a']!,
      baseline: baseline.head,
    );
    expect(changed.verdict, AgentGitGuardVerdict.changed);
    expect(untouched.verdict, AgentGitGuardVerdict.unchanged);
    final providers = <String, PiRpcLocalProvider>{};
    final workers = <String, PiRpcChat>{};
    final processes = <Process>[];
    final board = AgentTaskBoard((id) => workers[id]);
    addTearDown(() async {
      board.dispose();
      for (final worker in workers.values) {
        worker.dispose();
      }
      for (final p in processes) {
        await p.exitCode.timeout(const Duration(seconds: 7));
      }
      for (final p in providers.values) {
        await p.dispose();
      }
    });
    for (final entry in dirs.entries) {
      final p = await PiRpcLocalProvider.start(
        CliToolLocator.resolveSpawnExecutable(path),
      );
      providers[entry.key] = p;
      p.firstDeltaSeen.complete();
      workers[entry.key] = PiRpcChat(
        target: RuntimeTarget.local(),
        directory: entry.value,
        spawn: (_, cwd) async {
          final child = await p.spawn(cwd);
          processes.add(child);
          return child;
        },
      );
    }
    await Future.wait(workers.values.map((chat) => chat.start()));
    Future<void> waitFor(bool Function() condition, String label) async {
      final watch = Stopwatch()..start();
      while (!condition()) {
        if (watch.elapsed > const Duration(seconds: 18)) {
          fail('Timeout waiting for $label');
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    await waitFor(
      () => workers.values.every(
        (w) => w.transcript.value.controls?.ready == true,
      ),
      'handshake',
    );
    final graph = board.graphFor('local');
    final originalParents = [
      for (final key in ['a', 'b'])
        graph.add(title: 'parent-$key', prompt: 'probe', workerId: key)!,
    ];
    const checkPrompt = 'verify the two parents';
    final originalCheck = graph.add(
      title: 'verify',
      prompt: checkPrompt,
      workerId: 'verify',
      dependsOn: originalParents,
      includeSummaries: true,
      requireApproval: true,
    )!;
    SharedPreferences.setMockInitialValues({});
    board.templateStore = AgentGraphTemplateStore(
      await SharedPreferences.getInstance(),
      'test',
    );
    final template = await board.templateStore!
        .forWorkspace('local')
        .save(name: 'Parallel check', tasks: graph.tasks);
    for (final id in [originalCheck, ...originalParents]) {
      expect(graph.remove(id), isTrue);
    }
    final listing = await pairingGraphTemplates(board, 'local', {
      'op': 'list',
    }, () => true);
    final applied = await pairingGraphTemplates(board, 'local', {
      'op': 'apply',
      'ticket': listing['templateTicket'],
      'id': template!.id,
    }, () => true);
    expect(applied['ok'], isTrue);
    expect(graph.tasks.every((task) => task.workerId == null), isTrue);
    final plan = buildAgentGraphAssignmentPlan(
      graph: graph,
      chats: workers,
      selectedPaneIds: dirs.keys.toList(),
    );
    expect(
      applyAgentGraphAssignmentPlan(
        plan: plan,
        graph: graph,
        chats: workers,
        selectedPaneIds: dirs.keys.toList(),
      ),
      isTrue,
    );
    expect(graph.stopped, isTrue);
    expect(providers.values.every((p) => p.requests.isEmpty), isTrue);
    final parents = graph.tasks.take(2).map((t) => t.id).toList();
    final check = graph.tasks.last.id;
    expect(graph.task(check)!.dependsOn, parents);
    expect(graph.task(check)!.title, 'verify');
    expect(graph.task(check)!.includeSummaries, isTrue);
    expect(graph.task(check)!.requireApproval, isTrue);
    expect(graph.task(check)!.awaitingApproval, isFalse);
    Map? dialog(String key) => workers[key]!.transcript.value.controls?.dialog;
    void answer(String key) {
      final d = dialog(key)!;
      expect(d['method'], 'confirm');
      expect(d['message'], 'Allow probe?');
      expect(
        workers[key]!.act('answer', 'true', requestId: d['id'] as String),
        isTrue,
      );
    }

    await graph.start();
    await waitFor(
      () => dialog('a') != null && dialog('b') != null,
      'overlapping confirmations',
    );
    expect(graph.runningCount, 2);
    expect(graph.task(check)!.status, AgentNodeStatus.blocked);
    expect(graph.task(check)!.awaitingApproval, isFalse);
    answer('a');
    await waitFor(
      () => graph.task(parents.first)!.status == AgentNodeStatus.completed,
      'first completion',
    );
    expect(providers['verify']!.requests, isEmpty);
    expect(graph.task(check)!.attempts, isEmpty);
    expect(graph.task(check)!.awaitingApproval, isFalse);
    answer('b');
    await waitFor(
      () =>
          graph.task(parents.last)!.status == AgentNodeStatus.completed &&
          graph.task(check)!.awaitingApproval,
      'awaiting approval',
    );
    expect(graph.task(check)!.status, AgentNodeStatus.ready);
    expect(graph.task(check)!.awaitingApproval, isTrue);
    expect(graph.runningCount, 0);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    // No dispatch happens until the separate approval gate is cleared.
    expect(providers['verify']!.requests, isEmpty);
    expect(graph.task(check)!.attempts, isEmpty);
    expect(graph.task(check)!.awaitingApproval, isTrue);
    expect(graph.approve(check), isTrue);
    expect(graph.approve(check), isFalse);
    await waitFor(() => dialog('verify') != null, 'successor');
    expect(graph.task(check)!.awaitingApproval, isFalse);
    expect(graph.task(check)!.attempts, hasLength(1));
    answer('verify');
    await waitFor(
      () => graph.task(check)!.status == AgentNodeStatus.completed,
      'final completion',
    );
    expect(graph.approve(check), isFalse);
    expect(graph.task(check)!.attempts, hasLength(1));
    expect(graph.task(check)!.attempts.single.number, 1);
    expect(providers['verify']!.requests, hasLength(2));
    final downstream = _modelText(providers['verify']!);
    expect(downstream, contains('probe done'));
    expect(downstream, contains('parent-a'));
    expect(downstream, contains('parent-b'));
    expect(downstream, contains(checkPrompt));
    expect(graph.runningCount, 0);
    expect(
      graph.tasks.map((t) => t.attempts.single.worktree),
      unorderedEquals(dirs.values),
    );
    expect(providers.values.map((p) => p.requests.length), [2, 2, 2]);
    expect(
      workers.values.map((w) => w.transcript.value.sessionId).toSet(),
      hasLength(3),
    );
  });
}

/// All text sent to the loopback model across every request body.
String _modelText(PiRpcLocalProvider provider) {
  final parts = <String>[];
  for (final request in provider.requests) {
    final messages = request['messages'];
    if (messages is! List) continue;
    for (final message in messages) {
      if (message is! Map) continue;
      final content = message['content'];
      if (content is String) parts.add(content);
      if (content is List) {
        for (final part in content) {
          if (part is Map && part['text'] is String) {
            parts.add(part['text'] as String);
          }
        }
      }
    }
  }
  return parts.join('\n');
}
