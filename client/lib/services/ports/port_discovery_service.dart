import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/port_forward.dart';
import 'port_command_runner.dart';
import 'port_output_parser.dart';

/// Host OS family that decides which discovery tool is used.
enum PortHostPlatform { windows, macos, linux }

/// Outcome of one port scan.
@immutable
class PortDiscoveryResult {
  const PortDiscoveryResult({this.ports = const [], this.error});

  final List<PortInfo> ports;

  /// Technical error text; `null` when the scan completed (even if empty).
  final String? error;

  bool get failed => error != null;

  static const PortDiscoveryResult empty = PortDiscoveryResult();
}

/// Discovers local listening TCP/UDP ports with the platform's own tool.
///
/// The runner is injectable so unit tests feed captured tool output; a missing
/// tool, non-zero exit, or timeout is reported through
/// [PortDiscoveryResult.error] rather than thrown.
class PortDiscoveryService {
  PortDiscoveryService({
    PortCommandRunner? runner,
    PortHostPlatform? platform,
    this.timeout = const Duration(seconds: 5),
  }) : assert(timeout > Duration.zero),
       _runner = runner ?? LocalPortCommandRunner(timeout: timeout),
       _platformOverride = platform;

  final PortCommandRunner _runner;
  final PortHostPlatform? _platformOverride;
  final Duration timeout;

  PortHostPlatform get platform => _platformOverride ?? _detectPlatform();

  static PortHostPlatform _detectPlatform() {
    if (Platform.isWindows) return PortHostPlatform.windows;
    if (Platform.isMacOS) return PortHostPlatform.macos;
    return PortHostPlatform.linux;
  }

  /// Scans the local machine. Never throws.
  Future<PortDiscoveryResult> discoverLocal() async {
    try {
      switch (platform) {
        case PortHostPlatform.windows:
          return await _discoverWindows();
        case PortHostPlatform.macos:
          return await _discoverLsof();
        case PortHostPlatform.linux:
          return await _discoverLinux();
      }
    } catch (error) {
      return PortDiscoveryResult(error: '$error');
    }
  }

  Future<PortDiscoveryResult> _discoverWindows() async {
    final netstat = await _runner.run('netstat', const ['-ano']);
    if (!netstat.succeeded) {
      return PortDiscoveryResult(error: netstat.failureDetail);
    }
    var ports = PortOutputParser.parseWindowsNetstat(netstat.stdout);
    if (ports.isEmpty) {
      return PortDiscoveryResult(ports: const []);
    }
    // Best effort process names: one tasklist call for all pids.
    final tasks = await _runner.run('tasklist', const ['/FO', 'CSV', '/NH']);
    if (tasks.succeeded && tasks.stdout.trim().isNotEmpty) {
      final names = PortOutputParser.parseTaskListCsv(tasks.stdout);
      if (names.isNotEmpty) {
        ports = ports
            .map(
              (port) => port.pid == null || port.processName != null
                  ? port
                  : port.copyWith(processName: names[port.pid]),
            )
            .toList(growable: false);
      }
    }
    return PortDiscoveryResult(ports: List.unmodifiable(ports));
  }

  Future<PortDiscoveryResult> _discoverLsof() async {
    final result = await _runner.run('lsof', const [
      '-nP',
      '-iTCP',
      '-sTCP:LISTEN',
    ]);
    // lsof exits 1 when nothing matched and prints nothing to stdout/stderr;
    // a missing tool is synthesized as exit -1 and must surface as an error.
    final emptyMatch =
        result.exitCode == 1 &&
        result.stdout.trim().isEmpty &&
        result.stderr.trim().isEmpty;
    if (!result.succeeded && !emptyMatch) {
      return PortDiscoveryResult(error: result.failureDetail);
    }
    final ports = PortOutputParser.parseLsof(result.stdout);
    return PortDiscoveryResult(ports: List.unmodifiable(ports));
  }

  Future<PortDiscoveryResult> _discoverLinux() async {
    final ss = await _runner.run('ss', const ['-ltnp']);
    if (ss.succeeded && ss.stdout.trim().isNotEmpty) {
      return PortDiscoveryResult(
        ports: List.unmodifiable(PortOutputParser.parseSs(ss.stdout)),
      );
    }
    final ssError = ss.succeeded ? null : ss.failureDetail;
    final netstat = await _runner.run('netstat', const ['-ltnp']);
    if (netstat.succeeded && netstat.stdout.trim().isNotEmpty) {
      return PortDiscoveryResult(
        ports: List.unmodifiable(
          PortOutputParser.parseLinuxNetstat(netstat.stdout),
        ),
      );
    }
    if (ss.succeeded && netstat.succeeded) {
      // Both tools ran but reported no listeners.
      return PortDiscoveryResult.empty;
    }
    final detail = netstat.succeeded
        ? (ssError ?? 'no listener data')
        : netstat.failureDetail;
    return PortDiscoveryResult(error: detail);
  }
}
