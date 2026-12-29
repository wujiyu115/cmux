// Structured parsing for the read-only AI code review reply.
//
// The reply is untrusted model output. It is parsed into headings, bullets,
// numbered items, paragraphs and fenced code blocks so the dialog can render a
// readable, sectioned result and copy the exact text back. Nothing here
// executes, applies or posts anything.

/// Kind of one block inside a review section.
enum GitInspectBlockKind { paragraph, bullet, numbered, code }

/// One readable block of a review reply.
class GitInspectBlock {
  const GitInspectBlock({required this.kind, required this.text});

  final GitInspectBlockKind kind;
  final String text;
}

/// One titled group of blocks. [title] is null for the leading untitled part.
class GitInspectSection {
  const GitInspectSection({required this.title, required this.blocks});

  final String? title;
  final List<GitInspectBlock> blocks;
}

/// Parsed review. [plainText] is the normalized reply used by "copy".
class GitInspectReview {
  const GitInspectReview({required this.sections, required this.plainText});

  const GitInspectReview.empty() : sections = const [], plainText = '';

  final List<GitInspectSection> sections;
  final String plainText;

  /// True when the reply carried no readable content at all.
  bool get isEmpty => !sections.any((section) => section.blocks.isNotEmpty);
}

/// Pure parser turning raw model output into a [GitInspectReview].
class GitInspectReviewParser {
  const GitInspectReviewParser._();

  /// Hard cap for the rendered review text.
  static const int maxChars = 12000;

  static final RegExp _heading = RegExp(r'^(#{1,6})\s+(.+?)\s*#*\s*$');
  static final RegExp _boldHeading = RegExp(r'^\*\*([^*]+?)\*\*:?\s*$');
  static final RegExp _bullet = RegExp(r'^\s*[-*•]\s+(.*)$');
  static final RegExp _numbered = RegExp(r'^\s*(\d+)[.)]\s+(.*)$');

  static GitInspectReview parse(String raw) {
    var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (text.isEmpty) return const GitInspectReview.empty();
    text = _stripOuterFence(text);
    if (text.length > maxChars) {
      text = text.substring(0, maxChars).trimRight();
    }
    if (text.isEmpty) return const GitInspectReview.empty();

    final sections = <GitInspectSection>[];
    final drafts = <_Draft>[];
    String? title;
    _Draft? open;
    var inCode = false;
    final codeLines = <String>[];

    void flushSection() {
      if (title != null || drafts.isNotEmpty) {
        final blocks = <GitInspectBlock>[];
        for (final draft in drafts) {
          final value = draft.text.trim();
          if (value.isEmpty) continue;
          blocks.add(GitInspectBlock(kind: draft.kind, text: value));
        }
        if (title != null || blocks.isNotEmpty) {
          sections.add(GitInspectSection(title: title, blocks: blocks));
        }
      }
      title = null;
      drafts.clear();
      open = null;
    }

    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (inCode) {
        if (trimmed.startsWith('```')) {
          inCode = false;
          drafts.add(_Draft(GitInspectBlockKind.code, codeLines.join('\n')));
          codeLines.clear();
          open = null;
        } else {
          codeLines.add(line);
        }
        continue;
      }
      if (trimmed.startsWith('```')) {
        inCode = true;
        codeLines.clear();
        open = null;
        continue;
      }
      if (trimmed.isEmpty) {
        open = null;
        continue;
      }
      final heading = _heading.firstMatch(trimmed);
      if (heading != null) {
        flushSection();
        title = heading.group(2)!.trim();
        continue;
      }
      final bold = _boldHeading.firstMatch(trimmed);
      if (bold != null) {
        flushSection();
        title = bold.group(1)!.trim();
        continue;
      }
      final bullet = _bullet.firstMatch(line);
      if (bullet != null) {
        open = _Draft(GitInspectBlockKind.bullet, bullet.group(1)!.trim());
        drafts.add(open!);
        continue;
      }
      final numbered = _numbered.firstMatch(line);
      if (numbered != null) {
        open = _Draft(
          GitInspectBlockKind.numbered,
          '${numbered.group(1)}. ${numbered.group(2)!.trim()}',
        );
        drafts.add(open!);
        continue;
      }
      final current = open;
      if (current != null) {
        current.text = '${current.text} $trimmed';
      } else {
        open = _Draft(GitInspectBlockKind.paragraph, trimmed);
        drafts.add(open!);
      }
    }

    if (inCode && codeLines.any((line) => line.trim().isNotEmpty)) {
      drafts.add(_Draft(GitInspectBlockKind.code, codeLines.join('\n')));
    }
    flushSection();

    return GitInspectReview(
      sections: List.unmodifiable(sections),
      plainText: text,
    );
  }

  static String _stripOuterFence(String text) {
    final lines = text.split('\n');
    if (lines.length < 2) return text;
    if (!lines.first.trim().startsWith('```')) return text;
    if (lines.last.trim() != '```') return text;
    final inner = lines.sublist(1, lines.length - 1).join('\n').trim();
    return inner;
  }
}

class _Draft {
  _Draft(this.kind, this.text);

  final GitInspectBlockKind kind;
  String text;
}
