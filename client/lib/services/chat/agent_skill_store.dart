import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_attachment.dart';

/// Only Markdown instructions are imported. Never download or execute scripts,
/// install extensions, or send workspace context to a catalog provider.
class AgentSkillStore {
  static const _key = 'agent.markdown.skills.v1';
  static const _limit = 128 * 1024;
  static final _name = RegExp(r'^[a-zA-Z0-9_-]{1,100}$');
  Future<Map<String, String>> installed() async {
    final value = (await SharedPreferences.getInstance()).getString(_key);
    if (value == null) return {};
    return Map<String, String>.from(jsonDecode(value) as Map);
  }

  Future<void> save(String name, String? content) async {
    final data = await installed();
    if (content == null) {
      data.remove(name);
    } else {
      if (name.trim().isEmpty ||
          content.trim().isEmpty ||
          utf8.encode(content).length > _limit) {
        throw const FormatException();
      }
      data[name] = content;
    }
    final ok = await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode(data),
    );
    if (!ok) throw const FileSystemException();
  }

  Future<(String, String)?> pick() async {
    final file = await ChatAttachment.pick();
    if (file == null) return null;
    if (file.mime != null || !file.name.toLowerCase().endsWith('.md')) {
      throw const FormatException();
    }
    return (file.name, utf8.decode(file.bytes));
  }

  Future<List<String>> catalog() async {
    final text = await _fetch(
      Uri.https('api.github.com', '/repos/anthropics/skills/contents/skills'),
    );
    return (jsonDecode(text) as List)
        .whereType<Map>()
        .where((r) => r['type'] == 'dir')
        .map((r) => r['name'])
        .whereType<String>()
        .where(_name.hasMatch)
        .toList()
      ..sort();
  }

  Future<String> preview(String name) {
    if (!_name.hasMatch(name)) throw const FormatException();
    return _fetch(
      Uri.https(
        'raw.githubusercontent.com',
        '/anthropics/skills/main/skills/$name/SKILL.md',
      ),
    );
  }

  Future<String> _fetch(Uri url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(url);
      request.followRedirects = false;
      request.headers.set('User-Agent', 'TeamPilot');
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      if (response.statusCode != 200) {
        throw HttpException('${response.statusCode}');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 10))) {
        if (bytes.length + chunk.length > _limit) throw const FormatException();
        bytes.addAll(chunk);
      }
      return utf8.decode(bytes);
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> exportMarkdown(String text) async {
    final bytes = utf8.encode(text);
    final path = await FilePicker.platform.saveFile(
      fileName: 'response.md',
      bytes: bytes,
    );
    if (path != null && !Platform.isAndroid && !Platform.isIOS) {
      await File(path).writeAsBytes(bytes, flush: true);
    }
  }
}
