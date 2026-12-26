import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../support/post_frame_test_harness.dart';

/// A loopback OpenAI-completions stub plus an isolated `--agent-dir` and
/// extension so a real `pi --mode rpc` child can run fully offline without
/// reading or writing the user's Pi configuration, sessions or credentials.
///
/// The stub streams `He` + `llo`, asks the model to call the temporary
/// `ask_probe` extension tool (which issues a `confirm` extension UI request),
/// and after the tool result streams `probe done`.
class PiRpcLocalProvider {
  PiRpcLocalProvider._(
    this._pi,
    this._root,
    this.homeDir,
    this.agentDir,
    this.workDir,
    this._server,
    this._extensionPath,
  );

  static Future<PiRpcLocalProvider> start(String pi) async {
    final root = await Directory.systemTemp.createTemp('teampilot_pi_');
    final home = Directory('${root.path}/home');
    final agent = Directory('${root.path}/agent');
    final work = Directory('${root.path}/work');
    final extensions = Directory('${agent.path}/extensions');
    for (final dir in [
      home,
      agent,
      work,
      extensions,
      if (Platform.isWindows) ...[
        Directory('${home.path}/AppData/Roaming'),
        Directory('${home.path}/AppData/Local'),
      ],
    ]) {
      await dir.create(recursive: true);
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final provider = PiRpcLocalProvider._(
      pi,
      root,
      home,
      agent,
      work,
      server,
      '${extensions.path}/teampilot_probe.ts',
    );
    await File('${agent.path}/models.json').writeAsString(
      jsonEncode({
        'providers': {
          'teampilot': {
            'name': 'TeamPilot loopback',
            'baseUrl': 'http://127.0.0.1:${server.port}/v1',
            'apiKey': 'teampilot-loopback-test-key',
            'api': 'openai-completions',
            'authHeader': true,
            'compat': {'supportsUsageInStreaming': false},
            'models': [
              for (final id in ['stub', 'alternate'])
                {
                  'id': id,
                  'name': 'TeamPilot $id',
                  'reasoning': false,
                  'input': ['text'],
                  'cost': {
                    'input': 0,
                    'output': 0,
                    'cacheRead': 0,
                    'cacheWrite': 0,
                  },
                  'contextWindow': 128000,
                  'maxTokens': 1024,
                },
            ],
          },
        },
      }),
    );
    await File(provider._extensionPath).writeAsString(_extensionSource);
    server.listen(provider._handle);
    return provider;
  }

  static const _extensionSource = r'''
import { type ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

export default function (pi: ExtensionAPI) {
  pi.registerCommand('probe-live', { description: 'Local probe', handler: async () => {} });
  pi.registerTool({
    name: "ask_probe",
    label: "Ask Probe",
    description: "Ask the user to confirm a probe",
    parameters: Type.Object({ prompt: Type.String() }),
    async execute(toolCallId, params, signal, onUpdate, ctx) {
      const ok = await ctx.ui.confirm("TeamPilot probe", params.prompt);
      return {
        content: [{ type: "text", text: ok ? "confirmed" : "denied" }],
        details: {},
      };
    },
  });
}
''';

  final String _pi;
  final Directory _root;
  final HttpServer _server;
  final String _extensionPath;

  final Directory homeDir;
  final Directory agentDir;
  final Directory workDir;

  /// Request bodies received by the loopback provider, in arrival order.
  final List<Map<String, Object?>> requests = [];

  /// Completed by the test once the UI snapshot shows the first streamed delta,
  /// so the stub delays the rest of the turn until partial delivery is visible.
  final Completer<void> firstDeltaSeen = Completer<void>();

  /// Arguments used for both the initial and the resumed child process.
  List<String> arguments({String? sessionId}) => [
    '--mode',
    'rpc',
    '--agent-dir',
    agentDir.path,
    '--model',
    'teampilot/stub',
    '--offline',
    '-ne',
    '-e',
    _extensionPath,
    '--no-skills',
    '--no-prompt-templates',
    '--no-context-files',
    '--no-mcp',
    '--no-approve',
    if (sessionId != null) ...['--session', sessionId],
  ];

  /// Parent environment with user Pi/provider credentials and home removed.
  Map<String, String> get environment {
    const droppedKeys = {
      'HOME',
      'USERPROFILE',
      'APPDATA',
      'LOCALAPPDATA',
      'XDG_CONFIG_HOME',
      'XDG_DATA_HOME',
      'XDG_CACHE_HOME',
      'XDG_STATE_HOME',
    };
    const providerMarkers = [
      'API_KEY',
      'TOKEN',
      'SECRET',
      'PASSWORD',
      'OPENAI',
      'ANTHROPIC',
      'GEMINI',
      'GROQ',
      'MISTRAL',
      'AZURE',
      'BEDROCK',
      'COHERE',
      'DEEPSEEK',
      'XAI',
    ];
    final env = <String, String>{};
    for (final entry in Platform.environment.entries) {
      final key = entry.key.toUpperCase();
      if (droppedKeys.contains(key) || key.startsWith('PI_')) continue;
      if (providerMarkers.any(key.contains)) continue;
      env[entry.key] = entry.value;
    }
    env['HOME'] = homeDir.path;
    env['USERPROFILE'] = homeDir.path;
    if (Platform.isWindows) {
      env['APPDATA'] = '${homeDir.path}\\AppData\\Roaming';
      env['LOCALAPPDATA'] = '${homeDir.path}\\AppData\\Local';
    }
    env['PI_CODING_AGENT_DIR'] = agentDir.path;
    env['PI_OFFLINE'] = '1';
    return env;
  }

  Future<Process> spawn(String cwd, {String? sessionId}) => Process.start(
    _pi,
    arguments(sessionId: sessionId),
    workingDirectory: cwd,
    environment: environment,
    includeParentEnvironment: false,
  );

  /// True when the isolated agent dir persisted a session file for [sessionId].
  bool hasSessionFile(String sessionId) {
    final sessions = Directory(
      '${agentDir.path}${Platform.pathSeparator}sessions',
    );
    if (!sessions.existsSync()) return false;
    return sessions
        .listSync(recursive: true)
        .whereType<File>()
        .any(
          (file) =>
              file.path.endsWith('.jsonl') && file.path.contains(sessionId),
        );
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method != 'POST' ||
          request.uri.path != '/v1/chat/completions') {
        await request.drain<void>();
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }
      final body =
          jsonDecode(await utf8.decoder.bind(request).join())
              as Map<String, Object?>;
      requests.add(body);
      final messages = (body['messages'] as List? ?? const [])
          .whereType<Map>()
          .toList();
      final hasToolResult = messages.any((m) => m['role'] == 'tool');
      response.headers.contentType = ContentType('text', 'event-stream');
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      response.bufferOutput = false;
      void chunk(Map<String, Object?> delta, [String? finish]) {
        response.write(
          'data: ${jsonEncode({
            'id': 'chatcmpl-teampilot-probe',
            'object': 'chat.completion.chunk',
            'created': DateTime.now().millisecondsSinceEpoch ~/ 1000,
            'model': 'stub',
            'choices': [
              {'index': 0, 'delta': delta, 'finish_reason': finish},
            ],
          })}\n\n',
        );
      }

      if (!hasToolResult) {
        chunk({'role': 'assistant', 'content': 'He'});
        await response.flush();
        await firstDeltaSeen.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () {},
        );
        chunk({'content': 'llo'});
        await response.flush();
        chunk({
          'tool_calls': [
            {
              'index': 0,
              'id': 'call_probe_1',
              'type': 'function',
              'function': {
                'name': 'ask_probe',
                'arguments': jsonEncode({'prompt': 'Allow probe?'}),
              },
            },
          ],
        });
        await response.flush();
        chunk(const {}, 'tool_calls');
      } else {
        chunk({'role': 'assistant', 'content': 'probe'});
        await response.flush();
        chunk({'content': ' done'});
        await response.flush();
        chunk(const {}, 'stop');
      }
      response.write('data: [DONE]\n\n');
      await response.close();
    } on Object {
      try {
        await response.close();
      } on Object {
        // The child or server was torn down mid-request.
      }
    }
  }

  Future<void> dispose() async {
    if (!firstDeltaSeen.isCompleted) firstDeltaSeen.complete();
    await _server.close(force: true);
    await deleteTempDirBestEffort(_root);
  }
}
