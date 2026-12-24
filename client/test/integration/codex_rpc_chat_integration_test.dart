@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 1))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/chat/chat_attachment.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/codex_rpc_chat.dart';
import 'package:teampilot/services/cli/cli_tool_locator.dart';

import '../support/post_frame_test_harness.dart';

/// A real app-server against a loopback Responses endpoint. Wait for the UI
/// snapshot before finishing the stream so this also checks partial delivery.
void main() {
  test(
    'Codex app-server streams one turn in an isolated home',
    () => _runTurn(),
  );
  test(
    'Codex app-server passes two images and text in one turn',
    () => _runTurn(withFiles: true),
  );
}

Future<void> _runTurn({bool withFiles = false}) async {
  final path = await const CliToolLocator(
    'codex',
  ).locate(includeShellFallback: false);
  if (path == null) {
    markTestSkipped('codex not on PATH');
    return;
  }
  final home = await Directory.systemTemp.createTemp('teampilot_codex_');
  addTearDown(() => deleteTempDirBestEffort(home));
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() async {
    await server.close(force: true);
  });
  final partial = Completer<void>();
  final imageUrls = <String>[];
  server.listen((request) async {
    final response = request.response;
    if (request.method != 'POST' || request.uri.path != '/v1/responses') {
      await request.drain<void>();
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
    for (final item in (body['input'] as List).whereType<Map>()) {
      if (item['role'] != 'user' || item['content'] is! List) continue;
      for (final block in (item['content'] as List).whereType<Map>()) {
        if (block['type'] == 'input_image') {
          imageUrls.add(block['image_url'] as String);
        }
      }
    }
    response.headers.contentType = ContentType('text', 'event-stream');
    response.bufferOutput = false;
    void send(String type, Map<String, Object?> payload) {
      response.write(
        'event: $type\ndata: ${jsonEncode({'type': type, ...payload})}\n\n',
      );
    }

    const message = {'type': 'message', 'id': 'm1', 'role': 'assistant'};
    send('response.created', {
      'response': {'id': 'r1', 'status': 'in_progress'},
    });
    send('response.output_item.added', {
      'output_index': 0,
      'item': {...message, 'content': []},
    });
    for (final fragment in ['hello', ' TeamPilot']) {
      send('response.output_text.delta', {
        'item_id': 'm1',
        'output_index': 0,
        'content_index': 0,
        'delta': fragment,
      });
      await response.flush();
      await partial.future.timeout(const Duration(seconds: 5));
    }
    final item = {
      ...message,
      'content': [
        {'type': 'output_text', 'text': 'hello TeamPilot'},
      ],
    };
    send('response.output_item.done', {'output_index': 0, 'item': item});
    send('response.completed', {
      'response': {
        'id': 'r1',
        'status': 'completed',
        'output': [item],
      },
    });
    await response.close();
  });
  await File('${home.path}/config.toml').writeAsString('''
model = "teampilot-stub"
model_provider = "localstub"
[model_providers.localstub]
name = "TeamPilot loopback test"
base_url = "http://127.0.0.1:${server.port}/v1"
wire_api = "responses"
''');
  final ready = Completer<void>();
  final done = Completer<void>();
  Process? child;
  final chat = CodexRpcChat(
    target: RuntimeTarget.local(),
    directory: home.path,
    spawn: (_, cwd) async => child = await Process.start(
      CliToolLocator.resolveSpawnExecutable(path),
      ['app-server'],
      environment: {'CODEX_HOME': home.path},
      workingDirectory: cwd,
    ),
  );
  var closed = false;
  Future<void> closeFirst() async {
    if (closed) return;
    closed = true;
    chat.dispose();
    await child?.exitCode.timeout(const Duration(seconds: 6));
  }

  addTearDown(closeFirst);
  chat.transcript.addListener(() {
    final snapshot = chat.transcript.value;
    if (!ready.isCompleted &&
        (snapshot.controls!.ready || snapshot.controls!.failed)) {
      ready.complete();
    }
    if (!partial.isCompleted &&
        snapshot.busy &&
        snapshot.rows.lastOrNull?.text == 'hello') {
      partial.complete();
    }
    if (!done.isCompleted &&
        !snapshot.busy &&
        (snapshot.rows.isNotEmpty ||
            snapshot.controls!.failed ||
            snapshot.controls!.error != null)) {
      done.complete();
    }
  });
  await chat.start();
  await ready.future.timeout(const Duration(seconds: 35));
  // Only send to the stub configured above.
  expect(chat.transcript.value.controls!.model, 'teampilot-stub');
  const prompt = 'probe';
  final files = [
    if (withFiles) ...[
      ChatAttachment.parse(
        'blue.png',
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEklEQVR4nGNkYPjPwMDAxAAGAAsfAQMU4wsAAAAAAElFTkSuQmCC',
        ),
      ),
      ChatAttachment.parse(
        'green.png',
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAE0lEQVR4nGNkaGBgYGBgAhEMDAAGKgCE2O/yUgAAAABJRU5ErkJggg==',
        ),
      ),
      ChatAttachment.parse('notes.txt', utf8.encode('two colors')),
    ],
  ];
  expect(
    withFiles
        ? chat.dispatch('attach', ChatAttachment.encodeAll(prompt, files))
        : chat.act('send', prompt),
    isTrue,
  );
  await done.future.timeout(const Duration(seconds: 15));
  final snapshot = chat.transcript.value;
  expect(snapshot.controls!.error, isNull);
  expect(partial.isCompleted, isTrue);
  expect(
    snapshot.rows
        .where((r) => r.kind == ChatTranscriptRowKind.user)
        .single
        .text,
    withFiles ? 'probe\n\n[notes.txt]\ntwo colors' : prompt,
  );
  expect(imageUrls, [
    for (final file in files)
      if (file.mime != null) 'data:${file.mime};base64,${file.data}',
  ]);
  expect(
    snapshot.rows
        .where((r) => r.kind == ChatTranscriptRowKind.assistant)
        .single
        .text,
    'hello TeamPilot',
  );
  if (withFiles) return;
  final id = snapshot.sessionId!;
  await closeFirst();
  // Exercise the same thread/resume handshake used after an SSH channel loss
  // against a second real app-server process, keeping inference on loopback.
  final restored = CodexRpcChat(
    target: RuntimeTarget.local(),
    directory: home.path,
    resumeId: id,
    spawn: chat.spawn,
  );
  final resumed = Completer<void>();
  addTearDown(() async {
    restored.dispose();
    await child?.exitCode.timeout(const Duration(seconds: 6));
  });
  restored.transcript.addListener(() {
    final controls = restored.transcript.value.controls!;
    if (!resumed.isCompleted && (controls.ready || controls.failed)) {
      resumed.complete();
    }
  });
  await restored.start();
  await resumed.future.timeout(const Duration(seconds: 35));
  expect(restored.transcript.value.sessionId, id);
  expect(restored.transcript.value.controls!.ready, isTrue);
  expect(
    restored.transcript.value.rows
        .where((r) => r.kind == ChatTranscriptRowKind.assistant)
        .single
        .text,
    'hello TeamPilot',
  );
}
