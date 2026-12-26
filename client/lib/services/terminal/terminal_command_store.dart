import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:synchronized/synchronized.dart';

/// Caps for the desktop terminal command library.
const int terminalCommandMaxCount = 30;
const int terminalCommandMaxTitleLength = 60;
const int terminalCommandMaxCommandLength = 2000;

/// True when [text] can sit on a single terminal input line.
///
/// Rejects everything that could end the line, move the cursor, or inject an
/// escape sequence into the terminal the text is eventually typed into:
///
/// * C0 controls (`U+0000`–`U+001F`) — includes ESC, CR, LF, TAB;
/// * DEL (`U+007F`);
/// * C1 controls (`U+0080`–`U+009F`) — includes NEL (`U+0085`);
/// * the Unicode line/paragraph separators (`U+2028`, `U+2029`).
///
/// The check is deliberately a whitelist of "plain" code points rather than a
/// list of bad ones, so a newline can never sneak in through a code point we
/// forgot to enumerate.
bool isTerminalCommandTextSafe(String text) {
  for (final rune in text.runes) {
    if (rune < 0x20) return false;
    if (rune == 0x7f) return false;
    if (rune >= 0x80 && rune <= 0x9f) return false;
    if (rune == 0x2028 || rune == 0x2029) return false;
  }
  return true;
}

/// Why a draft command was rejected.
enum TerminalCommandDraftError {
  titleUnsafe,
  commandUnsafe,
  titleEmpty,
  commandEmpty,
  titleTooLong,
  commandTooLong,
}

/// Validates a title for the command library.
TerminalCommandDraftError? validateTerminalCommandTitle(String title) {
  if (!isTerminalCommandTextSafe(title)) {
    return TerminalCommandDraftError.titleUnsafe;
  }
  final trimmed = title.trim();
  if (trimmed.isEmpty) return TerminalCommandDraftError.titleEmpty;
  if (trimmed.length > terminalCommandMaxTitleLength) {
    return TerminalCommandDraftError.titleTooLong;
  }
  return null;
}

/// Validates a single-line command text.
///
/// Safety is checked on the *raw* text so a pasted trailing newline is refused
/// instead of being silently trimmed away. Length caps count UTF-16 code units
/// (`String.length`), matching what the editors and the store see.
TerminalCommandDraftError? validateTerminalCommandText(String command) {
  if (!isTerminalCommandTextSafe(command)) {
    return TerminalCommandDraftError.commandUnsafe;
  }
  final trimmed = command.trim();
  if (trimmed.isEmpty) return TerminalCommandDraftError.commandEmpty;
  if (trimmed.length > terminalCommandMaxCommandLength) {
    return TerminalCommandDraftError.commandTooLong;
  }
  return null;
}

/// Validates a command-library draft (title + command).
TerminalCommandDraftError? validateTerminalCommandDraft({
  required String title,
  required String command,
}) {
  final titleError = validateTerminalCommandTitle(title);
  if (titleError != null) return titleError;
  return validateTerminalCommandText(command);
}

/// Returns the text that may be typed into a terminal, or null when [text] is
/// empty, unsafe, or over-long.
///
/// Call this again immediately before pasting: a stored row is untrusted input
/// too (the preferences file can be edited by hand), so the final check is the
/// one that guards the paste.
String? verifiedTerminalCommandForPaste(String text) =>
    validateTerminalCommandText(text) == null ? text.trim() : null;

/// One saved terminal command: a title plus the single-line text to type.
class TerminalCommand {
  const TerminalCommand({
    required this.id,
    required this.title,
    required this.command,
  });

  final String id;
  final String title;
  final String command;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'command': command,
  };

  /// Forgiving decoder: malformed rows and rows whose text would break out of
  /// the terminal input line return null so [TerminalCommandStore.list] can
  /// skip them.
  static TerminalCommand? fromJson(Object? raw) {
    try {
      if (raw is! Map) return null;
      final id = raw['id'];
      final title = raw['title'];
      final command = raw['command'];
      if (id is! String || id.trim().isEmpty) return null;
      if (title is! String || command is! String) return null;
      if (validateTerminalCommandDraft(title: title, command: command) !=
          null) {
        return null;
      }
      return TerminalCommand(
        id: id.trim(),
        title: title.trim(),
        command: command.trim(),
      );
    } on Object {
      return null;
    }
  }
}

/// Plain-text, per-workspace storage for the desktop terminal command library.
///
/// These are the user's own snippets that get typed into a terminal input line.
/// They are unrelated to chat templates, they are never executed, and nothing
/// here talks to a PTY — the dialog only hands a validated string back to the
/// caller, which pastes it.
///
/// Each command is one SharedPreferences key under a workspace-scoped prefix,
/// so a corrupt or unsafe row is ignored on read (never deleted) without hiding
/// its neighbours, and writes are serialized so concurrent saves cannot race
/// the 30-command cap or lose each other.
class TerminalCommandStore {
  TerminalCommandStore(this._preferences, this.workspaceId);

  /// Opens the store bound to [workspaceId] on the app-wide preferences.
  static Future<TerminalCommandStore> open(String workspaceId) async =>
      TerminalCommandStore(await SharedPreferences.getInstance(), workspaceId);

  final SharedPreferences _preferences;

  /// Commands are isolated per workspace: another workspace's entries are
  /// invisible here because the key prefix includes the workspace id.
  final String workspaceId;

  static const int maxCommands = terminalCommandMaxCount;
  static const int maxListed = terminalCommandMaxCount;

  // Each dialog has a separate store, but they share preferences.
  static final _lock = Lock();
  int _lastStamp = 0;
  int _counter = 0;

  String get _prefix =>
      'terminal.command.v1.${base64Url.encode(utf8.encode(workspaceId))}.';

  String _key(String id) => '$_prefix${base64Url.encode(utf8.encode(id))}';

  /// Returns this workspace's commands, newest first. Rows that fail to decode
  /// or fail the safety check are skipped (never removed), and ordering is
  /// deterministic even when timestamps collide.
  List<TerminalCommand> list() {
    final prefix = _prefix;
    final rows = <({TerminalCommand command, int updatedAt, String key})>[];
    for (final key in _preferences.getKeys()) {
      if (!key.startsWith(prefix)) continue;
      final raw = _preferences.get(key);
      if (raw is! String) continue;
      try {
        final decoded = jsonDecode(raw);
        final command = TerminalCommand.fromJson(decoded);
        if (command == null) continue;
        var updatedAt = 0;
        if (decoded is Map && decoded['updatedAt'] is int) {
          updatedAt = decoded['updatedAt'] as int;
        }
        rows.add((command: command, updatedAt: updatedAt, key: key));
      } on Object {
        continue;
      }
    }
    rows.sort((a, b) {
      final byTime = b.updatedAt.compareTo(a.updatedAt);
      if (byTime != 0) return byTime;
      return a.key.compareTo(b.key);
    });
    final limit = rows.length > maxListed ? maxListed : rows.length;
    return [for (var i = 0; i < limit; i++) rows[i].command];
  }

  /// Saves a command. Returns null for invalid input (empty, unsafe, or over
  /// the length caps), when [active] turns false before the write, when the
  /// 30-command cap would be exceeded, or when persistence fails (leaving the
  /// previous list untouched).
  Future<TerminalCommand?> save({
    required String title,
    required String command,
    String? id,
    bool Function()? active,
  }) async {
    if (active != null && !active()) return null;
    if (validateTerminalCommandDraft(title: title, command: command) != null) {
      return null;
    }
    final trimmedTitle = title.trim();
    final trimmedCommand = command.trim();
    final requestedId = id?.trim();
    if (id != null && (requestedId == null || requestedId.isEmpty)) return null;
    return _lock.synchronized<TerminalCommand?>(() async {
      if (active != null && !active()) return null;
      try {
        final prefix = _prefix;
        final keys = _preferences
            .getKeys()
            .where((key) => key.startsWith(prefix))
            .toList();
        final keySet = keys.toSet();
        final validKeys = <String>{};
        var maxStamp = 0;
        for (final key in keys) {
          final raw = _preferences.get(key);
          if (raw is! String) continue;
          try {
            final decoded = jsonDecode(raw);
            if (TerminalCommand.fromJson(decoded) == null) continue;
            validKeys.add(key);
            if (decoded is Map && decoded['updatedAt'] is int) {
              final stamp = decoded['updatedAt'] as int;
              if (stamp > maxStamp) maxStamp = stamp;
            }
          } on Object {
            continue;
          }
        }
        String commandId;
        String key;
        if (requestedId != null) {
          commandId = requestedId;
          key = _key(commandId);
          // A stale editor cannot recreate a command deleted by another pane.
          if (!validKeys.contains(key)) return null;
        } else {
          if (validKeys.length >= maxCommands) return null;
          do {
            final suffix = _counter++;
            commandId = 'cmd_${DateTime.now().microsecondsSinceEpoch}_$suffix';
            key = _key(commandId);
          } while (keySet.contains(key));
        }
        final previous = _preferences.get(key);
        final base = _lastStamp > maxStamp ? _lastStamp : maxStamp;
        var stamp = DateTime.now().millisecondsSinceEpoch;
        if (stamp <= base) stamp = base + 1;
        final saved = TerminalCommand(
          id: commandId,
          title: trimmedTitle,
          command: trimmedCommand,
        );
        final encoded = jsonEncode({
          ...saved.toJson(),
          'updatedAt': stamp,
          'version': 1,
        });
        bool ok;
        try {
          ok = await _preferences.setString(key, encoded);
        } on Object {
          ok = false;
        }
        if (!ok) {
          await _restore(key, previous);
          return null;
        }
        _lastStamp = stamp;
        return saved;
      } on Object {
        return null;
      }
    });
  }

  /// Deletes one of this workspace's commands and persists the removal.
  /// Returns false when the id is unknown/invalid, [active] is false, or
  /// persistence fails.
  Future<bool> deleteCommand(String id, {bool Function()? active}) async {
    final target = id.trim();
    if (target.isEmpty) return false;
    if (active != null && !active()) return false;
    return _lock.synchronized<bool>(() async {
      if (active != null && !active()) return false;
      final key = _key(target);
      try {
        if (!_preferences.containsKey(key)) return false;
        final previous = _preferences.get(key);
        bool ok;
        try {
          ok = await _preferences.remove(key);
        } on Object {
          ok = false;
        }
        if (!ok) await _restore(key, previous);
        return ok;
      } on Object {
        return false;
      }
    });
  }

  Future<void> _restore(String key, Object? previous) async {
    try {
      if (previous == null) {
        if (_preferences.containsKey(key)) {
          await _preferences.remove(key);
        }
      } else if (previous is String) {
        await _preferences.setString(key, previous);
      }
    } on Object {
      // Best effort rollback after a failed write.
    }
  }
}
