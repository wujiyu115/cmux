@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/pi_branch.dart';
import 'package:teampilot/services/chat/pi_branch_rpc.dart';
import 'package:teampilot/services/cli/cli_tool_locator.dart';

import 'support/pi_rpc_local_provider.dart';

/// Real `pi --mode rpc --session <exact id>` children against an isolated agent
/// dir and a loopback provider. No user config, session or credential is read.
void main() {
  var pi = '';
  late PiRpcLocalProvider provider;
  var sessionId = '';

  setUpAll(() async {
    final located = await const CliToolLocator(
      'pi',
    ).locate(includeShellFallback: false);
    if (located == null) return;
    pi = CliToolLocator.resolveSpawnExecutable(located);
    provider = await PiRpcLocalProvider.start(pi);
    provider.firstDeltaSeen.complete();
    sessionId = await _seedSession(provider);
  });

  tearDownAll(() async {
    if (pi.isNotEmpty) await provider.dispose();
  });

  test(
    'an extension cancel keeps the original session and adds no branch',
    () async {
      if (pi.isEmpty) {
        markTestSkipped('pi not on PATH');
        return;
      }
      final cancelExtension = await _cancelForkExtension(provider);
      final before = _sessionFiles(provider).map((f) => f.path).toSet();
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: provider.workDir.path,
        sessionId: sessionId,
        openSession: (id) async => _branchRpc(
          provider,
          pi,
          sessionId: id,
          extraArgs: ['-e', cancelExtension.path],
        ),
      );
      expect(id, isNull);
      expect(_sessionFiles(provider).map((f) => f.path).toSet(), before);
    },
  );

  test(
    'clones a real session into a new id that reopens with its history',
    () async {
      if (pi.isEmpty) {
        markTestSkipped('pi not on PATH');
        return;
      }
      expect(provider.hasSessionFile(sessionId), isTrue);
      final original = _sessionFile(provider, sessionId);
      final originalBytes = await original.readAsBytes();
      final id = await clonePiBranch(
        target: RuntimeTarget.local(),
        directory: provider.workDir.path,
        sessionId: sessionId,
        openSession: (id) async => PiBranchRpc(
          await provider.spawn(provider.workDir.path, sessionId: id),
        ),
      );
      expect(id, isNotNull);
      expect(id, isNot(sessionId));
      expect(provider.hasSessionFile(id!), isTrue);
      expect(await original.readAsBytes(), originalBytes);
      expect(await original.exists(), isTrue);
      await _expectReopens(provider, id, expectedText: 'probe done');
      final source = await _readSession(provider, sessionId);
      expect(source.messages.join('\n'), contains('probe done'));
    },
  );

  test('lists the historical user messages a session can fork from', () async {
    if (pi.isEmpty) {
      markTestSkipped('pi not on PATH');
      return;
    }
    final messages = await listPiForkMessages(
      target: RuntimeTarget.local(),
      directory: provider.workDir.path,
      sessionId: sessionId,
      openSession: (id) async => _branchRpc(provider, pi, sessionId: id),
    );
    expect(messages, isNotNull);
    expect(messages, isNotEmpty);
    expect(messages!.map((m) => m.text).join('\n'), contains('probe'));
    expect(
      messages.map((m) => m.entryId).toSet(),
      hasLength(messages.length),
      reason: 'every fork candidate carries its own entry id',
    );
  });

  test('forks from a historical user message into a persisted, reopenable id '
      'without touching the original session file', () async {
    if (pi.isEmpty) {
      markTestSkipped('pi not on PATH');
      return;
    }
    final messages = await listPiForkMessages(
      target: RuntimeTarget.local(),
      directory: provider.workDir.path,
      sessionId: sessionId,
      openSession: (id) async => _branchRpc(provider, pi, sessionId: id),
    );
    expect(messages, isNotNull);
    final target = messages!.firstWhere(
      (m) => m.text.contains(_secondPrompt),
      orElse: () => throw StateError('seeded prompt is not forkable'),
    );
    final original = _sessionFile(provider, sessionId);
    final originalBytes = await original.readAsBytes();
    final before = _sessionFiles(provider).map((f) => f.path).toSet();
    final id = await forkPiBranch(
      target: RuntimeTarget.local(),
      directory: provider.workDir.path,
      sessionId: sessionId,
      entryId: target.entryId,
      openSession: (id) async => _branchRpc(provider, pi, sessionId: id),
    );
    expect(id, isNotNull);
    expect(id, isNot(sessionId));
    expect(provider.hasSessionFile(id!), isTrue);
    final added = _sessionFiles(
      provider,
    ).map((f) => f.path).toSet().difference(before);
    expect(added, contains(_sessionFile(provider, id).path));
    // The original session file is byte-for-byte untouched.
    expect(await original.readAsBytes(), originalBytes);
    // "Restart": a brand new process reopens the branch with its history.
    final branched = await _expectReopens(
      provider,
      id,
      expectedText: 'probe done',
    );
    expect(branched.messages.join('\n'), isNot(contains(_secondPrompt)));
    final source = await _readSession(provider, sessionId);
    expect(source.messages.join('\n'), contains(_secondPrompt));
  });

  test(
    'an extension cancel of a fork adds no branch and keeps the session file',
    () async {
      if (pi.isEmpty) {
        markTestSkipped('pi not on PATH');
        return;
      }
      final messages = await listPiForkMessages(
        target: RuntimeTarget.local(),
        directory: provider.workDir.path,
        sessionId: sessionId,
        openSession: (id) async => _branchRpc(provider, pi, sessionId: id),
      );
      expect(messages, isNotNull);
      final target = messages!.first;
      final cancelExtension = await _cancelForkExtension(provider);
      final original = _sessionFile(provider, sessionId);
      final originalBytes = await original.readAsBytes();
      final before = _sessionFiles(provider).map((f) => f.path).toSet();
      final id = await forkPiBranch(
        target: RuntimeTarget.local(),
        directory: provider.workDir.path,
        sessionId: sessionId,
        entryId: target.entryId,
        openSession: (id) async => _branchRpc(
          provider,
          pi,
          sessionId: id,
          extraArgs: ['-e', cancelExtension.path],
        ),
      );
      expect(id, isNull);
      expect(_sessionFiles(provider).map((f) => f.path).toSet(), before);
      expect(await original.readAsBytes(), originalBytes);
    },
  );
}

const _cancelForkExtensionSource = r'''
import { type ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  pi.on("session_before_fork", async () => ({ cancel: true }));
}
''';

/// Prompts seeded into the isolated session: the second one is what the fork
/// test branches from, so the branch keeps a real history.
const _seedPrompts = ['probe', _secondPrompt];
const _secondPrompt = 'probe follow-up';

Future<File> _cancelForkExtension(PiRpcLocalProvider provider) async {
  final file = File(
    '${provider.agentDir.path}${Platform.pathSeparator}extensions'
    '${Platform.pathSeparator}teampilot_cancel_fork.ts',
  );
  await file.writeAsString(_cancelForkExtensionSource);
  return file;
}

/// Spawns one real branch child; [extraArgs] appends `-e <extension>`.
Future<PiBranchRpc> _branchRpc(
  PiRpcLocalProvider provider,
  String pi, {
  required String sessionId,
  List<String> extraArgs = const [],
}) async => PiBranchRpc(
  await Process.start(
    pi,
    [...provider.arguments(sessionId: sessionId), ...extraArgs],
    workingDirectory: provider.workDir.path,
    environment: provider.environment,
    includeParentEnvironment: false,
  ),
);

/// Reopens [sessionId] in a fresh process and asserts it still has history.
Future<_SessionContent> _expectReopens(
  PiRpcLocalProvider provider,
  String sessionId, {
  required String expectedText,
}) async {
  final probe = PiBranchRpc(
    await provider.spawn(provider.workDir.path, sessionId: sessionId),
  );
  addTearDown(() => probe.close());
  final response = await probe.getState();
  expect(response['success'], isTrue);
  final state = (response['data']! as Map).cast<String, Object?>();
  expect(state['sessionId'], sessionId);
  expect(state['messageCount'], greaterThan(0));
  expect(
    await FileSystemEntity.identical(
      state['sessionFile'] as String,
      _sessionFile(provider, sessionId).path,
    ),
    isTrue,
  );
  expect(File(state['sessionFile']! as String).existsSync(), isTrue);
  final content = await _readSession(provider, sessionId);
  expect(content.messages, isNotEmpty);
  expect(content.messages.join('\n'), contains(expectedText));
  return content;
}

List<File> _sessionFiles(PiRpcLocalProvider provider) {
  final dir = Directory(
    '${provider.agentDir.path}${Platform.pathSeparator}sessions',
  );
  if (!dir.existsSync()) return const [];
  return dir
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.jsonl'))
      .toList();
}

File _sessionFile(PiRpcLocalProvider provider, String sessionId) =>
    _sessionFiles(provider).firstWhere((file) => file.path.contains(sessionId));

class _SessionContent {
  const _SessionContent(this.messages);
  final List<String> messages;
}

Future<_SessionContent> _readSession(
  PiRpcLocalProvider provider,
  String sessionId,
) async {
  final lines = await _sessionFile(provider, sessionId).readAsLines();
  final messages = <String>[];
  for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final entry = jsonDecode(line);
    if (entry is! Map || entry['type'] != 'message') continue;
    final message = entry['message'];
    if (message is! Map) continue;
    messages.add(jsonEncode(message['content']));
  }
  return _SessionContent(messages);
}

/// Real turns against the loopback stub, answered at the confirm dialog, so the
/// isolated agent dir holds a persisted Pi session with history.
Future<String> _seedSession(PiRpcLocalProvider provider) async {
  final child = await provider.spawn(provider.workDir.path);
  final promptAccepted = <Completer<void>>[];
  final turnDone = <Completer<void>>[];
  final stateDone = Completer<Map<String, Object?>>();
  final subscription = child.stdout
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter())
      .listen((line) {
        if (line.trim().isEmpty) return;
        final event = jsonDecode(line);
        if (event is! Map) return;
        if (event['type'] == 'extension_ui_request') {
          final id = event['id'];
          if (id is String) {
            child.stdin.writeln(
              jsonEncode({
                'type': 'extension_ui_response',
                'id': id,
                'confirmed': true,
              }),
            );
          }
          return;
        }
        if (event['type'] == 'response') {
          final id = event['id'];
          if (event['success'] == true &&
              id is String &&
              id.startsWith('seed-prompt-') &&
              promptAccepted.isNotEmpty) {
            final completer = promptAccepted.removeAt(0);
            if (!completer.isCompleted) completer.complete();
          }
          if (id == 'seed-state' && !stateDone.isCompleted) {
            stateDone.complete((event['data']! as Map).cast<String, Object?>());
          }
          return;
        }
        if (event['type'] == 'agent_end' && turnDone.isNotEmpty) {
          final completer = turnDone.removeAt(0);
          if (!completer.isCompleted) completer.complete();
        }
      });
  try {
    for (var i = 0; i < _seedPrompts.length; i++) {
      final accepted = Completer<void>();
      final done = Completer<void>();
      promptAccepted.add(accepted);
      turnDone.add(done);
      child.stdin.writeln(
        jsonEncode({
          'type': 'prompt',
          'id': 'seed-prompt-$i',
          'message': _seedPrompts[i],
        }),
      );
      await accepted.future.timeout(const Duration(seconds: 40));
      await done.future.timeout(const Duration(seconds: 40));
    }
    child.stdin.writeln(jsonEncode({'type': 'get_state', 'id': 'seed-state'}));
    final state = await stateDone.future.timeout(const Duration(seconds: 15));
    final id = state['sessionId'];
    if (id is! String) throw StateError('Seed session has no id');
    return id;
  } finally {
    await subscription.cancel();
    child.kill();
    await child.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () => -1,
    );
  }
}
