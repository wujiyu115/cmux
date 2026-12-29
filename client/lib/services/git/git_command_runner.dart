import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../cli/cli_tool_locator.dart';
import '../host/host_one_shot_runner.dart';
import '../ssh/ssh_run_result.dart';
import '../storage/remote_file_store.dart';
import '../storage/runtime_context.dart';

/// Result of one `git -C <dir> …` invocation.
class GitCommandResult {
  const GitCommandResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
}

GitCommandResult _gitResultFromHost(HostRunResult result) {
  return GitCommandResult(
    exitCode: result.exitCode,
    stdout: result.stdout,
    stderr: result.stderr,
  );
}

/// Executes git against a working directory on local disk, WSL, or SSH.
abstract interface class GitCommandRunner {
  Future<bool> get isAvailable;

  Future<GitCommandResult> runInDirectory(String dir, List<String> args);
}

/// Shared git flags prepended to every invocation (see [GitService]).
const List<String> gitGlobalFlags = [
  '--no-optional-locks',
  '-c',
  'core.quotePath=false',
];

List<String> _gitArgv(String dir, List<String> args) {
  return [...gitGlobalFlags, '-C', dir, ...args];
}

HostProcessRunner _hostProcessRunnerFrom(ProcessRunner runner) {
  return (
    executable,
    arguments, {
    workingDirectory,
    environment,
    includeParentEnvironment = true,
    stdoutEncoding,
    stderrEncoding,
  }) {
    return runner(
      executable,
      arguments,
      stdoutEncoding: stdoutEncoding ?? const Utf8Codec(allowMalformed: true),
      stderrEncoding: stderrEncoding ?? const Utf8Codec(allowMalformed: true),
    );
  };
}

class LocalGitCommandRunner implements GitCommandRunner {
  LocalGitCommandRunner({
    ProcessRunner runner = cliToolDefaultProcessRun,
    CliToolLocator? gitLocator,
    HostOneShotRunner? hostRunner,
  }) : _runner = runner,
       _gitLocator = gitLocator ?? const CliToolLocator('git') {
    _host =
        hostRunner ??
        LocalHostOneShotRunner(processRunner: _hostProcessRunnerFrom(runner));
  }

  final ProcessRunner _runner;
  final CliToolLocator _gitLocator;
  late final HostOneShotRunner _host;

  static Future<String?>? _locateFuture;

  static void debugResetExecutableCache() => _locateFuture = null;

  Future<String?> get _git =>
      _locateFuture ??= _gitLocator.locate(runner: _runner);

  @override
  Future<bool> get isAvailable async => (await _git) != null;

  /// Interactive staging requires lossless UTF-8 and a pipe for patch data.
  /// Stop reading large files before building the diff UI.
  Future<String> runPatchCommand(
    String dir,
    List<String> args, {
    String? input,
    int maxBytes = 1024 * 1024,
  }) async {
    final git = await _git;
    if (git == null) throw StateError('Git unavailable');
    final process = await Process.start(git, _gitArgv(dir, args));
    final timer = Timer(const Duration(seconds: 30), () => process.kill());
    final bytes = BytesBuilder(copy: false);
    try {
      await Future.wait<void>([
        process.stderr.drain<void>(),
        process.stdout.forEach((chunk) {
          if (bytes.length + chunk.length > maxBytes) {
            process.kill();
            throw const FormatException('Diff too large');
          }
          bytes.add(chunk);
        }),
        () async {
          if (input != null) process.stdin.add(utf8.encode(input));
          await process.stdin.close();
        }(),
      ]);
      if (await process.exitCode != 0) throw StateError('Git patch failed');
      return utf8.decode(bytes.takeBytes());
    } finally {
      timer.cancel();
    }
  }

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    final git = await _git;
    if (git == null) {
      return const GitCommandResult(
        exitCode: 127,
        stdout: '',
        stderr: 'git executable not found on PATH',
      );
    }
    final result = await _host.run(
      HostRunRequest(executable: git, arguments: _gitArgv(dir, args)),
    );
    return _gitResultFromHost(result);
  }
}

class WslGitCommandRunner implements GitCommandRunner {
  WslGitCommandRunner({
    String? distro,
    ProcessRunner? wslRunner,
    HostOneShotRunner? hostRunner,
  }) : _distro = distro?.trim(),
       _host =
           hostRunner ??
           WslHostOneShotRunner(
             distro: distro,
             processRunner: _hostProcessRunnerFrom(
               wslRunner ?? cliToolDefaultProcessRun,
             ),
           );

  final String? _distro;
  final HostOneShotRunner _host;

  /// Identifies the distro so the availability probe is cached per distro
  /// (a distro without git must not poison the cache for other distros).
  /// The probe shells into the distro, so it is not cheap enough to repeat on
  /// every poll.
  static final Map<String, Future<bool>> _availableByDistro = {};

  static void debugResetAvailabilityCache() => _availableByDistro.clear();

  @override
  Future<bool> get isAvailable =>
      _availableByDistro[_distro ?? ''] ??= _probeAvailability();

  Future<bool> _probeAvailability() async {
    final result = await _host.run(
      const HostRunRequest(
        executable: 'sh',
        // Must print the path on stdout: the check below requires non-empty
        // output. Redirecting `command -v` to /dev/null (and only running
        // `which` on the not-found branch) left stdout empty when git *was*
        // installed, so WSL git was always reported missing.
        arguments: ['-lc', 'command -v git || which git 2>/dev/null'],
      ),
    );
    return result.succeeded && result.stdout.trim().isNotEmpty;
  }

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    final result = await _host.run(
      HostRunRequest(executable: 'git', arguments: _gitArgv(dir, args)),
    );
    return _gitResultFromHost(result);
  }
}

class RemoteGitCommandRunner implements GitCommandRunner {
  RemoteGitCommandRunner({
    RemoteFileStore? store,
    Future<SSHRunResult> Function(String command)? execShell,
    HostOneShotRunner? hostRunner,
    String? hostKey,
  }) : assert(
         store != null || execShell != null,
         'store or execShell required',
       ),
       _execShell = execShell ?? store!.execShell,
       _hostKey = hostKey ?? '',
       _host =
           hostRunner ??
           RemoteHostOneShotRunner(execShell: execShell ?? store!.execShell);

  final Future<SSHRunResult> Function(String command) _execShell;
  final HostOneShotRunner _host;

  /// Identifies the remote host so the availability probe is cached per host
  /// (a host without git must not poison the cache for every other host).
  final String _hostKey;

  static final Map<String, Future<bool>> _availableByHost = {};

  static void debugResetAvailabilityCache() => _availableByHost.clear();

  @override
  Future<bool> get isAvailable =>
      _availableByHost[_hostKey] ??= _probeAvailability();

  Future<bool> _probeAvailability() async {
    final result = await _execShell(
      // Print the path on stdout; the check below requires non-empty output.
      'command -v git || which git 2>/dev/null',
    );
    if (sshRunFailed(result)) return false;
    return utf8.decode(result.stdout, allowMalformed: true).trim().isNotEmpty;
  }

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    final result = await _host.run(
      HostRunRequest(executable: 'git', arguments: _gitArgv(dir, args)),
    );
    return _gitResultFromHost(result);
  }
}

/// Picks the git runner for the active [RuntimeContext] storage backend.
GitCommandRunner gitCommandRunnerForContext(RuntimeContext ctx) {
  return switch (ctx.mode) {
    StorageBackendMode.ssh => RemoteGitCommandRunner(
      store: ctx.remoteFileStore!,
      hostKey: ctx.target.id,
    ),
    StorageBackendMode.wsl => WslGitCommandRunner(distro: ctx.target.wslDistro),
    StorageBackendMode.native => LocalGitCommandRunner(),
  };
}
