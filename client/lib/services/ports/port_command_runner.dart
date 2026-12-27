import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Result of one short-lived discovery command (local process or SSH exec).
@immutable
class PortCommandResult {
  const PortCommandResult({
    required this.exitCode,
    this.stdout = '',
    this.stderr = '',
  });

  /// Synthesizes a failure (missing tool, timeout, transport error).
  const PortCommandResult.failure(String message)
    : exitCode = -1,
      stdout = '',
      stderr = message;

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get succeeded => exitCode == 0;

  factory PortCommandResult.fromProcess(ProcessResult result) {
    return PortCommandResult(
      exitCode: result.exitCode,
      stdout: _asText(result.stdout),
      stderr: _asText(result.stderr),
    );
  }

  /// Short human-readable failure summary (`no output` when empty).
  String get failureDetail {
    final err = stderr.trim();
    if (err.isNotEmpty) return err;
    final out = stdout.trim();
    if (out.isNotEmpty) return out;
    return 'exit code $exitCode';
  }

  static String _asText(Object? value) {
    if (value is String) return value;
    if (value is List<int>) {
      return utf8.decode(value, allowMalformed: true);
    }
    return value?.toString() ?? '';
  }
}

/// Runs a command and returns its output. Injectable so tests never spawn.
abstract interface class PortCommandRunner {
  Future<PortCommandResult> run(String executable, List<String> arguments);
}

/// Signature of the low-level process call used by [LocalPortCommandRunner].
typedef PortProcessInvoker =
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      bool runInShell,
    });

/// Local subprocess runner: safe argv (never a concatenated shell string),
/// bounded by [timeout], and every spawn failure becomes a failure result
/// instead of an exception.
class LocalPortCommandRunner implements PortCommandRunner {
  LocalPortCommandRunner({
    PortProcessInvoker? processInvoker,
    this.timeout = const Duration(seconds: 5),
  }) : _processInvoker = processInvoker ?? _defaultInvoker;

  final PortProcessInvoker _processInvoker;
  final Duration timeout;

  static const Encoding _textEncoding = Utf8Codec(allowMalformed: true);

  static Future<ProcessResult> _defaultInvoker(
    String executable,
    List<String> arguments, {
    bool runInShell = false,
  }) {
    return Process.run(
      executable,
      arguments,
      runInShell: runInShell,
      stdoutEncoding: _textEncoding,
      stderrEncoding: _textEncoding,
    );
  }

  @override
  Future<PortCommandResult> run(
    String executable,
    List<String> arguments,
  ) async {
    try {
      final result = await _processInvoker(
        executable,
        arguments,
        runInShell: false,
      ).timeout(timeout);
      return PortCommandResult.fromProcess(result);
    } on TimeoutException {
      return PortCommandResult.failure(
        '$executable timed out after ${timeout.inMilliseconds}ms',
      );
    } on ProcessException catch (error) {
      return PortCommandResult.failure(error.message);
    } catch (error) {
      return PortCommandResult.failure('$error');
    }
  }
}
