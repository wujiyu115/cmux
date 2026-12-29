import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/git/git_ai_prompt.dart';
import 'package:teampilot/services/git/git_ai_service.dart';
import 'package:teampilot/services/git/git_service.dart';

const _diff =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 1;\n'
    '+final value = 2;\n';

/// Never spawns git.
class _FakeGitService extends GitService {
  _FakeGitService([this.diffText = _diff]);

  String diffText;
  Object? stagedDiffError;
  int stagedDiffCalls = 0;
  int lastMaxChars = 0;
  final List<String> roots = [];

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<String> stagedDiff(String dir, {int maxChars = 12000}) async {
    stagedDiffCalls += 1;
    lastMaxChars = maxChars;
    roots.add(dir);
    final error = stagedDiffError;
    if (error != null) throw error;
    return diffText;
  }
}

class _RecordedCall {
  _RecordedCall({
    required this.executable,
    required this.arguments,
    required this.stdinText,
    required this.timeout,
  });

  final String executable;
  final List<String> arguments;
  final String stdinText;
  final Duration timeout;
}

/// Never spawns a real Pi process.
class _FakeRunner implements GitAiProcessRunner {
  _FakeRunner({this.outcomeBuilder});

  Future<GitAiProcessOutcome> Function(
    _RecordedCall call,
    GitAiCancelToken token,
  )?
  outcomeBuilder;

  final List<_RecordedCall> calls = [];

  @override
  Future<GitAiProcessOutcome> run({
    required String executable,
    required List<String> arguments,
    required String stdinText,
    required Duration timeout,
    required GitAiCancelToken cancelToken,
  }) async {
    final call = _RecordedCall(
      executable: executable,
      arguments: arguments,
      stdinText: stdinText,
      timeout: timeout,
    );
    calls.add(call);
    final builder = outcomeBuilder;
    if (builder != null) return builder(call, cancelToken);
    return const GitAiProcessOutcome(
      exitCode: 0,
      stdout: 'feat: describe staged change\n',
    );
  }
}

GitAiService _service(
  _FakeGitService git,
  _FakeRunner runner, {
  Future<String?> Function()? piLocator,
}) {
  return GitAiService(
    gitService: git,
    runner: runner,
    piLocator: piLocator ?? () async => '/usr/local/bin/pi',
    timeout: const Duration(seconds: 5),
    maxPromptChars: 2000,
  );
}

void main() {
  test('loadPreview builds the prompt without starting a process', () async {
    final git = _FakeGitService();
    final runner = _FakeRunner();
    final service = _service(git, runner);

    final preview = await service.loadPreview('/repo');

    expect(git.roots, ['/repo']);
    expect(git.lastMaxChars, GitAiPromptBuilder.rawDiffLimit);
    expect(preview.prompt.includedFiles, ['lib/a.dart']);
    expect(preview.prompt.body, contains('+final value = 2;'));
    expect(preview.stagedDiff, _diff);
    expect(runner.calls, isEmpty);
  });

  test('loadPreview maps empty and failing staged diffs', () async {
    final emptyGit = _FakeGitService('   \n');
    await expectLater(
      _service(emptyGit, _FakeRunner()).loadPreview('/repo'),
      throwsA(
        isA<GitAiException>().having(
          (e) => e.failure,
          'failure',
          GitAiFailure.noStagedChanges,
        ),
      ),
    );

    final brokenGit = _FakeGitService()
      ..stagedDiffError = GitException('index locked');
    await expectLater(
      _service(brokenGit, _FakeRunner()).loadPreview('/repo'),
      throwsA(
        isA<GitAiException>().having(
          (e) => e.failure,
          'failure',
          GitAiFailure.failed,
        ),
      ),
    );
  });

  test(
    'loadPreview rejects a diff that only contains sensitive files',
    () async {
      final git = _FakeGitService(
        'diff --git a/.env b/.env\n'
        '--- a/.env\n'
        '+++ b/.env\n'
        '@@ -1 +1 @@\n'
        '-A=1\n'
        '+A=2\n',
      );
      await expectLater(
        _service(git, _FakeRunner()).loadPreview('/repo'),
        throwsA(
          isA<GitAiException>().having(
            (e) => e.failure,
            'failure',
            GitAiFailure.noStagedChanges,
          ),
        ),
      );
    },
  );

  test('generate pipes the prompt on stdin with restricted Pi flags', () async {
    final git = _FakeGitService();
    final runner = _FakeRunner();
    final service = _service(git, runner);
    final preview = await service.loadPreview('/repo');

    final message = await service.generate(
      preview.prompt,
      cancelToken: GitAiCancelToken(),
    );

    expect(message, 'feat: describe staged change');
    expect(runner.calls, hasLength(1));
    final call = runner.calls.single;
    expect(call.executable, '/usr/local/bin/pi');
    expect(call.stdinText, preview.prompt.body);

    for (final flag in const [
      '-p',
      '--no-session',
      '--no-tools',
      '--no-extensions',
      '--no-skills',
      '--no-prompt-templates',
      '--no-themes',
      '--no-context-files',
      '--no-mcp',
    ]) {
      expect(call.arguments, contains(flag), reason: 'missing $flag');
    }
    expect(call.arguments, contains('--mode'));
    expect(call.arguments, contains('text'));
    expect(call.arguments, contains('--system-prompt'));
    expect(call.arguments, contains(kGitAiSystemPrompt));

    // The staged diff must never appear on the command line.
    final argv = call.arguments.join('\n');
    expect(argv, isNot(contains('diff --git')));
    expect(argv, isNot(contains('+final value = 2')));
    expect(argv, isNot(contains('Write a concise git commit message')));
    expect(call.timeout, const Duration(seconds: 5));
  });

  test('generate fails when Pi is not installed', () async {
    final git = _FakeGitService();
    final runner = _FakeRunner();
    final service = _service(git, runner, piLocator: () async => null);
    final preview = await service.loadPreview('/repo');

    await expectLater(
      service.generate(preview.prompt, cancelToken: GitAiCancelToken()),
      throwsA(
        isA<GitAiException>().having(
          (e) => e.failure,
          'failure',
          GitAiFailure.piUnavailable,
        ),
      ),
    );
    expect(runner.calls, isEmpty);
  });

  test('generate maps timeout, cancel, failure and empty output', () async {
    final git = _FakeGitService();
    final preview = await _service(git, _FakeRunner()).loadPreview('/repo');

    Future<GitAiFailure> failureFor(GitAiProcessOutcome outcome) async {
      final runner = _FakeRunner(outcomeBuilder: (_, __) async => outcome);
      final service = _service(git, runner);
      try {
        await service.generate(preview.prompt, cancelToken: GitAiCancelToken());
        fail('expected a GitAiException');
      } on GitAiException catch (error) {
        return error.failure;
      }
    }

    expect(
      await failureFor(const GitAiProcessOutcome(timedOut: true)),
      GitAiFailure.timedOut,
    );
    expect(
      await failureFor(const GitAiProcessOutcome(cancelled: true)),
      GitAiFailure.cancelled,
    );
    expect(
      await failureFor(const GitAiProcessOutcome(exitCode: 2, stderr: 'boom')),
      GitAiFailure.failed,
    );
    expect(
      await failureFor(const GitAiProcessOutcome(exitCode: 0, stdout: '   ')),
      GitAiFailure.emptyResponse,
    );
  });

  test('generate detects cancellation and repository switches', () async {
    final git = _FakeGitService();
    final preview = await _service(git, _FakeRunner()).loadPreview('/repo');

    var active = true;
    final cancellingRunner = _FakeRunner(
      outcomeBuilder: (_, token) async {
        token.cancel();
        return const GitAiProcessOutcome(
          cancelled: true,
          stdout: 'late answer',
        );
      },
    );
    final cancellingService = _service(git, cancellingRunner);
    await expectLater(
      cancellingService.generate(
        preview.prompt,
        cancelToken: GitAiCancelToken(),
        active: () => active,
      ),
      throwsA(
        isA<GitAiException>().having(
          (e) => e.failure,
          'failure',
          GitAiFailure.cancelled,
        ),
      ),
    );

    active = false;
    await expectLater(
      _service(git, _FakeRunner()).generate(
        preview.prompt,
        cancelToken: GitAiCancelToken(),
        active: () => active,
      ),
      throwsA(
        isA<GitAiException>().having(
          (e) => e.failure,
          'failure',
          GitAiFailure.repoChanged,
        ),
      ),
    );
  });
}
