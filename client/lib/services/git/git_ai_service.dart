// Runs the locally installed Pi CLI to draft a commit message for the staged
// changes of a local repository.
//
// Safety model:
//  * the staged diff only ever travels through the child process' stdin, never
//    through a shell command line (no `sh -c`, no string interpolation),
//  * Pi runs in non-interactive print mode with sessions, tools, extensions,
//    skills, prompt templates, MCP servers and project context files disabled,
//  * the prompt is size-capped and sensitive files / secret-looking lines are
//    stripped before anything is sent,
//  * every run is bounded by a timeout and can be cancelled (the child is
//    killed and awaited),
//  * nothing here writes to git; applying the result is a UI concern.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../cli/cli_tool_locator.dart';
import 'git_ai_prompt.dart';
import 'git_service.dart';

/// Machine-readable failure kinds; the UI maps them to localized copy.
enum GitAiFailure {
  noStagedChanges,
  piUnavailable,
  timedOut,
  cancelled,
  emptyResponse,
  repoChanged,
  failed,
}

class GitAiException implements Exception {
  GitAiException(this.failure, [this.detail]);

  final GitAiFailure failure;
  final String? detail;

  @override
  String toString() => 'GitAiException($failure, $detail)';
}

/// Cooperative cancellation for a running Pi invocation.
class GitAiCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) => _listeners.remove(listener);
}

/// Outcome of one Pi process run.
class GitAiProcessOutcome {
  const GitAiProcessOutcome({
    this.exitCode = 0,
    this.stdout = '',
    this.stderr = '',
    this.timedOut = false,
    this.cancelled = false,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
  final bool timedOut;
  final bool cancelled;
}

/// Injection point for tests: never spawn a real process there.
abstract class GitAiProcessRunner {
  Future<GitAiProcessOutcome> run({
    required String executable,
    required List<String> arguments,
    required String stdinText,
    required Duration timeout,
    required GitAiCancelToken cancelToken,
  });
}

/// Spawns the real Pi executable with the prompt piped to stdin.
class GitAiPiProcessRunner implements GitAiProcessRunner {
  const GitAiPiProcessRunner({this.maxOutputChars = 20000});

  final int maxOutputChars;

  @override
  Future<GitAiProcessOutcome> run({
    required String executable,
    required List<String> arguments,
    required String stdinText,
    required Duration timeout,
    required GitAiCancelToken cancelToken,
  }) async {
    if (cancelToken.isCancelled) {
      return const GitAiProcessOutcome(cancelled: true);
    }

    final Process process;
    try {
      process = await Process.start(
        executable,
        arguments,
        runInShell: _needsShell(executable),
      );
    } on ProcessException catch (error) {
      throw GitAiException(GitAiFailure.piUnavailable, error.message);
    }

    final outSink = _BoundedTextSink(maxOutputChars);
    final errSink = _BoundedTextSink(maxOutputChars);
    final outSub = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(outSink.add, onError: (_) {});
    final errSub = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(errSink.add, onError: (_) {});

    final stdoutDone = outSub.asFuture<void>().catchError((Object _) {});
    final stderrDone = errSub.asFuture<void>().catchError((Object _) {});

    var timedOut = false;
    var cancelled = false;
    void kill() {
      try {
        process.kill();
      } catch (_) {}
    }

    final timer = Timer(timeout, () {
      timedOut = true;
      kill();
    });
    void onCancel() {
      cancelled = true;
      kill();
    }

    cancelToken.addListener(onCancel);
    int exitCode;
    try {
      // Start cancellation before feeding stdin. A hung child may never read it.
      try {
        if (!cancelled) process.stdin.add(utf8.encode(stdinText));
        await process.stdin.close();
      } catch (_) {
        // A process can close the pipe early. Inspect its exit status below.
      }
      exitCode = await process.exitCode.timeout(
        timeout + const Duration(seconds: 5),
        onTimeout: () {
          kill();
          return -1;
        },
      );
    } finally {
      timer.cancel();
      cancelToken.removeListener(onCancel);
    }
    if (cancelToken.isCancelled) cancelled = true;

    await Future.wait([stdoutDone, stderrDone])
        .timeout(const Duration(seconds: 2), onTimeout: () => <void>[]);
    await outSub.cancel();
    await errSub.cancel();

    return GitAiProcessOutcome(
      exitCode: exitCode,
      stdout: outSink.text,
      stderr: errSink.text,
      timedOut: timedOut,
      cancelled: cancelled,
    );
  }

  static bool _needsShell(String executable) {
    if (!Platform.isWindows) return false;
    final lower = executable.toLowerCase();
    return lower.endsWith('.cmd') || lower.endsWith('.bat');
  }
}

class _BoundedTextSink {
  _BoundedTextSink(this.limit);

  final int limit;
  final StringBuffer _buffer = StringBuffer();
  int _length = 0;

  void add(String chunk) {
    if (_length >= limit) return;
    final remaining = limit - _length;
    if (chunk.length <= remaining) {
      _buffer.write(chunk);
      _length += chunk.length;
      return;
    }
    _buffer.write(chunk.substring(0, remaining));
    _length = limit;
  }

  String get text => _buffer.toString();
}

/// Prepared prompt plus the diff it was derived from (used to detect stale
/// staged content before sending or applying).
class GitAiStagedPreview {
  const GitAiStagedPreview({required this.prompt, required this.stagedDiff});

  final GitAiPrompt prompt;

  /// Raw `git diff --cached` output this preview was built from.
  final String stagedDiff;

  bool isStaleAgainst(String currentDiff) => currentDiff != stagedDiff;
}

/// Reads staged changes and asks the local Pi CLI for a commit message.
class GitAiService {
  GitAiService({
    required GitService gitService,
    GitAiProcessRunner runner = const GitAiPiProcessRunner(),
    Future<String?> Function()? piLocator,
    Duration timeout = const Duration(seconds: 90),
    int maxPromptChars = GitAiPromptBuilder.defaultMaxChars,
  }) : _git = gitService,
       _runner = runner,
       _locatePi = piLocator ?? _defaultLocatePi,
       _timeout = timeout,
       _maxPromptChars = maxPromptChars;

  final GitService _git;
  final GitAiProcessRunner _runner;
  final Future<String?> Function() _locatePi;
  final Duration _timeout;
  final int _maxPromptChars;

  /// Test seam, mirroring `GitService.debugOverrideFactory`: widget tests
  /// replace the service so no real Pi process is ever started.
  static GitAiService Function(GitService gitService)? debugOverrideFactory;

  static GitAiService forGitService(GitService gitService) {
    final override = debugOverrideFactory;
    if (override != null) return override(gitService);
    return GitAiService(gitService: gitService);
  }

  /// Executable name resolved from PATH for the Pi CLI.
  static const String piExecutable = 'pi';

  static Future<String?> _defaultLocatePi() =>
      const CliToolLocator(piExecutable).locate();

  /// Arguments used for every invocation: print mode, no session, no tools,
  /// no extensions/skills/templates/MCP, and no project context files.
  static List<String> buildPiArguments(String systemPrompt) => [
    '-p',
    '--mode',
    'text',
    '--no-session',
    '--no-tools',
    '--no-extensions',
    '--no-skills',
    '--no-prompt-templates',
    '--no-themes',
    '--no-context-files',
    '--no-mcp',
    '--system-prompt',
    systemPrompt,
  ];

  /// Reads the current staged diff for [root].
  Future<String> readStagedDiff(String root) async {
    final String raw;
    try {
      raw = await _git.stagedDiff(
        root,
        maxChars: GitAiPromptBuilder.rawDiffLimit,
      );
    } catch (error) {
      throw GitAiException(GitAiFailure.failed, error.toString());
    }
    if (raw.trim().isEmpty) {
      throw GitAiException(GitAiFailure.noStagedChanges);
    }
    return raw;
  }

  /// Builds the preview (prompt + filters) without starting any process.
  Future<GitAiStagedPreview> loadPreview(String root) async {
    final raw = await readStagedDiff(root);
    final prompt = GitAiPromptBuilder.build(
      stagedDiff: raw,
      maxChars: _maxPromptChars,
    );
    if (prompt.body.isEmpty) {
      // Every staged file was filtered out (sensitive paths).
      throw GitAiException(GitAiFailure.noStagedChanges);
    }
    return GitAiStagedPreview(prompt: prompt, stagedDiff: raw);
  }

  /// Sends [prompt] to Pi and returns the normalized commit message.
  ///
  /// [active] is re-checked after the process exits so a repository switch
  /// discards the answer instead of surfacing it in another repository.
  Future<String> generate(
    GitAiPrompt prompt, {
    required GitAiCancelToken cancelToken,
    bool Function()? active,
  }) async {
    if (active != null && !active()) {
      throw GitAiException(GitAiFailure.repoChanged);
    }
    if (prompt.body.trim().isEmpty) {
      throw GitAiException(GitAiFailure.noStagedChanges);
    }

    final String? executable;
    try {
      executable = await _locatePi();
    } catch (error) {
      throw GitAiException(GitAiFailure.piUnavailable, error.toString());
    }
    if (executable == null || executable.trim().isEmpty) {
      throw GitAiException(GitAiFailure.piUnavailable);
    }
    if (cancelToken.isCancelled) {
      throw GitAiException(GitAiFailure.cancelled);
    }

    if (active != null && !active()) {
      throw GitAiException(GitAiFailure.repoChanged);
    }
    final outcome = await _runner.run(
      executable: executable,
      arguments: buildPiArguments(prompt.systemPrompt),
      stdinText: prompt.body,
      timeout: _timeout,
      cancelToken: cancelToken,
    );

    if (outcome.cancelled || cancelToken.isCancelled) {
      throw GitAiException(GitAiFailure.cancelled);
    }
    if (outcome.timedOut) {
      throw GitAiException(GitAiFailure.timedOut);
    }
    if (active != null && !active()) {
      throw GitAiException(GitAiFailure.repoChanged);
    }
    if (outcome.exitCode != 0) {
      throw GitAiException(
        GitAiFailure.failed,
        outcome.stderr.trim().isEmpty ? null : outcome.stderr.trim(),
      );
    }

    final message = GitAiPromptBuilder.normalizeMessage(outcome.stdout);
    if (message.isEmpty) {
      throw GitAiException(GitAiFailure.emptyResponse);
    }
    return message;
  }
}
