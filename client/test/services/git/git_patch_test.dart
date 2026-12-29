import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_patch.dart';

/// Single hunk replacement (`b` -> `B`) with one line of context each side.
const String _replaceDiff =
    'diff --git a/f.txt b/f.txt\n'
    'index 1111111..2222222 100644\n'
    '--- a/f.txt\n'
    '+++ b/f.txt\n'
    '@@ -1,3 +1,3 @@\n'
    ' a\n'
    '-b\n'
    '+B\n'
    ' c\n';

/// Two hunks, the second one carrying git's function context.
const String _twoHunkDiff =
    'diff --git a/f.txt b/f.txt\n'
    '--- a/f.txt\n'
    '+++ b/f.txt\n'
    '@@ -1,3 +1,3 @@\n'
    ' a\n'
    '-b\n'
    '+B\n'
    ' c\n'
    '@@ -10,3 +10,3 @@ fn main()\n'
    ' x\n'
    '-y\n'
    '+Y\n'
    ' z\n';

/// Mixed additions and deletions in one hunk.
const String _mixedDiff =
    'diff --git a/m.txt b/m.txt\n'
    '--- a/m.txt\n'
    '+++ b/m.txt\n'
    '@@ -1,4 +1,4 @@\n'
    ' keep\n'
    '-old1\n'
    '-old2\n'
    '+new1\n'
    '+new2\n'
    ' tail\n';

/// CRLF file content: the `\r` belongs to the line text.
const String _crlfDiff =
    'diff --git a/c.txt b/c.txt\n'
    '--- a/c.txt\n'
    '+++ b/c.txt\n'
    '@@ -1,3 +1,3 @@\n'
    ' c1\r\n'
    '-c2\r\n'
    '+C2\r\n'
    ' c3\r\n';

/// CRLF-terminated patch document over a LF file.
const String _crlfPatchDocument =
    'diff --git a/f.txt b/f.txt\r\n'
    '--- a/f.txt\r\n'
    '+++ b/f.txt\r\n'
    '@@ -1,3 +1,3 @@\r\n'
    ' a\r\n'
    '-b\r\n'
    '+B\r\n'
    ' c\r\n';

/// Last line has no trailing newline on both sides.
const String _noNewlineDiff =
    'diff --git a/f.txt b/f.txt\n'
    '--- a/f.txt\n'
    '+++ b/f.txt\n'
    '@@ -1,2 +1,2 @@\n'
    ' a\n'
    '-b\n'
    '\\ No newline at end of file\n'
    '+B\n'
    '\\ No newline at end of file\n';

/// Pure insertion into an empty file.
const String _newContentDiff =
    'diff --git a/f.txt b/f.txt\n'
    '--- a/f.txt\n'
    '+++ b/f.txt\n'
    '@@ -0,0 +1,2 @@\n'
    '+one\n'
    '+two\n';

int _idOf(GitPatch patch, String text) => patch.hunks
    .expand((GitPatchHunk hunk) => hunk.lines)
    .firstWhere((GitPatchLine line) => line.text == text)
    .id;

void main() {
  group('GitPatch.parse', () {
    test('reads hunks, headers and line ids', () {
      final patch = GitPatch.parse(_twoHunkDiff);
      expect(patch.supported, isTrue);
      expect(patch.unsupportedReason, isEmpty);
      expect(patch.hunks, hasLength(2));
      expect(patch.hunks.first.header, '@@ -1,3 +1,3 @@');
      expect(patch.hunks.last.header, '@@ -10,3 +10,3 @@ fn main()');
      expect(patch.hunks.last.section, ' fn main()');
      expect(patch.hunks.first.oldStart, 1);
      expect(patch.hunks.first.newCount, 3);

      final ids = <int>[];
      for (final hunk in patch.hunks) {
        for (final line in hunk.lines) {
          ids.add(line.id);
        }
      }
      expect(ids, [0, 1, 2, 3, 4, 5, 6, 7]);
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('keeps the +/-/space prefix and marks only +/- selectable', () {
      final patch = GitPatch.parse(_replaceDiff);
      final lines = patch.hunks.single.lines;
      expect(lines.map((GitPatchLine line) => line.text), [
        ' a',
        '-b',
        '+B',
        ' c',
      ]);
      expect(lines.map((GitPatchLine line) => line.selectable), [
        false,
        true,
        true,
        false,
      ]);
      expect(lines[1].isDeletion, isTrue);
      expect(lines[2].isAddition, isTrue);
      expect(lines[0].isContext, isTrue);
      expect(patch.selectableIds, {1, 2});
    });

    test('empty input is unsupported instead of throwing', () {
      expect(GitPatch.parse('').supported, isFalse);
      expect(GitPatch.parse('\n').supported, isFalse);
      expect(GitPatch.parse('not a diff at all').supported, isFalse);
    });

    test('rejects binary, rename, mode, new/deleted, submodule, symlink', () {
      final binary = GitPatch.parse(
        'diff --git a/i.png b/i.png\n'
        'index 1111111..2222222 100644\n'
        'Binary files a/i.png and b/i.png differ\n',
      );
      expect(binary.supported, isFalse);

      final gitBinary = GitPatch.parse(
        'diff --git a/i.png b/i.png\n'
        'index 1111111..2222222 100644\n'
        'GIT binary patch\n'
        'literal 12\n',
      );
      expect(gitBinary.supported, isFalse);

      final rename = GitPatch.parse(
        'diff --git a/a.txt b/b.txt\n'
        'similarity index 100%\n'
        'rename from a.txt\n'
        'rename to b.txt\n',
      );
      expect(rename.supported, isFalse);

      final modeOnly = GitPatch.parse(
        'diff --git a/f.txt b/f.txt\n'
        'old mode 100644\n'
        'new mode 100755\n',
      );
      expect(modeOnly.supported, isFalse);

      final added = GitPatch.parse(
        'diff --git a/n.txt b/n.txt\n'
        'new file mode 100644\n'
        'index 0000000..2222222\n'
        '--- /dev/null\n'
        '+++ b/n.txt\n'
        '@@ -0,0 +1 @@\n'
        '+hi\n',
      );
      expect(added.supported, isFalse);

      final deleted = GitPatch.parse(
        'diff --git a/d.txt b/d.txt\n'
        'deleted file mode 100644\n'
        'index 1111111..0000000\n'
        '--- a/d.txt\n'
        '+++ /dev/null\n'
        '@@ -1 +0,0 @@\n'
        '-hi\n',
      );
      expect(deleted.supported, isFalse);

      final submodule = GitPatch.parse(
        'diff --git a/sub b/sub\n'
        'index 1111111..2222222 160000\n'
        '--- a/sub\n'
        '+++ b/sub\n'
        '@@ -1 +1 @@\n'
        '-Subproject commit 1111111\n'
        '+Subproject commit 2222222\n',
      );
      expect(submodule.supported, isFalse);

      final symlink = GitPatch.parse(
        'diff --git a/l b/l\n'
        'index 1111111..2222222 120000\n'
        '--- a/l\n'
        '+++ b/l\n'
        '@@ -1 +1 @@\n'
        '-target\n'
        '+other\n',
      );
      expect(symlink.supported, isFalse);
    });

    test('rejects combined, multi-file and truncated diffs', () {
      final combined = GitPatch.parse(
        'diff --cc f.txt\n'
        'index 1111111,2222222..3333333\n'
        '--- a/f.txt\n'
        '+++ b/f.txt\n'
        '@@@ -1,1 -1,1 +1,1 @@@\n'
        '++merged\n',
      );
      expect(combined.supported, isFalse);

      final multiFile = GitPatch.parse(
        '$_replaceDiff'
        'diff --git a/g.txt b/g.txt\n'
        '--- a/g.txt\n'
        '+++ b/g.txt\n'
        '@@ -1 +1 @@\n'
        '-x\n'
        '+y\n',
      );
      expect(multiFile.supported, isFalse);

      final truncated = GitPatch.parse(
        'diff --git a/f.txt b/f.txt\n'
        '--- a/f.txt\n'
        '+++ b/f.txt\n'
        '@@ -1,3 +1,3 @@\n'
        ' a\n'
        '-b\n',
      );
      expect(truncated.supported, isFalse);
    });

    test('unsupported patches refuse to build', () {
      final patch = GitPatch.parse(
        'diff --git a/i.png b/i.png\n'
        'index 1111111..2222222 100644\n'
        'Binary files a/i.png and b/i.png differ\n',
      );
      expect(() => patch.build({0}, unstage: false), throwsFormatException);
    });
  });

  group('GitPatch.build stage', () {
    test('all lines selected reproduces the change without extra headers', () {
      final patch = GitPatch.parse(_replaceDiff);
      final built = patch.build(patch.selectableIds, unstage: false);
      expect(
        built,
        'diff --git a/f.txt b/f.txt\n'
        '--- a/f.txt\n'
        '+++ b/f.txt\n'
        '@@ -1,3 +1,3 @@\n'
        ' a\n'
        '-b\n'
        '+B\n'
        ' c\n',
      );
      // Only the allow-listed headers survive; `index` is dropped so a partial
      // patch never claims the full blob ids.
      for (final line in built.split('\n').where((String l) => l.isNotEmpty)) {
        expect(line.startsWith('index '), isFalse, reason: line);
      }
    });

    test(
      'unselected addition is dropped, unselected deletion stays context',
      () {
        final patch = GitPatch.parse(_replaceDiff);
        final addOnly = patch.build({_idOf(patch, '+B')}, unstage: false);
        expect(
          addOnly,
          'diff --git a/f.txt b/f.txt\n'
          '--- a/f.txt\n'
          '+++ b/f.txt\n'
          '@@ -1,3 +1,4 @@\n'
          ' a\n'
          ' b\n'
          '+B\n'
          ' c\n',
        );

        final deleteOnly = patch.build({_idOf(patch, '-b')}, unstage: false);
        expect(
          deleteOnly,
          'diff --git a/f.txt b/f.txt\n'
          '--- a/f.txt\n'
          '+++ b/f.txt\n'
          '@@ -1,3 +1,2 @@\n'
          ' a\n'
          '-b\n'
          ' c\n',
        );
      },
    );

    test('mixed additions and deletions keep every unselected line', () {
      final patch = GitPatch.parse(_mixedDiff);
      final keepFirst = patch.build({_idOf(patch, '+new1')}, unstage: false);
      expect(
        keepFirst,
        'diff --git a/m.txt b/m.txt\n'
        '--- a/m.txt\n'
        '+++ b/m.txt\n'
        '@@ -1,4 +1,5 @@\n'
        ' keep\n'
        ' old1\n'
        ' old2\n'
        '+new1\n'
        ' tail\n',
      );

      final dropOld = patch.build({
        _idOf(patch, '-old1'),
        _idOf(patch, '+new2'),
      }, unstage: false);
      expect(
        dropOld,
        'diff --git a/m.txt b/m.txt\n'
        '--- a/m.txt\n'
        '+++ b/m.txt\n'
        '@@ -1,4 +1,4 @@\n'
        ' keep\n'
        '-old1\n'
        ' old2\n'
        '+new2\n'
        ' tail\n',
      );
    });

    test(
      'hunks without selection disappear and later starts are recomputed',
      () {
        final patch = GitPatch.parse(_twoHunkDiff);
        final onlySecond = patch.build({_idOf(patch, '-y')}, unstage: false);
        expect(
          onlySecond,
          'diff --git a/f.txt b/f.txt\n'
          '--- a/f.txt\n'
          '+++ b/f.txt\n'
          '@@ -10,3 +10,2 @@ fn main()\n'
          ' x\n'
          '-y\n'
          ' z\n',
        );

        final bothAdditions = patch.build({
          _idOf(patch, '+B'),
          _idOf(patch, '+Y'),
        }, unstage: false);
        expect(
          bothAdditions,
          'diff --git a/f.txt b/f.txt\n'
          '--- a/f.txt\n'
          '+++ b/f.txt\n'
          '@@ -1,3 +1,4 @@\n'
          ' a\n'
          ' b\n'
          '+B\n'
          ' c\n'
          '@@ -10,3 +11,4 @@ fn main()\n'
          ' x\n'
          ' y\n'
          '+Y\n'
          ' z\n',
        );
      },
    );

    test('insertion into an empty file keeps the zero start', () {
      final patch = GitPatch.parse(_newContentDiff);
      expect(
        patch.build(patch.selectableIds, unstage: false),
        'diff --git a/f.txt b/f.txt\n'
        '--- a/f.txt\n'
        '+++ b/f.txt\n'
        '@@ -0,0 +1,2 @@\n'
        '+one\n'
        '+two\n',
      );
    });

    test('keeps CRLF content bytes', () {
      final patch = GitPatch.parse(_crlfDiff);
      // The CR is part of the line text, not of the patch formatting.
      expect(patch.hunks.single.lines[2].text, '+C2\r');
      final built = patch.build({_idOf(patch, '+C2\r')}, unstage: false);
      expect(
        built,
        'diff --git a/c.txt b/c.txt\n'
        '--- a/c.txt\n'
        '+++ b/c.txt\n'
        '@@ -1,3 +1,4 @@\n'
        ' c1\r\n'
        ' c2\r\n'
        '+C2\r\n'
        ' c3\r\n',
      );
    });

    test('CRLF terminated patch documents parse like LF ones', () {
      final patch = GitPatch.parse(_crlfPatchDocument);
      expect(patch.supported, isTrue);
      expect(patch.hunks.single.lines.map((GitPatchLine l) => l.text), [
        ' a',
        '-b',
        '+B',
        ' c',
      ]);
      expect(
        patch.build({_idOf(patch, '-b')}, unstage: false),
        'diff --git a/f.txt b/f.txt\n'
        '--- a/f.txt\n'
        '+++ b/f.txt\n'
        '@@ -1,3 +1,2 @@\n'
        ' a\n'
        '-b\n'
        ' c\n',
      );
    });

    test('keeps no-newline markers with their line', () {
      final patch = GitPatch.parse(_noNewlineDiff);
      expect(
        patch.build(patch.selectableIds, unstage: false),
        'diff --git a/f.txt b/f.txt\n'
        '--- a/f.txt\n'
        '+++ b/f.txt\n'
        '@@ -1,2 +1,2 @@\n'
        ' a\n'
        '-b\n'
        '\\ No newline at end of file\n'
        '+B\n'
        '\\ No newline at end of file\n',
      );
      expect(
        patch.build({_idOf(patch, '-b')}, unstage: false),
        'diff --git a/f.txt b/f.txt\n'
        '--- a/f.txt\n'
        '+++ b/f.txt\n'
        '@@ -1,2 +1,1 @@\n'
        ' a\n'
        '-b\n'
        '\\ No newline at end of file\n',
      );
    });

    test('refuses a selection that would break the final newline', () {
      final patch = GitPatch.parse(_noNewlineDiff);
      // Keeping `b` (no newline) and appending `B` cannot be expressed.
      expect(
        () => patch.build({_idOf(patch, '+B')}, unstage: false),
        throwsFormatException,
      );
    });
  });

  group('GitPatch.build unstage', () {
    test('flips prefixes and paths for git apply --reverse', () {
      final patch = GitPatch.parse(_replaceDiff);
      expect(
        patch.build({_idOf(patch, '+B')}, unstage: true),
        'diff --git a/f.txt b/f.txt\n'
        '--- b/f.txt\n'
        '+++ a/f.txt\n'
        '@@ -1,2 +1,3 @@\n'
        ' a\n'
        '+B\n'
        ' c\n',
      );
      expect(
        patch.build({_idOf(patch, '-b')}, unstage: true),
        'diff --git a/f.txt b/f.txt\n'
        '--- b/f.txt\n'
        '+++ a/f.txt\n'
        '@@ -1,4 +1,3 @@\n'
        ' a\n'
        '-b\n'
        ' B\n'
        ' c\n',
      );
      expect(
        patch.build(patch.selectableIds, unstage: true),
        'diff --git a/f.txt b/f.txt\n'
        '--- b/f.txt\n'
        '+++ a/f.txt\n'
        '@@ -1,3 +1,3 @@\n'
        ' a\n'
        '-b\n'
        '+B\n'
        ' c\n',
      );
    });

    test('unstage keeps unselected changes staged across hunks', () {
      final patch = GitPatch.parse(_twoHunkDiff);
      expect(
        patch.build({_idOf(patch, '+B'), _idOf(patch, '+Y')}, unstage: true),
        'diff --git a/f.txt b/f.txt\n'
        '--- b/f.txt\n'
        '+++ a/f.txt\n'
        '@@ -1,2 +1,3 @@\n'
        ' a\n'
        '+B\n'
        ' c\n'
        '@@ -9,2 +10,3 @@ fn main()\n'
        ' x\n'
        '+Y\n'
        ' z\n',
      );
    });

    test('unstage of a deleted line restores it as a deletion', () {
      final patch = GitPatch.parse(_mixedDiff);
      final built = patch.build({
        _idOf(patch, '-old2'),
        _idOf(patch, '+new1'),
      }, unstage: true);
      expect(
        built,
        'diff --git a/m.txt b/m.txt\n'
        '--- b/m.txt\n'
        '+++ a/m.txt\n'
        '@@ -1,4 +1,4 @@\n'
        ' keep\n'
        '-old2\n'
        '+new1\n'
        ' new2\n'
        ' tail\n',
      );
    });
  });

  group('GitPatch.build validation', () {
    test('rejects unknown, non-selectable and empty selections', () {
      final patch = GitPatch.parse(_replaceDiff);
      expect(() => patch.build({99}, unstage: false), throwsFormatException);
      expect(() => patch.build({0}, unstage: false), throwsFormatException);
      expect(() => patch.build({3}, unstage: true), throwsFormatException);
      expect(() => patch.build(<int>{}, unstage: false), throwsFormatException);
    });

    test('never emits headers other than diff/---/+++/@@', () {
      final patch = GitPatch.parse(
        'diff --git a/f.txt b/f.txt\n'
        'index 1111111..2222222 100644\n'
        '--- a/f.txt\n'
        '+++ b/f.txt\n'
        '@@ -1,3 +1,3 @@\n'
        ' a\n'
        '-b\n'
        '+B\n'
        ' c\n',
      );
      final built = patch.build(patch.selectableIds, unstage: true);
      for (final line in built.split('\n').where((String l) => l.isNotEmpty)) {
        expect(
          line.startsWith('diff --git ') ||
              line.startsWith('--- ') ||
              line.startsWith('+++ ') ||
              line.startsWith('@@ ') ||
              line.startsWith(' ') ||
              line.startsWith('+') ||
              line.startsWith('-') ||
              line.startsWith('\\'),
          isTrue,
          reason: 'unexpected patch line: $line',
        );
        expect(line.startsWith('index '), isFalse);
        expect(line.contains('rename'), isFalse);
        expect(line.contains('mode '), isFalse);
      }
    });
  });
}
