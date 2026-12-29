import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_conflict_service.dart';
import 'package:teampilot/services/git/git_conflict_text.dart';

void main() {
  const first =
      '<<<<<<< HEAD\nour\n||||||| base\nold\n=======\ntheir\n>>>>>>> topic\n';
  const last = '<<<<<<< HEAD\n=======\nnew\n>>>>>>> topic';

  test('resolves only the chosen region of a manually edited diff3 buffer', () {
    const input = 'edited 🦋\n${first}middle\n$last';
    final blocks = gitConflictBlocks(input);
    expect(blocks, hasLength(2));
    expect(blocks.last.ours, isEmpty);
    final text = blocks.first.resolve(input, GitConflictChoice.both);
    expect(text, 'edited 🦋\nour\ntheir\nmiddle\n$last');
    expect(
      gitConflictBlocks(text).single.resolve(text, GitConflictChoice.theirs),
      'edited 🦋\nour\ntheir\nmiddle\nnew\n',
    );
    expect(
      blocks.last.resolve(input, GitConflictChoice.ours),
      'edited 🦋\n${first}middle\n',
    );
  });

  test('preserves CRLF, BOM and final newline choice', () {
    final input = utf8.encode('\uFEFF${first.replaceAll('\n', '\r\n')}');
    final doc = GitConflictText.parse(input);
    expect(doc.editor, first);
    expect(doc.result('one\ntwo\r\nthree'), '\uFEFFone\r\ntwo\r\nthree');
    expect(doc.result('one\n'), '\uFEFFone\r\n');
  });

  test('malformed or residual markers cannot be confirmed', () {
    final doc = GitConflictText.parse(utf8.encode(first));
    for (final text in [
      'a\n  <<<<<<<bad',
      '||||||| base',
      '=======',
      '>>>>>>> topic',
      '<<<<<<< HEAD\n$first',
      '<<<<<<< HEAD\n========\n>>>>>>> topic',
    ]) {
      expect(gitConflictBlocks(text), isEmpty);
      expect(() => doc.result(text), throwsA(GitConflictFailure.markers));
    }
  });

  test(
    'rejects binary, oversized and mixed line endings before replacement',
    () {
      final doc = GitConflictText.parse(utf8.encode(first));
      for (final text in ['a\x00b', '\x01', '字' * (gitConflictMaxBytes ~/ 2)]) {
        expect(() => doc.result(text), throwsA(GitConflictFailure.invalidText));
      }
      expect(
        () => GitConflictText.parse(utf8.encode('a\r\n$first')),
        throwsA(GitConflictFailure.unsupported),
      );
      expect(() => GitConflictText.parse([0xff, 0xfe]), throwsFormatException);
    },
  );

  test('only safe relative Git file paths are accepted', () {
    expect(isGitConflictPath('文件/-[one] two.txt'), isTrue);
    for (final name in [
      '',
      '.',
      '..',
      'a/../b',
      '.Git/index',
      'a//b',
      'a/',
      '/absolute',
      r'a\b',
      'a\x00b',
      'CON',
      'C:/file',
      'name:stream',
      'a. /b',
      ':(glob)*',
    ]) {
      expect(isGitConflictPath(name), isFalse, reason: name);
    }
  });
}
