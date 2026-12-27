import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import '../../models/port_forward.dart';
import '../host/host_shell_argv.dart';
import 'port_command_runner.dart';
import 'port_discovery_service.dart';
import 'port_output_parser.dart';

/// Runs a discovery command on a remote host. Kept abstract so tests never open
/// a network connection, and so no credentials/host details leak into parsing.
abstract interface class RemotePortCommandExecutor {
  Future<PortCommandResult> exec(String executable, List<String> arguments);
}

/// [RemotePortCommandExecutor] over an existing SSH shell exec function
/// (dartssh2 `SSHClient.runWithResult` / `RemoteFileStore.execShell`).
///
/// Arguments are single-quoted by [HostShellArgv.command] — never string
/// concatenated from user input.
class SshRemotePortExecutor implements RemotePortCommandExecutor {
  SshRemotePortExecutor({
    required Future<SSHRunResult> Function(String command) execShell,
    this.timeout = const Duration(seconds: 8),
  }) : assert(timeout > Duration.zero),
       _execShell = execShell;

  final Future<SSHRunResult> Function(String command) _execShell;
  final Duration timeout;

  @override
  Future<PortCommandResult> exec(
    String executable,
    List<String> arguments,
  ) async {
    final command = HostShellArgv.command(
      executable: executable,
      arguments: arguments,
    );
    try {
      final result = await _execShell(command).timeout(timeout);
      final stdout = utf8.decode(result.stdout, allowMalformed: true);
      final stderr = utf8.decode(result.stderr, allowMalformed: true);
      final exitCode = result.exitCode ?? (result.exitSignal == null ? 0 : 1);
      return PortCommandResult(
        exitCode: exitCode,
        stdout: stdout,
        stderr: stderr,
      );
    } on TimeoutException {
      return PortCommandResult.failure(
        '$executable timed out after ${timeout.inMilliseconds}ms',
      );
    } catch (error) {
      return PortCommandResult.failure('$error');
    }
  }
}

/// Discovers listening ports on a remote host over [RemotePortCommandExecutor].
///
/// Tries `ss -ltnp` first, then `netstat -ltnp`, then Windows `netstat -ano`.
/// A missing tool / non-zero exit falls through; if every probe fails the result
/// carries an error string instead of throwing.
class RemotePortDiscoveryService {
  RemotePortDiscoveryService({required RemotePortCommandExecutor executor})
    : _executor = executor;

  final RemotePortCommandExecutor _executor;

  Future<PortDiscoveryResult> discover() async {
    try {
      final ss = await _executor.exec('ss', const ['-ltnp']);
      if (ss.succeeded && ss.stdout.trim().isNotEmpty) {
        return PortDiscoveryResult(
          ports: List.unmodifiable(
            PortOutputParser.parseSs(ss.stdout, scope: PortScope.remote),
          ),
        );
      }
      final ssError = ss.succeeded ? null : ss.failureDetail;

      final unixNetstat = await _executor.exec('netstat', const ['-ltnp']);
      if (unixNetstat.succeeded && unixNetstat.stdout.trim().isNotEmpty) {
        return PortDiscoveryResult(
          ports: List.unmodifiable(
            PortOutputParser.parseLinuxNetstat(
              unixNetstat.stdout,
              scope: PortScope.remote,
            ),
          ),
        );
      }

      final winNetstat = await _executor.exec('netstat', const ['-ano']);
      if (winNetstat.succeeded && winNetstat.stdout.trim().isNotEmpty) {
        final parsed = PortOutputParser.parseWindowsNetstat(winNetstat.stdout)
            .map((port) => port.copyWith(scope: PortScope.remote))
            .toList(growable: false);
        if (parsed.isNotEmpty) {
          return PortDiscoveryResult(ports: List.unmodifiable(parsed));
        }
      }

      if (ss.succeeded && unixNetstat.succeeded && winNetstat.succeeded) {
        return PortDiscoveryResult.empty;
      }
      final detail = !unixNetstat.succeeded
          ? unixNetstat.failureDetail
          : (!winNetstat.succeeded
                ? winNetstat.failureDetail
                : (ssError ?? 'no listener data'));
      return PortDiscoveryResult(error: detail);
    } catch (error) {
      return PortDiscoveryResult(error: '$error');
    }
  }
}
