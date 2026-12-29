// Pure-Dart Git unified diff model, parser and line-selection patch builder.
//
// The model stays close to raw `git diff` output so a UI can render it and hand
// back a set of line ids to stage or unstage. [GitPatch.build] rebuilds a
// minimal, safe patch that `git apply --cached` (optionally `--reverse`) can
// consume, keeping every unselected change untouched.
//
// Free of IO so it can be unit-tested against canned diff text.

/// A single content line of a unified diff hunk.
class GitPatchLine {
  const GitPatchLine({
    required this.id,
    required this.text,
    required this.selectable,
    this.noNewline = false,
  });

  /// Patch-wide unique id. Stable across [GitPatch.build] calls.
  final int id;

  /// Raw line text without its terminator; keeps the leading `' '`/`'+'`/`'-'`.
  final String text;

  /// Only `+` (addition) and `-` (deletion) lines can be toggled.
  final bool selectable;

  /// The diff carried a `\ No newline at end of file` marker for this line.
  final bool noNewline;

  bool get isAddition => text.startsWith('+');
  bool get isDeletion => text.startsWith('-');
  bool get isContext => text.startsWith(' ');

  @override
  String toString() => 'GitPatchLine($id, $text)';
}

/// One `@@ -a,b +c,d @@` hunk of a [GitPatch].
class GitPatchHunk {
  GitPatchHunk({
    required this.header,
    required this.lines,
    required this.oldStart,
    required this.oldCount,
    required this.newStart,
    required this.newCount,
    required this.section,
  });

  /// Original `@@ ... @@` header line.
  final String header;

  /// Content lines of the hunk, in diff order.
  final List<GitPatchLine> lines;

  final int oldStart;
  final int oldCount;
  final int newStart;
  final int newCount;

  /// Text that followed the closing `@@` (git appends the enclosing function).
  final String section;

  /// Lines a user may toggle.
  Iterable<GitPatchLine> get selectableLines =>
      lines.where((GitPatchLine line) => line.selectable);
}

/// Parsed single-file diff that can be turned into a partial patch.
class GitPatch {
  GitPatch._(
    this.hunks,
    this.supported,
    this.unsupportedReason,
    this._diffHeader,
    this._oldHeader,
    this._newHeader,
  );

  /// Parses a single-file `git diff` document.
  ///
  /// Never throws: malformed or unsupported input yields [supported] `false`
  /// with an empty or best-effort [hunks] list.
  factory GitPatch.parse(String diff) => _parseGitPatch(diff);

  /// Hunks in file order.
  final List<GitPatchHunk> hunks;

  /// False when the diff uses a shape this model refuses to rebuild (binary,
  /// rename, copy, mode-only, new/deleted file, submodule, symlink, combined
  /// or merge diff, truncated hunk, multi-file diff, ...).
  final bool supported;

  /// Reason why [supported] is false; empty when supported.
  final String unsupportedReason;

  final String? _diffHeader;
  final String? _oldHeader;
  final String? _newHeader;

  /// Every selectable line id of the patch.
  Set<int> get selectableIds {
    final ids = <int>{};
    for (final hunk in hunks) {
      for (final line in hunk.lines) {
        if (line.selectable) ids.add(line.id);
      }
    }
    return ids;
  }

  /// Builds a patch that carries only [selected] lines.
  ///
  /// With `unstage: false` the result applies through `git apply --cached`;
  /// with `unstage: true` it applies through `git apply --cached --reverse`.
  /// Unselected additions are dropped and unselected deletions degrade to
  /// context lines, so no unselected change is ever staged or unstaged.
  ///
  /// Throws [FormatException] when the patch is unsupported, when [selected]
  /// holds an unknown or non-selectable id, when [selected] is empty, or when
  /// the selection cannot be expressed as a unified diff.
  String build(Set<int> selected, {required bool unstage}) {
    if (!supported) {
      throw FormatException('unsupported patch: $unsupportedReason');
    }
    final known = selectableIds;
    for (final id in selected) {
      if (!known.contains(id)) {
        throw FormatException('line $id is not selectable in this patch');
      }
    }
    if (selected.isEmpty) {
      throw const FormatException('no lines selected');
    }
    if (_oldHeader == null || _newHeader == null) {
      throw const FormatException('patch has no file headers');
    }

    final emitted = <_EmittedHunk>[];
    // Lines already accounted for in the (possibly mirrored) old/new side.
    var consumedOld = 0;
    var consumedNew = 0;
    for (final hunk in hunks) {
      // Mirrored coordinates when unstaging: the index is the "old" side.
      final oldStart = unstage ? hunk.newStart : hunk.oldStart;
      final oldCount = unstage ? hunk.newCount : hunk.oldCount;
      // A zero-count hunk names the line it inserts after, so 0 means "top".
      final oldLinesBefore = oldCount == 0 ? oldStart : oldStart - 1;
      final gap = oldLinesBefore - consumedOld;
      if (gap < 0) {
        throw const FormatException('overlapping hunks are not supported');
      }
      consumedOld += gap;
      consumedNew += gap;
      final lines = _emitHunkLines(hunk, selected, mirrored: unstage);
      final changed = lines.any((_EmitLine line) => line.prefix != ' ');
      if (changed) {
        final oldLines = lines
            .where((_EmitLine line) => line.prefix != '+')
            .length;
        final newLines = lines
            .where((_EmitLine line) => line.prefix != '-')
            .length;
        emitted.add(
          _EmittedHunk(
            oldStart: oldLines == 0 ? consumedOld : consumedOld + 1,
            oldCount: oldLines,
            newStart: newLines == 0 ? consumedNew : consumedNew + 1,
            newCount: newLines,
            section: hunk.section,
            lines: lines,
          ),
        );
        consumedOld += oldLines;
        consumedNew += newLines;
      } else {
        // Nothing selected in this hunk: both sides keep the old lines.
        consumedOld += oldCount;
        consumedNew += oldCount;
      }
    }
    if (emitted.isEmpty) {
      throw const FormatException('selection keeps no change');
    }
    return _render(emitted, reverse: unstage);
  }

  String _render(List<_EmittedHunk> emitted, {required bool reverse}) {
    final out = StringBuffer();
    final diffHeader = _diffHeader;
    if (diffHeader != null) out.writeln(diffHeader);
    // A reversed patch swaps the paths but keeps the `---`/`+++` order.
    final oldPath = _oldHeader!.substring(4);
    final newPath = _newHeader!.substring(4);
    out.writeln('--- ${reverse ? newPath : oldPath}');
    out.writeln('+++ ${reverse ? oldPath : newPath}');
    for (final hunk in emitted) {
      final oldStart = reverse ? hunk.newStart : hunk.oldStart;
      final oldCount = reverse ? hunk.newCount : hunk.oldCount;
      final newStart = reverse ? hunk.oldStart : hunk.newStart;
      final newCount = reverse ? hunk.oldCount : hunk.newCount;
      // `git apply` refuses a hunk without context lines unless it matches the
      // whole file. Keep Git's context checks enabled.
      final hasContext = hunk.lines.any((_EmitLine line) => line.prefix == ' ');
      if (!hasContext) {
        // Reverse apply matches the patch's new side, forward the old side.
        final matchStart = reverse ? newStart : oldStart;
        final matchCount = reverse ? newCount : oldCount;
        final coversTop = matchCount == 0 ? matchStart == 0 : matchStart == 1;
        if (emitted.length != 1 || !coversTop) {
          throw const FormatException(
            'selection needs --unidiff-zero: no context lines',
          );
        }
      }
      out.writeln(
        '@@ -$oldStart,$oldCount +$newStart,$newCount @@'
        '${hunk.section}',
      );
      for (final line in hunk.lines) {
        final prefix = reverse ? _flipPrefix(line.prefix) : line.prefix;
        out.writeln('$prefix${line.content}');
        if (line.noNewline) out.writeln(_noNewlineMarker);
      }
    }
    return out.toString();
  }
}

const String _noNewlineMarker = '\\ No newline at end of file';

String _flipPrefix(String prefix) {
  if (prefix == '+') return '-';
  if (prefix == '-') return '+';
  return prefix;
}

class _EmitLine {
  const _EmitLine(this.prefix, this.content, this.noNewline);

  final String prefix;
  final String content;
  final bool noNewline;
}

class _EmittedHunk {
  const _EmittedHunk({
    required this.oldStart,
    required this.oldCount,
    required this.newStart,
    required this.newCount,
    required this.section,
    required this.lines,
  });

  final int oldStart;
  final int oldCount;
  final int newStart;
  final int newCount;
  final String section;
  final List<_EmitLine> lines;
}

/// Turns a hunk into the lines the rebuilt patch keeps.
///
/// [mirrored] swaps `+`/`-` first so an unstage build works on the reversed
/// view; the result is flipped back by [GitPatch._render].
List<_EmitLine> _emitHunkLines(
  GitPatchHunk hunk,
  Set<int> selected, {
  required bool mirrored,
}) {
  final out = <_EmitLine>[];
  for (final line in hunk.lines) {
    final marker = line.text[0];
    final content = line.text.substring(1);
    final prefix = mirrored ? _flipPrefix(marker) : marker;
    switch (prefix) {
      case ' ':
        out.add(_EmitLine(' ', content, line.noNewline));
      case '-':
        out.add(
          _EmitLine(
            selected.contains(line.id) ? '-' : ' ',
            content,
            line.noNewline,
          ),
        );
      case '+':
        if (selected.contains(line.id)) {
          out.add(_EmitLine('+', content, line.noNewline));
        }
      default:
        throw FormatException('unexpected diff line: ${line.text}');
    }
  }
  _validateNoNewlineMarkers(out);
  return out;
}

/// A `\ No newline` marker is only meaningful on the last old/new side line.
void _validateNoNewlineMarkers(List<_EmitLine> lines) {
  const message = 'selection cannot be expressed: missing final newline';
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (!line.noNewline) continue;
    if (line.prefix == '-') {
      // The old side ends here, so only added new-side lines may follow.
      for (var j = i + 1; j < lines.length; j++) {
        if (lines[j].prefix != '+') throw const FormatException(message);
      }
    } else if (i != lines.length - 1) {
      throw const FormatException(message);
    }
  }
}

// ---------------------------------------------------------------------------
// Parsing
// ---------------------------------------------------------------------------

final RegExp _hunkHeaderPattern = RegExp(
  r'^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@(.*)$',
);
final RegExp _indexPattern = RegExp(
  r'^index ([0-9a-fA-F]+)\.\.([0-9a-fA-F]+)(?: (\d{6}))?$',
);
final RegExp _controlChars = RegExp(r'[\x00-\x1f\x7f]');

class _RawHunkLine {
  _RawHunkLine(this.text, this.selectable);

  final String text;
  final bool selectable;
  bool noNewline = false;
}

class _HunkParseResult {
  _HunkParseResult.ok(this.hunk, this.next, this.nextId) : error = null;

  _HunkParseResult.failure(this.error) : hunk = null, next = 0, nextId = 0;

  final GitPatchHunk? hunk;
  final int next;
  final int nextId;
  final String? error;
}

GitPatch _unsupportedPatch(String reason) =>
    GitPatch._(const <GitPatchHunk>[], false, reason, null, null, null);

GitPatch _parseGitPatch(String diff) {
  final lines = _normalizeDiffLines(diff);
  if (lines.isEmpty) return _unsupportedPatch('empty diff');

  String? diffHeader;
  String? oldHeader;
  String? newHeader;
  final hunks = <GitPatchHunk>[];
  var supported = true;
  var reason = '';

  void reject(String why) {
    if (!supported) return;
    supported = false;
    reason = why;
  }

  var sections = 0;
  var nextId = 0;
  var i = 0;
  while (i < lines.length) {
    final line = lines[i];
    if (line.isEmpty) {
      i++;
      continue;
    }
    if (line.startsWith('diff --')) {
      sections++;
      if (sections > 1) {
        reject('multiple files in one patch');
        break;
      }
      if (!line.startsWith('diff --git ')) {
        reject('combined diff');
        break;
      }
      if (_controlChars.hasMatch(line)) {
        reject('control characters in file header');
        break;
      }
      if (!_samePaths(line.substring('diff --git '.length))) {
        reject('rename or copy between different paths');
      }
      diffHeader = line;
      i++;
      continue;
    }
    if (line.startsWith('@@')) {
      final parsed = _parseHunk(lines, i, nextId);
      if (parsed.hunk == null) {
        reject(parsed.error ?? 'unsupported hunk');
        break;
      }
      hunks.add(parsed.hunk!);
      nextId = parsed.nextId;
      i = parsed.next;
      continue;
    }
    if (line.startsWith('--- ') || line.startsWith('+++ ')) {
      // Git emits a TAB delimiter after an unquoted path containing spaces.
      // Preserve it for git apply, but reject controls inside the path.
      final path = line.endsWith('\t')
          ? line.substring(0, line.length - 1)
          : line;
      if (_controlChars.hasMatch(path)) {
        reject('control characters in file header');
        break;
      }
      if (line.trimRight() == '--- /dev/null' ||
          line.trimRight() == '+++ /dev/null') {
        reject('new or deleted file');
      }
      if (line.startsWith('--- ')) {
        if (oldHeader != null) {
          reject('repeated file header');
          break;
        }
        oldHeader = line;
      } else {
        if (newHeader != null) {
          reject('repeated file header');
          break;
        }
        newHeader = line;
      }
      i++;
      continue;
    }
    final indexMatch = _indexPattern.firstMatch(line);
    if (indexMatch != null) {
      final mode = indexMatch.group(3);
      if (mode == '160000') reject('submodule');
      if (mode == '120000') reject('symlink');
      i++;
      continue;
    }
    if (line.startsWith('Binary files ') ||
        line.startsWith('GIT binary patch') ||
        line.startsWith('literal ') ||
        line.startsWith('delta ')) {
      reject('binary diff');
      i++;
      continue;
    }
    if (line.startsWith('old mode ') ||
        line.startsWith('new mode ') ||
        line.startsWith('new file mode ') ||
        line.startsWith('deleted file mode ')) {
      reject('mode change is not supported');
      i++;
      continue;
    }
    if (line.startsWith('similarity index ') ||
        line.startsWith('dissimilarity index ') ||
        line.startsWith('rename from ') ||
        line.startsWith('rename to ') ||
        line.startsWith('copy from ') ||
        line.startsWith('copy to ')) {
      reject('rename or copy is not supported');
      i++;
      continue;
    }
    reject('unexpected diff line');
    break;
  }

  if (supported) {
    if (oldHeader == null || newHeader == null) {
      reject('missing file headers');
    } else if (hunks.isEmpty) {
      reject('no hunks');
    } else if (hunks.any(_mentionsSubmodule)) {
      reject('submodule');
    }
  }

  return GitPatch._(
    List<GitPatchHunk>.unmodifiable(hunks),
    supported,
    reason,
    diffHeader,
    oldHeader,
    newHeader,
  );
}

bool _mentionsSubmodule(GitPatchHunk hunk) => hunk.lines.any(
  (GitPatchLine line) => line.text.contains('Subproject commit '),
);

/// Splits a diff into lines and drops terminators that belong to the patch.
List<String> _normalizeDiffLines(String diff) {
  if (diff.isEmpty) return const <String>[];
  final parts = diff.split('\n');
  if (parts.isNotEmpty && parts.last.isEmpty) parts.removeLast();
  final structural = parts
      .where(
        (String line) =>
            line.startsWith('diff --git ') ||
            line.startsWith('index ') ||
            line.startsWith('@@') ||
            line.startsWith('--- ') ||
            line.startsWith('+++ '),
      )
      .toList(growable: false);
  // A CRLF-terminated patch puts `\r` after every structural line; content CRs
  // of a CRLF file stay part of the line text and are never stripped.
  final crlfPatch =
      structural.isNotEmpty &&
      structural.every((String line) => line.endsWith('\r'));
  if (!crlfPatch) return parts;
  return <String>[
    for (final line in parts)
      line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
  ];
}

/// True when `diff --git` names the same path on both sides.
bool _samePaths(String rest) {
  if (rest.startsWith('"')) return true;
  if (!rest.startsWith('a/')) return false;
  final split = rest.length ~/ 2;
  if (!rest.startsWith(' b/', split)) return false;
  return rest.substring(2, split) == rest.substring(split + 3);
}

String _sanitizeSection(String raw) => raw.replaceAll(_controlChars, ' ');

_HunkParseResult _parseHunk(List<String> lines, int start, int nextId) {
  final match = _hunkHeaderPattern.firstMatch(lines[start]);
  if (match == null) {
    return _HunkParseResult.failure('combined or malformed hunk header');
  }
  final oldStart = int.parse(match.group(1)!);
  final oldCount = match.group(2) == null ? 1 : int.parse(match.group(2)!);
  final newStart = int.parse(match.group(3)!);
  final newCount = match.group(4) == null ? 1 : int.parse(match.group(4)!);
  final section = _sanitizeSection(match.group(5) ?? '');

  final raw = <_RawHunkLine>[];
  var oldSeen = 0;
  var newSeen = 0;
  var i = start + 1;

  bool attachMarker() {
    if (raw.isEmpty) return false;
    raw.last.noNewline = true;
    return true;
  }

  while (i < lines.length && (oldSeen < oldCount || newSeen < newCount)) {
    final line = lines[i];
    if (line.startsWith('\\')) {
      if (!attachMarker()) {
        return _HunkParseResult.failure('stray no-newline marker');
      }
      i++;
      continue;
    }
    // Some tools strip the single space of an empty context line.
    final text = line.isEmpty ? ' ' : line;
    final marker = text[0];
    if (marker == ' ') {
      oldSeen++;
      newSeen++;
    } else if (marker == '-') {
      oldSeen++;
    } else if (marker == '+') {
      newSeen++;
    } else {
      return _HunkParseResult.failure('unexpected line inside hunk');
    }
    raw.add(_RawHunkLine(text, marker != ' '));
    i++;
  }
  while (i < lines.length && lines[i].startsWith('\\')) {
    if (!attachMarker()) {
      return _HunkParseResult.failure('stray no-newline marker');
    }
    i++;
  }
  if (oldSeen != oldCount || newSeen != newCount) {
    return _HunkParseResult.failure('hunk body does not match its header');
  }

  final hunkLines = <GitPatchLine>[];
  for (final entry in raw) {
    hunkLines.add(
      GitPatchLine(
        id: nextId++,
        text: entry.text,
        selectable: entry.selectable,
        noNewline: entry.noNewline,
      ),
    );
  }
  return _HunkParseResult.ok(
    GitPatchHunk(
      header: lines[start],
      lines: List<GitPatchLine>.unmodifiable(hunkLines),
      oldStart: oldStart,
      oldCount: oldCount,
      newStart: newStart,
      newCount: newCount,
      section: section,
    ),
    i,
    nextId,
  );
}
