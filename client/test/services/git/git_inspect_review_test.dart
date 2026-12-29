import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_inspect_review.dart';

void main() {
  group('GitInspectReviewParser', () {
    test('returns empty for blank output', () {
      expect(GitInspectReviewParser.parse('  \n\n').isEmpty, isTrue);
      expect(GitInspectReviewParser.parse('## Summary\n').isEmpty, isTrue);
    });

    test('splits headings, bullets, numbered items and continuations', () {
      final review = GitInspectReviewParser.parse(
        'Intro paragraph.\n'
        '\n'
        '## Issues\n'
        '- High: first line\n'
        '  continued here\n'
        '* Low: second item\n'
        '1. Numbered step\n'
        '**Suggestions**\n'
        'Plain suggestion.\n',
      );

      expect(review.sections, hasLength(3));
      expect(review.sections[0].title, isNull);
      expect(
        review.sections[0].blocks.single.kind,
        GitInspectBlockKind.paragraph,
      );
      expect(review.sections[0].blocks.single.text, 'Intro paragraph.');

      final issues = review.sections[1];
      expect(issues.title, 'Issues');
      expect(issues.blocks, hasLength(3));
      expect(issues.blocks[0].kind, GitInspectBlockKind.bullet);
      expect(issues.blocks[0].text, 'High: first line continued here');
      expect(issues.blocks[1].text, 'Low: second item');
      expect(issues.blocks[2].kind, GitInspectBlockKind.numbered);
      expect(issues.blocks[2].text, '1. Numbered step');

      final suggestions = review.sections[2];
      expect(suggestions.title, 'Suggestions');
      expect(suggestions.blocks.single.text, 'Plain suggestion.');
    });

    test('keeps fenced code blocks and strips a wrapping fence', () {
      final fenced = GitInspectReviewParser.parse(
        '```markdown\n'
        '## Summary\n'
        '- Looks fine.\n'
        '```\n',
      );
      expect(fenced.sections.single.title, 'Summary');
      expect(fenced.sections.single.blocks.single.text, 'Looks fine.');
      expect(fenced.plainText, isNot(startsWith('```')));

      final withCode = GitInspectReviewParser.parse(
        '## Issues\n'
        '- Problem in code:\n'
        '```dart\n'
        'final x = 1;\n'
        '```\n',
      );
      final blocks = withCode.sections.single.blocks;
      expect(blocks, hasLength(2));
      expect(blocks[1].kind, GitInspectBlockKind.code);
      expect(blocks[1].text, 'final x = 1;');
    });
  });
}
