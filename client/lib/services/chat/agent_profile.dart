import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

/// Local CLI profiles select a config directory. Login and credential storage
/// remain with the installed CLI. No secret is sent through the chat protocol.
class AgentProfile {
  AgentProfile._(this.name, this.environment);
  final String name;
  final Map<String, String> environment;
  static const variables = {
    'codex': 'CODEX_HOME',
    'pi': 'PI_CODING_AGENT_DIR',
    'claude': 'CLAUDE_CONFIG_DIR',
  };
  static bool valid(String name) =>
      RegExp(r'^[a-zA-Z0-9_-]{1,40}$').hasMatch(name);

  /// Only list directories created for this agent. Never inspect credentials.
  static Future<List<String>> names(String agent, {Directory? base}) async {
    if (!variables.containsKey(agent)) return [];
    final root = base ?? await getApplicationSupportDirectory();
    final folder = Directory(path.join(root.path, 'agent-profiles', agent));
    if (!await folder.exists()) return [];
    final result = <String>[];
    await for (final entry in folder.list(followLinks: false)) {
      final name = path.basename(entry.path);
      if (entry is Directory &&
          name.startsWith('profile-') &&
          valid(name.substring(8))) {
        result.add(name.substring(8));
      }
    }
    return result..sort();
  }

  static Future<AgentProfile> open(
    String agent,
    String name, {
    Directory? base,
  }) async {
    final key = variables[agent];
    if (key == null || !valid(name)) throw const FormatException();
    final root = base ?? await getApplicationSupportDirectory();
    final dir = await Directory(
      path.join(
        root.path,
        'agent-profiles',
        agent,
        'profile-${name.toLowerCase()}',
      ),
    ).create(recursive: true);
    return AgentProfile._(
      name.toLowerCase(),
      Map.unmodifiable({key: dir.path}),
    );
  }
}
