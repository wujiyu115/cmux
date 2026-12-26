import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'agent_profile.dart';
import 'agent_task_board.dart' show AgentPrecheck;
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
    this.paused, {
    this.precheck = AgentPrecheck.none,
    this.gitBaseline,
  });
  final String id, prompt;
  final ScheduleTarget destination;
  final int minutes;
  final DateTime anchor;
  final bool paused;

  /// Built-in run gate selected by the user (never a user supplied script).
  final AgentPrecheck precheck;

  /// Local HEAD commit recorded by [AgentPrecheck.gitHeadChanged].
  final String? gitBaseline;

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
    if (precheck != AgentPrecheck.none) 'precheck': precheck.name,
    if (gitBaseline case final head?) 'gitBaseline': head,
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
    // Fields added later stay optional so older stored jobs still decode.
    final rawPrecheck = data['precheck'];
    final precheck = rawPrecheck is String
        ? AgentPrecheck.values.asNameMap()[rawPrecheck]
        : null;
    if (rawPrecheck != null && precheck == null) {
      // Never turn an unknown condition into an unconditional schedule.
      throw const FormatException('Unknown scheduled precheck');
    }
    final rawBaseline = data['gitBaseline'];
    final baseline =
        rawBaseline is String &&
            rawBaseline.trim().isNotEmpty &&
            !rawBaseline.contains('\x00')
        ? rawBaseline.trim()
        : null;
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
      precheck: precheck ?? AgentPrecheck.none,
      gitBaseline: baseline,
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
