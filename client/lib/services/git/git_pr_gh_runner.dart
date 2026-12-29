// Non-interactive runner for the GitHub CLI (`gh`).
//
// Every invocation passes an explicit argv list (never a shell string) and a
// fixed environment that disables gh prompts, pagers, colours and the update
// notifier, so a write can never block on a TTY question or leak ANSI noise
// into the JSON payloads [GitPrService] parses.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import '../cli/cli_tool_locator.dart';

/// Result of one `gh` invocation.
class GhCommandResult {
  const GhCommandResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
}

/// Executes `gh` against a working directory (local disk).
abstract interface class GhCommandRunner {
  Future<bool> get isAvailable;

  Future<GhCommandResult> run(String dir, List<String> args);
}

/// Environment applied to every gh call: no prompts, no pager, no colour.
const Map<String, String> ghNonInteractiveEnvironment = {
  'GH_PROMPT_DISABLED': '1',
  'GH_NO_UPDATE_NOTIFIER': '1',
  'GH_SPINNER_DISABLED': '1',
  'GH_PAGER': 'cat',
  'PAGER': 'cat',
  'NO_COLOR': '1',
  'CLICOLOR': '0',
  'GIT_TERMINAL_PROMPT': '0',
};

/// Injectable process entry point for [LocalGhCommandRunner].
typedef GhProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
});

/// Default [GhProcessRunner]: direct exec, never a shell.
Future<ProcessResult> ghDefaultProcessRun(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
}) async {
  final process = await Process.start(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    environment: environment,
    runInShell: false,
  );
  final output = BytesBuilder(copy: false);
  var interrupted = false;
  void stop() {
    interrupted = true;
    process.kill();
  }

  final timer = Timer(const Duration(seconds: 60), stop);
  try {
    // Don't render a partial PR diff as if it were a complete review.
    await Future.wait<void>([
      process.stdin.close(),
      process.stderr.drain<void>(),
      process.stdout.forEach((chunk) {
        if (interrupted) return;
        if (output.length + chunk.length > 4 * 1024 * 1024) return stop();
        output.add(chunk);
      }),
    ]);
    final code = await process.exitCode;
    if (interrupted || code != 0)
      return ProcessResult(process.pid, interrupted ? 124 : code, '', '');
    return ProcessResult(
      process.pid,
      code,
      utf8.decode(output.takeBytes(), allowMalformed: true),
      '',
    );
  } finally {
    timer.cancel();
  }
}

/// Runs the locally installed `gh` binary.
class LocalGhCommandRunner implements GhCommandRunner {
  LocalGhCommandRunner({
    GhProcessRunner? processRunner,
    CliToolLocator? ghLocator,
  }) : _processRunner = processRunner ?? ghDefaultProcessRun,
       _locator = ghLocator ?? const CliToolLocator('gh');

  final GhProcessRunner _processRunner;
  final CliToolLocator _locator;

  static Future<String?>? _locateFuture;

  /// Clears the cached executable path (tests only).
  static void debugResetExecutableCache() => _locateFuture = null;

  Future<String?> get _gh => _locateFuture ??= _locator.locate(
    runner: (executable, arguments, {stdoutEncoding, stderrEncoding}) =>
        _processRunner(executable, arguments),
  );

  @override
  Future<bool> get isAvailable async => (await _gh) != null;

  @override
  Future<GhCommandResult> run(String dir, List<String> args) async {
    final executable = await _gh;
    if (executable == null) {
      return const GhCommandResult(
        exitCode: 127,
        stdout: '',
        stderr: 'gh not found',
      );
    }
    final result = await _processRunner(
      executable,
      args,
      workingDirectory: dir,
      environment: ghNonInteractiveEnvironment,
    );
    return GhCommandResult(
      exitCode: result.exitCode,
      stdout: _asText(result.stdout),
      stderr: _asText(result.stderr),
    );
  }

  static String _asText(Object? value) {
    if (value is String) return value;
    if (value is List<int>) {
      return utf8.decode(value, allowMalformed: true);
    }
    return '';
  }
}
