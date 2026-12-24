import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'agent_profile.dart';
import 'rpc_chat.dart';

/// Persistent tasks explicitly start a fresh conversation on the same target.
/// Never persist a shell command, environment, transcript or tool response.
typedef ScheduleTarget = ({
  String workspace,
  String target,
  String cwd,
  NativeChatCommand command,
  String? profile,
});

class StoredSchedule {
  const StoredSchedule(
    this.id,
    this.destination,
    this.prompt,
    this.minutes,
    this.anchor,
    this.paused,
  );
  final String id, prompt;
  final ScheduleTarget destination;
  final int minutes;
  final DateTime anchor;
  final bool paused;

  String encode() => jsonEncode({
    'workspace': destination.workspace,
    'target': destination.target,
    'cwd': destination.cwd,
    'agent': destination.command.name,
    'profile': destination.profile,
    'prompt': prompt,
    'minutes': minutes,
    'anchor': anchor.millisecondsSinceEpoch,
    'paused': paused,
  });

  factory StoredSchedule.decode(String id, String encoded) {
    final data = jsonDecode(encoded) as Map;
    String field(String key) {
      final text = data[key] as String;
      if (text.trim().isEmpty || text.contains('\x00')) {
        throw const FormatException();
      }
      return text;
    }

    final profile = data['profile'] as String?;
    final minutes = data['minutes'] as int;
    final command = NativeChatCommand.values.byName(field('agent'));
    if (minutes < 1 ||
        minutes > 10080 ||
        profile != null &&
            (!AgentProfile.valid(profile) ||
                !AgentProfile.variables.containsKey(command.name))) {
      throw const FormatException();
    }
    return StoredSchedule(
      id,
      (
        workspace: field('workspace'),
        target: field('target'),
        cwd: field('cwd'),
        command: command,
        profile: profile,
      ),
      field('prompt'),
      minutes,
      DateTime.fromMillisecondsSinceEpoch(data['anchor'] as int),
      data['paused'] as bool,
    );
  }
}

class AgentScheduleStore {
  AgentScheduleStore(this._prefs, String home)
    : _prefix = 'chat.schedule.v1.${Uri.encodeComponent(home)}.';
  final SharedPreferences _prefs;
  final String _prefix;
  Future<void> _pending = Future.value();
  Future<void> get flushed => _pending;
  void Function()? onError;

  Iterable<StoredSchedule> read() sync* {
    for (final key in _prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      try {
        yield StoredSchedule.decode(
          key.substring(_prefix.length),
          _prefs.getString(key)!,
        );
      } on Object {
        onError?.call();
      }
    }
  }

  void save(StoredSchedule item) =>
      _write(() => _prefs.setString('$_prefix${item.id}', item.encode()));
  void remove(String id) => _write(() => _prefs.remove('$_prefix$id'));
  void _write(Future<bool> Function() write) {
    _pending = _pending.then((_) async {
      try {
        if (!await write()) onError?.call();
      } on Object {
        onError?.call();
      }
    });
  }
}
