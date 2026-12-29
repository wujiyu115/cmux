import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_ai_prompt.dart';
import 'package:teampilot/services/git/git_ai_service.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_inspect_review.dart';
import 'package:teampilot/services/git/git_inspect_service.dart';
import 'package:teampilot/services/git/git_service.dart';

const _diff =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 1;\n'
    '+final value = 2;\n';

const _unstagedDiff =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 2;\n'
    '+final value = 3;\n';

const _sensitiveDiff =
    'diff --git a/.env b/.env\n'
    '--- a/.env\n'
    '+++ b/.env\n'
    '@@ -1,1 +1,1 @@\n'
    '-OLD=1\n'
    '+NEW=2\n'
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 1;\n'
    '+final value = 2;\n';

const _redactedDiff =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 1;\n'
    '+final token = AKIAABCDEFGHIJKLMNOP;\n';

const _reviewReply =
    '## Summary\n'
    '- Extracts the value change.\n'
    '\n'
    '## Issues\n'
    '- High: lib/a.dart keeps a hardcoded value.\n'
    '\n'
    '## Suggestions\n'
    '1. Use a named constant.\n';

/// Never runs git; records argv for the unstaged path.
class _FakeGitRunner implements GitCommandRunner {
  final List<List<String>> calls = [];
  GitCommandResult result = const GitCommandResult(
    exitCode: 0,
    stdout: _unstagedDiff,
    stderr: '',
  );

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add(List<String>.of(args));
    return result;
  }
}

/// Never runs git; staged diff is served from a field.
class _FakeGitService extends GitService {
  _FakeGitService({super.runner});

  String staged = _diff;
  int stagedMaxChars = 0;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<String> stagedDiff(String dir, {int maxChars = 12000}) async {
    stagedMaxChars = maxChars;
    return staged;
  }
}

class _PiCall {
  _PiCall({
    required this.executable,
    required this.arguments,
    required this.stdinText,
  });

  final String executable;
  final List<String> arguments;
  final String stdinText;
}

/// Never spawns a real Pi process.
class _FakePiRunner implements GitAiProcessRunner {
  final List<_PiCall> calls = [];
  GitAiProcessOutcome outcome = const GitAiProcessOutcome(
    exitCode: 0,
    stdout: _reviewReply,
    stderr: '',
  );

  @override
  Future<GitAiProcessOutcome> run({
    required String executable,
    required List<String> arguments,
    required String stdinText,
    required Duration timeout,
    required GitAiCancelToken cancelToken,
  }) async {
    calls.add(
      _PiCall(
        executable: executable,
        arguments: List<String>.of(arguments),
        stdinText: stdinText,
      ),
    );
    return outcome;
  }
}

void main() {
  late _FakeGitRunner gitRunner;
  late _FakeGitService git;
  late _FakePiRunner piRunner;
  late GitInspectService service;

  GitInspectService build({
    int maxPromptChars = GitAiPromptBuilder.defaultMaxChars,
  }) {
    return GitInspectService(
      gitService: git,
      maxPromptChars: maxPromptChars,
      aiService: GitAiService(
        gitService: git,
        runner: piRunner,
        piLocator: () async => '/usr/local/bin/pi',
        timeout: const Duration(seconds: 5),
      ),
    );
  }

  setUp(() {
    gitRunner = _FakeGitRunner();
    git = _FakeGitService(runner: gitRunner);
    piRunner = _FakePiRunner();
    service = build();
  });

  group('loadPreview', () {
    test('retargets the commit prompt to a read-only review', () async {
      final preview = await service.loadPreview(
        '/repo',
        GitInspectScope.staged,
      );

      expect(preview.scope, GitInspectScope.staged);
      expect(preview.rawDiff, _diff);
      expect(preview.prompt.systemPrompt, kGitInspectSystemPrompt);
      expect(preview.prompt.systemPrompt, contains('Never edit files'));
      expect(preview.prompt.body, contains('Review the changes below'));
      expect(preview.prompt.body, isNot(contains('commit message')));
      expect(preview.prompt.body, contains('Changed files:'));
      expect(preview.prompt.body, contains('- lib/a.dart'));
      expect(preview.prompt.body, contains('Diff:'));
      expect(preview.prompt.body, contains('+final value = 2;'));
      expect(preview.prompt.includedFiles, ['lib/a.dart']);
      expect(preview.prompt.skippedSensitiveFiles, isEmpty);
      expect(preview.prompt.truncated, isFalse);
      expect(preview.prompt.redactedLineCount, 0);
      expect(piRunner.calls, isEmpty);
    });

    test('drops sensitive files and redacts secret-looking lines', () async {
      git.staged = _sensitiveDiff;
      final filtered = await service.loadPreview(
        '/repo',
        GitInspectScope.staged,
      );
      expect(filtered.prompt.includedFiles, ['lib/a.dart']);
      expect(filtered.prompt.skippedSensitiveFiles, ['.env']);
      expect(filtered.prompt.body, isNot(contains('+NEW=2')));

      git.staged = _redactedDiff;
      final redacted = await service.loadPreview(
        '/repo',
        GitInspectScope.staged,
      );
      expect(redacted.prompt.redactedLineCount, greaterThan(0));
      expect(redacted.prompt.body, isNot(contains('AKIAABCDEFGHIJKLMNOP')));
      expect(redacted.prompt.body, contains('[redacted]'));
    });

    test('caps the prompt to the configured size limit', () async {
      final longLine = 'x' * 600;
      git.staged =
          'diff --git a/lib/a.dart b/lib/a.dart\n'
          '--- a/lib/a.dart\n'
          '+++ b/lib/a.dart\n'
          '@@ -1,1 +1,1 @@\n'
          '+$longLine\n';
      final limited = build(maxPromptChars: 700);
      final preview = await limited.loadPreview(
        '/repo',
        GitInspectScope.staged,
      );
      expect(preview.prompt.truncated, isTrue);
      expect(preview.prompt.body.length, lessThanOrEqualTo(700));
      expect(preview.prompt.body, contains('Review the changes below'));
    });

    test('fails with noChanges when the diff is empty', () async {
      git.staged = '';
      expect(
        () => service.loadPreview('/repo', GitInspectScope.staged),
        throwsA(
          isA<GitInspectException>().having(
            (e) => e.failure,
            'failure',
            GitInspectFailure.noChanges,
          ),
        ),
      );
    });

    test('fails with allFiltered when only sensitive files changed', () async {
      git.staged =
          'diff --git a/.env b/.env\n'
          '--- a/.env\n'
          '+++ b/.env\n'
          '@@ -1,1 +1,1 @@\n'
          '-OLD=1\n'
          '+NEW=2\n';
      expect(
        () => service.loadPreview('/repo', GitInspectScope.staged),
        throwsA(
          isA<GitInspectException>().having(
            (e) => e.failure,
            'failure',
            GitInspectFailure.allFiltered,
          ),
        ),
      );
    });

    test('reads unstaged tracked diff through explicit argv', () async {
      final preview = await service.loadPreview(
        '/repo',
        GitInspectScope.unstaged,
      );
      expect(gitRunner.calls, hasLength(1));
      expect(gitRunner.calls.single, GitInspectService.unstagedDiffArguments);
      expect(gitRunner.calls.single, isNot(contains('--cached')));
      expect(gitRunner.calls.single.first, 'diff');
      expect(preview.rawDiff, _unstagedDiff);
      expect(preview.prompt.body, contains('+final value = 3;'));
    });

    test('fails with unreadable when git diff exits non-zero', () async {
      gitRunner.result = const GitCommandResult(
        exitCode: 128,
        stdout: '',
        stderr: 'fatal: not a git repository',
      );
      expect(
        () => service.loadPreview('/repo', GitInspectScope.unstaged),
        throwsA(
          isA<GitInspectException>().having(
            (e) => e.failure,
            'failure',
            GitInspectFailure.unreadable,
          ),
        ),
      );
    });

    test('detects stale changes against the raw diff', () async {
      final preview = await service.loadPreview(
        '/repo',
        GitInspectScope.staged,
      );
      expect(preview.isStaleAgainst(_diff), isFalse);
      expect(preview.isStaleAgainst(_unstagedDiff), isTrue);
    });
  });

  group('generate', () {
    test('sends the preview through stdin and parses the review', () async {
      final preview = await service.loadPreview(
        '/repo',
        GitInspectScope.staged,
      );
      final review = await service.generate(
        preview.prompt,
        cancelToken: GitAiCancelToken(),
      );

      expect(piRunner.calls, hasLength(1));
      final call = piRunner.calls.single;
      expect(call.executable, '/usr/local/bin/pi');
      expect(call.arguments, contains('--no-tools'));
      expect(call.arguments, contains('--no-session'));
      expect(call.arguments, contains(kGitInspectSystemPrompt));
      expect(call.arguments.join(' '), isNot(contains('diff --git')));
      expect(call.stdinText, contains('+final value = 2;'));

      expect(review.isEmpty, isFalse);
      expect(review.sections.map((s) => s.title).toList(), [
        'Summary',
        'Issues',
        'Suggestions',
      ]);
      expect(review.sections[1].blocks.single.kind, GitInspectBlockKind.bullet);
      expect(
        review.sections[1].blocks.single.text,
        'High: lib/a.dart keeps a hardcoded value.',
      );
      expect(review.plainText, contains('## Issues'));
    });

    test('maps cancel, empty and failed outcomes', () async {
      final preview = await service.loadPreview(
        '/repo',
        GitInspectScope.staged,
      );

      piRunner.outcome = const GitAiProcessOutcome(cancelled: true);
      await expectLater(
        service.generate(preview.prompt, cancelToken: GitAiCancelToken()),
        throwsA(
          isA<GitInspectException>().having(
            (e) => e.failure,
            'failure',
            GitInspectFailure.cancelled,
          ),
        ),
      );

      piRunner.outcome = const GitAiProcessOutcome(exitCode: 0, stdout: '  \n');
      await expectLater(
        service.generate(preview.prompt, cancelToken: GitAiCancelToken()),
        throwsA(
          isA<GitInspectException>().having(
            (e) => e.failure,
            'failure',
            GitInspectFailure.emptyResponse,
          ),
        ),
      );

      piRunner.outcome = const GitAiProcessOutcome(
        exitCode: 1,
        stdout: '',
        stderr: 'boom',
      );
      await expectLater(
        service.generate(preview.prompt, cancelToken: GitAiCancelToken()),
        throwsA(
          isA<GitInspectException>().having(
            (e) => e.failure,
            'failure',
            GitInspectFailure.failed,
          ),
        ),
      );
    });

    test('refuses to start when the dialog is no longer active', () async {
      final preview = await service.loadPreview(
        '/repo',
        GitInspectScope.staged,
      );
      await expectLater(
        service.generate(
          preview.prompt,
          cancelToken: GitAiCancelToken(),
          active: () => false,
        ),
        throwsA(
          isA<GitInspectException>().having(
            (e) => e.failure,
            'failure',
            GitInspectFailure.repoChanged,
          ),
        ),
      );
      expect(piRunner.calls, isEmpty);
    });
  });
}
