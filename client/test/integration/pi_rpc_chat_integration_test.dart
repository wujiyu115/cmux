@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 1))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/pane_mode.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/chat/chat_transcript_session.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/chat/workspace_chat_transcript.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/pi_rpc_chat.dart';
import 'package:teampilot/services/cli/cli_tool_locator.dart';

import 'support/pi_rpc_local_provider.dart';

/// A real `pi --mode rpc` child against an isolated agent dir, a temporary
/// extension and a loopback OpenAI-completions endpoint. No external service,
/// user config, session or credential is read or written.
void main() {
  test(
    'Pi RPC streams, runs a tool, answers a UI question, and resumes offline',
    () => _runTurn(),
  );
}

Future<void> _runTurn() async {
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
  addTearDown(provider.dispose);
  expect(provider.environment['PI_CODING_AGENT_DIR'], provider.agentDir.path);
  expect(provider.environment['HOME'], provider.homeDir.path);
  expect(provider.environment['PI_OFFLINE'], '1');
  expect(
    provider.environment.keys.where(
      (key) => key.toUpperCase().contains('API_KEY'),
    ),
    isEmpty,
  );
  final ready = Completer<void>();
  final done = Completer<void>();
  final answered = Completer<void>();
  final catalogReady = Completer<void>();
  final modelChanged = Completer<void>();
  Process? child;
  final chat = PiRpcChat(
    target: RuntimeTarget.local(),
    directory: provider.workDir.path,
    spawn: (_, cwd) async => child = await provider.spawn(cwd),
    idleAllowed: () => true,
    idleDelay: const Duration(milliseconds: 150),
    reopenLocal: (id) async =>
        child = await provider.spawn(provider.workDir.path, sessionId: id),
  );
  final registry = WorkspaceTerminalRegistry();
  final group = registry.groupFor('probe');
  final pane = group.addEntry(
    cwd: provider.workDir.path,
    spec: const WorkspaceTerminalLocalSpec('shell'),
    session: TerminalSession(
      executable: 'shell',
      validateLaunch: false,
      parseExecutable: false,
    ),
    select: true,
    mode: PaneMode.chat,
    chatAgentCommand: NativeChatCommand.pi.setting,
  );
  registry.chatTranscripts.register(
    pane.id,
    ChatTranscriptSession(
      paneId: pane.id,
      resolveContext: (_) => throw StateError('RPC needs no file reader'),
      target: () => chat.target,
      directory: () => chat.directory,
      startedAt: pane.startedAt,
      rpc: chat,
    ),
  );
  var closed = false;
  Future<void> closeFirst() async {
    if (closed) return;
    closed = true;
    registry.disposeAll();
    await child?.exitCode.timeout(const Duration(seconds: 6));
  }

  addTearDown(closeFirst);
  String? asked;
  chat.transcript.addListener(() {
    final snapshot = chat.transcript.value;
    final controls = snapshot.controls!;
    if (!catalogReady.isCompleted &&
        controls.commands.contains('/probe-live') &&
        controls.models.contains('teampilot/alternate')) {
      catalogReady.complete();
    }
    if (!modelChanged.isCompleted && controls.model == 'teampilot/alternate') {
      modelChanged.complete();
    }
    if (!ready.isCompleted &&
        ((controls.ready &&
                !snapshot.busy &&
                controls.models.contains('teampilot/stub')) ||
            controls.failed)) {
      ready.complete();
    }
    if (!provider.firstDeltaSeen.isCompleted &&
        snapshot.busy &&
        snapshot.rows.any(
          (row) =>
              row.kind == ChatTranscriptRowKind.assistant && row.text == 'He',
        )) {
      // Change views mid-stream before allowing the server to finish the turn.
      final process = child;
      group.setPaneView(pane.id, PaneMode.terminal);
      expect(registry.chatTranscripts.perform(pane, 'send', 'hidden'), isFalse);
      group.setPaneView(pane.id, PaneMode.chat);
      expect(registry.chatTranscripts[pane.id]?.rpc, same(chat));
      expect(child, same(process));
      provider.firstDeltaSeen.complete();
    }
    final dialog = controls.dialog;
    if (dialog != null && asked == null) {
      asked = dialog['id'] as String?;
      scheduleMicrotask(() {
        final id = asked;
        if (id != null &&
            chat.act('answer', 'true', requestId: id) &&
            !answered.isCompleted) {
          answered.complete();
        }
      });
    }
    // `totalTokens` is filled by the stats request PiRpcChat issues on
    // `agent_end`/`agent_settled`, so waiting for it also waits out the
    // settled handshake after the final message.
    if (!done.isCompleted &&
        !snapshot.busy &&
        (controls.failed ||
            controls.error != null ||
            (snapshot.rows.isNotEmpty && controls.totalTokens != null))) {
      done.complete();
    }
  });
  await chat.start();
  await ready.future.timeout(const Duration(seconds: 35));
  final initial = chat.transcript.value.controls!;
  expect(initial.failed, isFalse);
  expect(initial.ready, isTrue);
  expect(initial.model, 'teampilot/stub');
  expect(initial.models, contains('teampilot/stub'));
  chat.refreshCatalog();
  await catalogReady.future.timeout(const Duration(seconds: 6));
  final originalSession = chat.transcript.value.sessionId;
  final originalProcess = child;
  expect(
    await registry.chatTranscripts.perform(
      pane,
      'model',
      'teampilot/alternate',
    ),
    isTrue,
  );
  await modelChanged.future.timeout(const Duration(seconds: 6));
  expect(child, same(originalProcess));
  expect(chat.transcript.value.sessionId, originalSession);
  expect(await registry.chatTranscripts.perform(pane, 'send', 'probe'), isTrue);
  await done.future.timeout(const Duration(seconds: 30));
  await answered.future.timeout(const Duration(seconds: 5));
  final snapshot = chat.transcript.value;
  expect(snapshot.controls!.error, isNull);
  expect(snapshot.controls!.dialog, isNull);
  expect(snapshot.controls!.totalTokens, isNotNull);
  expect(provider.firstDeltaSeen.isCompleted, isTrue);
  expect(asked, isNotNull);
  expect(
    snapshot.rows
        .where((r) => r.kind == ChatTranscriptRowKind.user)
        .single
        .text,
    'probe',
  );
  expect(
    [
      for (final row in snapshot.rows)
        if (row.kind == ChatTranscriptRowKind.assistant) row.text,
    ],
    ['Hello', 'probe done'],
  );
  final tool = snapshot.rows
      .where((r) => r.kind == ChatTranscriptRowKind.tool)
      .single;
  expect(tool.toolName, 'ask_probe');
  expect(tool.text, 'confirmed');
  expect(tool.running, isFalse);
  expect(tool.failed, isFalse);
  expect(tool.interrupted, isFalse);
  // Exactly one first model call (text + tool call) and one after the tool
  // result: the UI question was answered by the real extension tool.
  expect(provider.requests, hasLength(2));
  expect(provider.requests.map((r) => r['model']), everyElement('alternate'));
  final firstTools = (provider.requests.first['tools'] as List? ?? const [])
      .whereType<Map>()
      .map((tool) => (tool['function'] as Map?)?['name'])
      .toList();
  expect(firstTools, contains('ask_probe'));
  final toolMessages = (provider.requests.last['messages'] as List? ?? const [])
      .whereType<Map>()
      .where((message) => message['role'] == 'tool')
      .toList();
  expect(toolMessages, isNotEmpty);
  expect(jsonEncode(toolMessages), contains('confirmed'));
  final id = snapshot.sessionId!;
  expect(provider.hasSessionFile(id), isTrue);
  expect(snapshot.controls!.turnOutcome, 'completed');
  final idle = chat.idle!;
  idle.setEnabled(true);
  idle.visible(false);
  final first = child!;
  await first.exitCode.timeout(const Duration(seconds: 8));
  expect(idle.sleeping, isTrue);
  expect(chat.transcript.value.controls!.ready, isFalse);
  final awake = Completer<void>();
  chat.transcript.addListener(() {
    final state = chat.transcript.value.controls!;
    if (!awake.isCompleted && (state.failed || state.ready)) awake.complete();
  });
  idle.visible(true);
  await awake.future.timeout(const Duration(seconds: 15));
  expect(child, isNot(same(first)));
  expect(chat.transcript.value.sessionId, id);
  expect(chat.transcript.value.controls!.ready, isTrue);
  expect(chat.transcript.value.rows.last.text, 'probe done');
  expect(provider.requests, hasLength(2));
  await closeFirst();
  // Same isolated agent dir, working directory and session id, but a second
  // real process resumed with `--session <id>`.
  final restored = PiRpcChat(
    target: RuntimeTarget.local(),
    directory: provider.workDir.path,
    resumeId: id,
    spawn: (_, cwd) async => child = await provider.spawn(cwd, sessionId: id),
  );
  final resumed = Completer<void>();
  addTearDown(() async {
    restored.dispose();
    await child?.exitCode.timeout(const Duration(seconds: 6));
  });
  restored.transcript.addListener(() {
    final snapshot = restored.transcript.value;
    final controls = snapshot.controls!;
    if (!resumed.isCompleted && controls.failed) resumed.complete();
    if (!resumed.isCompleted && controls.ready && snapshot.rows.isNotEmpty) {
      resumed.complete();
    }
  });
  await restored.start();
  await resumed.future.timeout(const Duration(seconds: 35));
  final restoredSnapshot = restored.transcript.value;
  expect(restoredSnapshot.controls!.failed, isFalse);
  expect(restoredSnapshot.controls!.ready, isTrue);
  expect(restoredSnapshot.sessionId, id);
  final restoredTool = restoredSnapshot.rows.singleWhere(
    (row) => row.kind == ChatTranscriptRowKind.tool,
  );
  expect(restoredTool.text, tool.text);
  expect(restoredTool.interrupted, isFalse);
  expect(restoredTool.failed, isFalse);
  expect(restoredTool.running, isFalse);
  expect(
    restoredSnapshot.rows
        .where((row) => row.kind == ChatTranscriptRowKind.user)
        .map((row) => row.text),
    contains('probe'),
  );
  expect(
    restoredSnapshot.rows
        .where((row) => row.kind == ChatTranscriptRowKind.assistant)
        .map((row) => row.text),
    contains('probe done'),
  );
  expect(provider.requests, hasLength(2));
}
