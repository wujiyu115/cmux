import 'dart:convert';

const gitConflictMaxBytes = 512 * 1024;

enum GitConflictFailure implements Exception {
  unsupported,
  stale,
  markers,
  invalidText,
  savedUnverified,
}

enum GitConflictChoice { ours, theirs, both }

/// Offsets refer to the current LF-normalized editor buffer, including edits
/// outside conflict regions. A diff3 ancestor never belongs to either side.
class GitConflictBlock {
  const GitConflictBlock._(this.start, this.end, this.ours, this.theirs);

  final int start;
  final int end;
  final String ours;
  final String theirs;

  String resolve(String text, GitConflictChoice choice) {
    final replacement = switch (choice) {
      GitConflictChoice.ours => ours,
      GitConflictChoice.theirs => theirs,
      GitConflictChoice.both => ours + theirs,
    };
    return text.replaceRange(start, end, replacement);
  }
}

final _marker = RegExp(r'^(<{7,}|\|{7,}|={7,}|>{7,})(?:[ \t].*)?$');
final _remaining = RegExp(
  r'^[ \t\uFEFF]*(?:<{7,}|\|{7,}|={7,}|>{7,})',
  multiLine: true,
);

bool hasGitConflictMarkers(String text) => _remaining.hasMatch(text);

/// Fail closed for nested, partial and mismatched markers. The editor can
/// still be used manually while a marker is being edited.
List<GitConflictBlock> gitConflictBlocks(String text) {
  final blocks = <GitConflictBlock>[];
  int? start;
  var width = 0;
  var oursStart = 0;
  int? oursEnd;
  int? theirsStart;
  var offset = 0;
  while (offset < text.length) {
    final lf = text.indexOf('\n', offset);
    final end = lf < 0 ? text.length : lf;
    final next = lf < 0 ? end : end + 1;
    final line = text.substring(offset, end);
    final token = _marker.firstMatch(line)?.group(1);
    if (token == null) {
      if (hasGitConflictMarkers(line)) return const [];
    } else if (token.startsWith('<')) {
      if (start != null) return const [];
      start = offset;
      width = token.length;
      oursStart = next;
      oursEnd = null;
      theirsStart = null;
    } else if (start == null || token.length != width) {
      return const [];
    } else if (token.startsWith('|')) {
      if (oursEnd != null) return const [];
      oursEnd = offset;
    } else if (token.startsWith('=')) {
      if (theirsStart != null || token != line) return const [];
      oursEnd ??= offset;
      theirsStart = next;
    } else {
      if (theirsStart == null || oursEnd == null) return const [];
      blocks.add(
        GitConflictBlock._(
          start,
          next,
          text.substring(oursStart, oursEnd),
          text.substring(theirsStart, offset),
        ),
      );
      start = null;
    }
    offset = next;
  }
  return start == null ? blocks : const [];
}

final _binary = RegExp(r'[\x00-\x08\x0B\x0E-\x1F\x7F\uFFFD]|\r(?!\n)');

void checkGitConflictText(String text) {
  if (text.length > gitConflictMaxBytes || _binary.hasMatch(text)) {
    throw GitConflictFailure.invalidText;
  }
  final bytes = utf8.encode(text);
  if (bytes.length > gitConflictMaxBytes ||
      utf8.decode(bytes) !=
          (text.startsWith('\uFEFF') ? text.substring(1) : text)) {
    throw GitConflictFailure.invalidText;
  }
}

class GitConflictText {
  GitConflictText._(this.editor, this._bom, this._crlf);

  factory GitConflictText.parse(List<int> bytes) {
    if (bytes.length > gitConflictMaxBytes)
      throw GitConflictFailure.invalidText;
    final text = utf8.decode(bytes);
    checkGitConflictText(text);
    final crlf = text.contains('\r\n');
    if (crlf && RegExp(r'(?<!\r)\n').hasMatch(text)) {
      throw GitConflictFailure.unsupported;
    }
    final editor = text.replaceAll('\r\n', '\n');
    if (gitConflictBlocks(editor).isEmpty) throw GitConflictFailure.unsupported;
    return GitConflictText._(
      editor,
      bytes.length != utf8.encode(text).length,
      crlf,
    );
  }

  final String editor;
  final bool _bom;
  final bool _crlf;

  String result(String draft) {
    if (hasGitConflictMarkers(draft)) throw GitConflictFailure.markers;
    final normalized = draft.replaceAll('\r\n', '\n');
    final text =
        (_bom ? '\uFEFF' : '') +
        (_crlf ? normalized.replaceAll('\n', '\r\n') : normalized);
    checkGitConflictText(text);
    return text;
  }
}
