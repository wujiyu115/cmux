import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_ai_prompt.dart';

const _fileA =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 1;\n'
    '+final value = 2;\n';

const _envFile =
    'diff --git a/.env b/.env\n'
    '--- a/.env\n'
    '+++ b/.env\n'
    '@@ -1,1 +1,1 @@\n'
    '-API=old\n'
    '+API=new-secret-value\n';

const _keyFile =
    'diff --git a/certs/server.key b/certs/server.key\n'
    '--- a/certs/server.key\n'
    '+++ b/certs/server.key\n'
    '@@ -1,1 +1,1 @@\n'
    '-old-key\n'
    '+new-key-material\n';

const _fileB =
    'diff --git a/lib/b.dart b/lib/b.dart\n'
    '--- a/lib/b.dart\n'
    '+++ b/lib/b.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-const b = 1;\n'
    '+const b = 2;\n';

void main() {
  group('GitAiPromptBuilder.isSensitivePath', () {
    test('flags credential files and allows ordinary sources', () {
      expect(GitAiPromptBuilder.isSensitivePath('.env'), isTrue);
      expect(
        GitAiPromptBuilder.isSensitivePath('config/.env.production'),
        isTrue,
      );
      expect(GitAiPromptBuilder.isSensitivePath('keys/server.pem'), isTrue);
      expect(GitAiPromptBuilder.isSensitivePath('certs/tls.key'), isTrue);
      expect(
        GitAiPromptBuilder.isSensitivePath('android/app/upload.jks'),
        isTrue,
      );
      expect(GitAiPromptBuilder.isSensitivePath('config/.npmrc'), isTrue);
      expect(GitAiPromptBuilder.isSensitivePath('home/.ssh/id_rsa'), isTrue);
      expect(
        GitAiPromptBuilder.isSensitivePath('infra/secrets/db.yaml'),
        isTrue,
      );
      expect(GitAiPromptBuilder.isSensitivePath('lib/a.dart'), isFalse);
      expect(
        GitAiPromptBuilder.isSensitivePath('docs/environment.md'),
        isFalse,
      );
      expect(GitAiPromptBuilder.isSensitivePath('lib/keyboard.dart'), isFalse);
    });
  });

  group('GitAiPromptBuilder.build', () {
    test('drops sensitive files and never leaks their diff text', () {
      final prompt = GitAiPromptBuilder.build(
        stagedDiff: '$_fileA$_envFile$_keyFile$_fileB',
      );

      expect(prompt.includedFiles, ['lib/a.dart', 'lib/b.dart']);
      expect(prompt.skippedSensitiveFiles, ['.env', 'certs/server.key']);
      expect(prompt.body, contains('+final value = 2;'));
      expect(prompt.body, contains('+const b = 2;'));
      expect(prompt.body, isNot(contains('new-secret-value')));
      expect(prompt.body, isNot(contains('new-key-material')));
      expect(prompt.body, isNot(contains('.env')));
      expect(prompt.truncated, isFalse);
      expect(prompt.redactedLineCount, 0);
      expect(prompt.previewText, contains(prompt.systemPrompt));
      expect(prompt.previewText, contains(prompt.body));
    });

    test('redacts secret-looking diff lines', () {
      const diff =
          'diff --git a/lib/token.dart b/lib/token.dart\n'
          '--- a/lib/token.dart\n'
          '+++ b/lib/token.dart\n'
          '@@ -1,1 +1,1 @@\n'
          '-const token = "old";\n'
          '+const token = "ghp_0123456789abcdefghij0123456789";\n';

      final prompt = GitAiPromptBuilder.build(stagedDiff: diff);

      expect(prompt.redactedLineCount, 1);
      expect(
        prompt.body,
        isNot(contains('ghp_0123456789abcdefghij0123456789')),
      );
      expect(prompt.body, contains('+[redacted]'));
    });

    test('redacts context and bounds a long file list', () {
      final sample = 'ghp_${'A' * 26}';
      final diff = List.generate(
        70,
        (i) =>
            'diff --git a/file$i b/file$i\n@@ -1 +1 @@\n $sample\n+content\n',
      ).join();
      final prompt = GitAiPromptBuilder.build(stagedDiff: diff, maxChars: 600);
      expect(prompt.truncated, isTrue);
      expect(prompt.body.length, lessThanOrEqualTo(600));
      expect(prompt.body, isNot(contains(sample)));
      expect(prompt.redactedLineCount, 70);
    });

    test('truncates oversized diffs and flags it', () {
      final huge =
          'diff --git a/lib/big.dart b/lib/big.dart\n'
          '--- a/lib/big.dart\n'
          '+++ b/lib/big.dart\n'
          '@@ -1,400 +1,400 @@\n'
          '${List.filled(400, '+line of generated content here').join('\n')}\n';

      final prompt = GitAiPromptBuilder.build(stagedDiff: huge, maxChars: 600);

      expect(prompt.truncated, isTrue);
      expect(prompt.body.length, lessThanOrEqualTo(600));
      expect(prompt.body, contains('[diff truncated to fit the size limit]'));
      expect(prompt.includedFiles, ['lib/big.dart']);
    });

    test('returns an empty body when everything is filtered out', () {
      final prompt = GitAiPromptBuilder.build(stagedDiff: _envFile);
      expect(prompt.body, isEmpty);
      expect(prompt.includedFiles, isEmpty);
      expect(prompt.skippedSensitiveFiles, ['.env']);
    });

    test('flags a source diff that git already truncated', () {
      final prompt = GitAiPromptBuilder.build(
        stagedDiff: '$_fileA\n[diff truncated: 500 more characters]',
      );
      expect(prompt.truncated, isTrue);
    });
  });

  group('GitAiPromptBuilder.normalizeMessage', () {
    test('strips code fences and surrounding whitespace', () {
      const raw = '```text\nfix: correct staged diff preview\n```\n';
      expect(
        GitAiPromptBuilder.normalizeMessage(raw),
        'fix: correct staged diff preview',
      );
    });

    test('keeps plain multi-line messages and caps length', () {
      expect(
        GitAiPromptBuilder.normalizeMessage(
          '  feat: add dialog\n\nBody line\n',
        ),
        'feat: add dialog\n\nBody line',
      );
      expect(
        GitAiPromptBuilder.normalizeMessage('x' * 30, maxChars: 10),
        'x' * 10,
      );
      expect(GitAiPromptBuilder.normalizeMessage('   \n  '), isEmpty);
    });
  });

  test('buildPiArguments disables session, tools and project context', () {
    // Argument safety is asserted in the service test; here we only guard the
    // prompt-side system prompt against shell-hostile characters.
    expect(kGitAiSystemPrompt.contains(r'$'), isFalse);
    expect(kGitAiSystemPrompt.contains('"'), isFalse);
    expect(kGitAiSystemPrompt.contains('%'), isFalse);
  });
}
