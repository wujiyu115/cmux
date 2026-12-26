import 'package:flutter/widgets.dart';

/// What kind of token the composer caret currently sits in.
enum ChatComposerTriggerKind { mention, command }

/// Upper bound on candidates kept for one query.
const int chatComposerAssistMaxCandidates = 20;

/// A live `@file` or `/command` token ending at the caret.
@immutable
class ChatComposerTrigger {
  const ChatComposerTrigger({
    required this.kind,
    required this.start,
    required this.end,
    required this.query,
  });

  final ChatComposerTriggerKind kind;

  /// Offset of the `@` / `/` character.
  final int start;

  /// Caret offset, exclusive end of the token.
  final int end;

  /// Text typed after the trigger character, may be empty.
  final String query;

  bool sameQuery(ChatComposerTrigger other) =>
      kind == other.kind && start == other.start && query == other.query;
}

/// Text + caret produced by inserting a candidate or template.
@immutable
class ChatComposerEdit {
  const ChatComposerEdit({required this.text, required this.offset});

  final String text;
  final int offset;
}

const Set<String> _whitespace = {' ', '\t', '\n', '\r'};

/// Finds the trigger token under [caret], or null when the caret is not inside
/// a token that starts with `@` or `/`.
///
/// A token only starts after whitespace (or at the very beginning), so
/// `name@example.com` and `https://x` never trigger completion.
ChatComposerTrigger? chatComposerTriggerAt(String text, int caret) {
  if (caret < 0 || caret > text.length) return null;
  var start = caret;
  while (start > 0 && !_whitespace.contains(text[start - 1])) {
    start--;
  }
  if (start >= caret) return null;
  final head = text[start];
  final kind = switch (head) {
    '@' => ChatComposerTriggerKind.mention,
    '/' => ChatComposerTriggerKind.command,
    _ => null,
  };
  if (kind == null) return null;
  return ChatComposerTrigger(
    kind: kind,
    start: start,
    end: caret,
    query: text.substring(start + 1, caret),
  );
}

int? _rank(String item, String query, {required bool commands}) {
  final needle = query.toLowerCase();
  final value = (commands && item.startsWith('/') ? item.substring(1) : item)
      .toLowerCase();
  if (value.isEmpty) return null;
  if (needle.isEmpty) return 0;
  if (value.startsWith(needle)) return 0;
  final separator = value.lastIndexOf('/');
  final base = separator < 0 ? value : value.substring(separator + 1);
  if (base.startsWith(needle)) return 1;
  if (value.contains(needle)) return 2;
  return null;
}

/// Filters [items] against [query], prefix matches first, capped at [limit].
///
/// [commands] also matches command names that already carry a leading slash.
List<String> chatComposerFilterCandidates(
  List<String> items,
  String query, {
  int limit = chatComposerAssistMaxCandidates,
  bool commands = false,
}) {
  if (limit <= 0) return const [];
  final ranked = <({String item, int rank, int index})>[];
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    if (item.trim().isEmpty) continue;
    final rank = _rank(item, query.trim(), commands: commands);
    if (rank == null) continue;
    ranked.add((item: item, rank: rank, index: i));
  }
  ranked.sort((a, b) {
    final byRank = a.rank.compareTo(b.rank);
    if (byRank != 0) return byRank;
    final byLength = a.item.length.compareTo(b.item.length);
    return byLength != 0 ? byLength : a.index.compareTo(b.index);
  });
  final seen = <String>{};
  final out = <String>[];
  for (final entry in ranked) {
    if (!seen.add(entry.item)) continue;
    out.add(entry.item);
    if (out.length == limit) break;
  }
  return out;
}

/// Normalizes a command candidate to the text inserted into the draft.
String chatComposerCommandText(String command) {
  final trimmed = command.trim();
  return trimmed.startsWith('/') ? trimmed : '/$trimmed';
}

/// Replaces the current selection with [replacement] and returns the new draft.
ChatComposerEdit chatComposerApplyInsertion({
  required String text,
  required TextSelection selection,
  required String replacement,
}) {
  final int start;
  final int end;
  if (!selection.isValid) {
    start = text.length;
    end = text.length;
  } else {
    start = selection.start.clamp(0, text.length);
    end = selection.end.clamp(0, text.length);
  }
  final from = start <= end ? start : end;
  final to = start <= end ? end : start;
  return ChatComposerEdit(
    text: text.replaceRange(from, to, replacement),
    offset: from + replacement.length,
  );
}

final RegExp _templateVar = RegExp(r'\{\{\s*([A-Za-z0-9_]+)\s*\}\}');

/// Replaces `{{input}}` / `{{selection}}` / `{{draft}}` with [input]; other
/// placeholders are left untouched so the user can fill them in.
String chatComposerRenderTemplate(String body, {String input = ''}) {
  if (!body.contains('{{')) return body;
  return body.replaceAllMapped(_templateVar, (match) {
    final name = match.group(1)!.toLowerCase();
    if (name == 'input' || name == 'selection' || name == 'draft') return input;
    return match.group(0)!;
  });
}

/// Whether [body] consumes the draft through `{{input}}` / `{{selection}}`.
bool chatComposerTemplateUsesInput(String body) {
  if (!body.contains('{{')) return false;
  for (final match in _templateVar.allMatches(body)) {
    final name = match.group(1)!.toLowerCase();
    if (name == 'input' || name == 'selection' || name == 'draft') return true;
  }
  return false;
}

/// `workspace` unless explicitly global; unknown scopes fall back to global.
String chatComposerTemplateScope(Map<String, String> template) {
  final scope = (template['scope'] ?? '').trim().toLowerCase();
  return scope == 'workspace' ? 'workspace' : 'global';
}

/// Workspace templates first, then global, each group alphabetical by title.
List<Map<String, String>> chatComposerSortTemplates(
  List<Map<String, String>> templates,
) {
  final list = [...templates];
  list.sort((a, b) {
    final aWorkspace = chatComposerTemplateScope(a) == 'workspace';
    final bWorkspace = chatComposerTemplateScope(b) == 'workspace';
    if (aWorkspace != bWorkspace) return aWorkspace ? -1 : 1;
    final byTitle = (a['title'] ?? '').toLowerCase().compareTo(
      (b['title'] ?? '').toLowerCase(),
    );
    if (byTitle != 0) return byTitle;
    return (a['id'] ?? '').compareTo(b['id'] ?? '');
  });
  return list;
}
