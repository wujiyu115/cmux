/// Guards the Markdown renderer against pathological input.
///
/// Very long single lines and runs of unclosed Markdown delimiters (for
/// example thousands of `[`) make inline parsing and text layout quadratic.
/// [ChatMarkdownSafety.sanitize] keeps the rendered text readable while making
/// the parse linear: long lines are wrapped and excessive delimiters are
/// backslash-escaped (which renders the same literal character).
class ChatMarkdownSafety {
  const ChatMarkdownSafety._();

  static const int defaultMaxLineLength = 1200;
  static const int defaultMaxDelimiterRun = 200;

  static String sanitize(
    String source, {
    int maxLineLength = defaultMaxLineLength,
    int maxDelimiterRun = defaultMaxDelimiterRun,
  }) {
    if (source.isEmpty) return source;
    if (!_mayNeedSanitize(source, maxLineLength, maxDelimiterRun)) {
      return source;
    }
    final lines = source.split('\n');
    final out = StringBuffer();
    String? fence;
    var changed = false;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final fenceMarker = _fenceMarker(line);
      if (fence == null) {
        if (fenceMarker != null) {
          fence = fenceMarker;
          out.write(line);
        } else {
          final cleaned = _sanitizeLine(
            line,
            maxLineLength: maxLineLength,
            maxDelimiterRun: maxDelimiterRun,
          );
          if (!identical(cleaned, line)) changed = true;
          out.write(cleaned);
        }
      } else {
        out.write(line);
        if (fenceMarker != null &&
            fenceMarker[0] == fence[0] &&
            fenceMarker.length >= fence.length) {
          fence = null;
        }
      }
      if (i < lines.length - 1) out.write('\n');
    }
    return changed ? out.toString() : source;
  }

  static bool _mayNeedSanitize(
    String source,
    int maxLineLength,
    int maxDelims,
  ) {
    var lineLength = 0;
    var delimiters = 0;
    for (var i = 0; i < source.length; i++) {
      final code = source.codeUnitAt(i);
      if (code == 0x0A) {
        lineLength = 0;
        continue;
      }
      lineLength++;
      if (lineLength > maxLineLength) return true;
      if (code == 0x5B ||
          code == 0x5D ||
          code == 0x28 ||
          code == 0x29 ||
          code == 0x60 ||
          code == 0x2A ||
          code == 0x5F ||
          code == 0x7E) {
        delimiters++;
        if (delimiters > maxDelims) return true;
      }
    }
    return false;
  }

  static String? _fenceMarker(String line) {
    final trimmed = line.trimLeft();
    if (trimmed.length < 3) return null;
    final first = trimmed.codeUnitAt(0);
    if (first != 0x60 && first != 0x7E) return null;
    var run = 1;
    while (run < trimmed.length && trimmed.codeUnitAt(run) == first) {
      run++;
    }
    if (run < 3) return null;
    return trimmed.substring(0, run);
  }

  static String _sanitizeLine(
    String line, {
    required int maxLineLength,
    required int maxDelimiterRun,
  }) {
    final needsChunk = line.length > maxLineLength;
    final needsEscape = _lineNeedsEscape(line, maxDelimiterRun);
    if (!needsChunk && !needsEscape) return line;

    var openCodeTicks = 0;
    for (var i = 0; i < line.length; i++) {
      if (line.codeUnitAt(i) == 0x60) {
        if (i == 0 || line.codeUnitAt(i - 1) != 0x60) openCodeTicks++;
      }
    }
    final codeBalanced = openCodeTicks.isEven;

    final out = StringBuffer();
    var chunkLength = 0;
    var inCode = false;
    var i = 0;
    while (i < line.length) {
      final char = line[i];
      if (char == '`') {
        var run = 1;
        while (i + run < line.length && line[i + run] == '`') {
          run++;
        }
        if (needsEscape && (run >= 3 || !codeBalanced)) {
          for (var k = 0; k < run; k++) {
            out.write(r'\`');
          }
          chunkLength += run * 2;
        } else {
          out.write(line.substring(i, i + run));
          chunkLength += run;
          if (run == 1) inCode = !inCode;
        }
        i += run;
      } else if (needsEscape && !inCode && _escapable.contains(char)) {
        out.write('\\');
        out.write(char);
        chunkLength += 2;
        i++;
      } else {
        out.write(char);
        chunkLength++;
        i++;
      }
      if (needsChunk && chunkLength >= maxLineLength && i < line.length) {
        out.write('\n');
        chunkLength = 0;
      }
    }
    return out.toString();
  }

  static bool _lineNeedsEscape(String line, int maxDelimiterRun) {
    var delimiters = 0;
    var backticks = 0;
    for (var i = 0; i < line.length; i++) {
      final code = line.codeUnitAt(i);
      if (code == 0x5B ||
          code == 0x5D ||
          code == 0x28 ||
          code == 0x29 ||
          code == 0x60 ||
          code == 0x2A ||
          code == 0x5F ||
          code == 0x7E) {
        delimiters++;
        if (code == 0x60) backticks++;
        if (delimiters > maxDelimiterRun) return true;
      }
    }
    return backticks > maxDelimiterRun;
  }

  static const _escapable = {'[', ']', '(', ')', '*', '_', '~'};
}
