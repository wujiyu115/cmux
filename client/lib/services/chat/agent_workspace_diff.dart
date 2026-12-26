import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../pairing/pairing_workbench_files.dart';
import 'agent_workspace.dart';

/// Result of one bounded, streaming Git invocation used for a diff panel.
class AgentWorkspaceDiffOutput {
  const AgentWorkspaceDiffOutput({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    this.truncated = false,
    this.timedOut = false,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
  final bool truncated;
  final bool timedOut;
}

/// Runs bounded, read-only Git commands for [AgentWorkspaceDiffReader].
abstract interface class AgentWorkspaceDiffRunner {
  /// Returns `null` when the process could not start. The implementation must
  /// release every process it starts, even when the output exceeds [maxBytes],
  /// the command times out or [active] turns false.
  Future<AgentWorkspaceDiffOutput?> run(
    String directory,
    List<String> arguments, {
    required int maxBytes,
    required Duration timeout,
    required bool Function() active,
  });
}

typedef AgentWorkspaceDiffProcessStarter =
    Future<Process> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
      Map<String, String>? environment,
    });

/// Default local runner: streams stdout up to the byte limit and kills the
/// process as soon as the limit, timeout or cancellation is reached.
///
/// Global flags disable pagers, optional locks, fsmonitor hooks, pathspec
/// magic and path quoting so the command is read-only and literal.
class LocalAgentWorkspaceDiffRunner implements AgentWorkspaceDiffRunner {
  LocalAgentWorkspaceDiffRunner({
    this.gitExecutable = 'git',
    this.maxStderrBytes = 4096,
    this.pollInterval = const Duration(milliseconds: 100),
    AgentWorkspaceDiffProcessStarter? startProcess,
  }) : _startProcess = startProcess ?? _defaultStartProcess;

  static const List<String> globalFlags = [
    '--no-pager',
    '--no-optional-locks',
    '--literal-pathspecs',
    '-c',
    'core.quotePath=false',
    '-c',
    'color.ui=false',
    '-c',
    'core.fsmonitor=false',
  ];

  static const Map<String, String> environment = {
    'GIT_PAGER': 'cat',
    'PAGER': 'cat',
    'GIT_TERMINAL_PROMPT': '0',
    'GIT_OPTIONAL_LOCKS': '0',
  };

  final String gitExecutable;
  final int maxStderrBytes;
  final Duration pollInterval;
  final AgentWorkspaceDiffProcessStarter _startProcess;

  static Future<Process> _defaultStartProcess(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
  }) {
    return Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
    );
  }

  static List<String> buildArguments(String directory, List<String> args) => [
    ...globalFlags,
    '-C',
    directory,
    ...args,
  ];

  @override
  Future<AgentWorkspaceDiffOutput?> run(
    String directory,
    List<String> args, {
    required int maxBytes,
    required Duration timeout,
    required bool Function() active,
  }) async {
    if (maxBytes <= 0 || !active()) return null;
    final Process process;
    try {
      process = await _startProcess(
        gitExecutable,
        buildArguments(directory, args),
        workingDirectory: directory,
        environment: environment,
      );
    } on Object {
      return null;
    }

    final out = BytesBuilder(copy: false);
    final err = BytesBuilder(copy: false);
    var outLength = 0;
    var errLength = 0;
    var truncated = false;
    var aborted = false;

    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();

    void kill() {
      try {
        process.kill(ProcessSignal.sigkill);
      } on Object {
        // The process already exited.
      }
    }

    void finish(Completer<void> completer) {
      if (!completer.isCompleted) completer.complete();
    }

    final StreamSubscription<List<int>> outSub = process.stdout.listen(
      (chunk) {
        if (truncated || chunk.isEmpty) return;
        final remaining = maxBytes - outLength;
        if (chunk.length > remaining) {
          if (remaining > 0) {
            out.add(chunk.sublist(0, remaining));
            outLength += remaining;
          }
          truncated = true;
          kill();
        } else {
          out.add(chunk);
          outLength += chunk.length;
        }
      },
      onError: (_) => finish(stdoutDone),
      onDone: () => finish(stdoutDone),
      cancelOnError: true,
    );
    final StreamSubscription<List<int>> errSub = process.stderr.listen(
      (chunk) {
        if (errLength >= maxStderrBytes || chunk.isEmpty) return;
        final remaining = maxStderrBytes - errLength;
        final take = chunk.length > remaining ? remaining : chunk.length;
        err.add(chunk.sublist(0, take));
        errLength += take;
      },
      onError: (_) => finish(stderrDone),
      onDone: () => finish(stderrDone),
      cancelOnError: true,
    );

    final Timer timeoutTimer = Timer(timeout, () {
      aborted = true;
      kill();
    });
    final Timer activeTimer = Timer.periodic(pollInterval, (_) {
      if (!active()) {
        aborted = true;
        kill();
      }
    });

    try {
      final exitCode = await process.exitCode;
      await Future.wait([
        stdoutDone.future,
        stderrDone.future,
      ]).timeout(const Duration(seconds: 5), onTimeout: () => <void>[]);
      final stdoutBytes = out.takeBytes();
      final stderrBytes = err.takeBytes();
      return AgentWorkspaceDiffOutput(
        exitCode: exitCode,
        stdout: _decodeUtf8(stdoutBytes, truncated: truncated),
        stderr: utf8.decode(stderrBytes, allowMalformed: true),
        truncated: truncated,
        timedOut: aborted,
      );
    } on Object {
      return null;
    } finally {
      timeoutTimer.cancel();
      activeTimer.cancel();
      kill();
      await outSub.cancel();
      await errSub.cancel();
    }
  }
}

/// Reads one file's diff from a verified [AgentWorkspace] without mutating the
/// worktree, the index, refs or configuration.
class AgentWorkspaceDiffReader implements AgentWorkspaceDiffOps {
  AgentWorkspaceDiffReader({
    required Future<AgentWorkspaceReport> Function(AgentWorkspace) inspect,
    AgentWorkspaceDiffRunner? runner,
    String gitExecutable = 'git',
    this.maxBytes = defaultMaxBytes,
    this.timeout = const Duration(seconds: 20),
    this.inspectTimeout = const Duration(seconds: 45),
  }) : assert(maxBytes > 0),
       _inspect = inspect,
       _runner =
           runner ??
           LocalAgentWorkspaceDiffRunner(gitExecutable: gitExecutable);

  /// Maximum patch size in bytes (128 KiB).
  static const int defaultMaxBytes = 128 << 10;
  static const int maxStderrBytes = 4096;
  static const int maxPathLength = 1024;
  static const int maxPathSegments = 40;

  /// Unified replacement text for binary files.
  static const String binaryNotice = 'Binary file differs\n';

  static const List<String> _diffFlags = [
    '--no-ext-diff',
    '--no-textconv',
    '--no-color',
    '--no-renames',
    '--no-relative',
  ];

  static final RegExp _oid = RegExp(r'^(?:[0-9a-f]{40}|[0-9a-f]{64})$');
  static final RegExp _control = RegExp(r'[\x00-\x1f\x7f]');
  static final RegExp _binaryOutput = RegExp(
    r'^(?:Binary files .+ differ|GIT binary patch)$',
    multiLine: true,
  );

  final Future<AgentWorkspaceReport> Function(AgentWorkspace) _inspect;
  final AgentWorkspaceDiffRunner _runner;
  final int maxBytes;
  final Duration timeout;
  final Duration inspectTimeout;

  @override
  Future<AgentWorkspaceDiff?> readDiff(
    AgentWorkspace tree,
    AgentWorkspaceReport expected,
    AgentWorkspaceDiffKind kind,
    String path, {
    required bool Function() active,
  }) => read(tree, expected, kind, path, active: active);

  Future<AgentWorkspaceDiff?> read(
    AgentWorkspace tree,
    AgentWorkspaceReport expected,
    AgentWorkspaceDiffKind kind,
    String path, {
    required bool Function() active,
  }) async {
    try {
      if (!active()) return null;
      if (!_validTree(tree) ||
          !_oid.hasMatch(expected.head) ||
          !_oid.hasMatch(expected.sourceHead) ||
          !_oid.hasMatch(tree.base)) {
        return null;
      }
      if (!_safePath(path)) return null;

      final fresh = await _inspect(tree).timeout(inspectTimeout);
      if (!active()) return null;
      if (fresh.head != expected.head ||
          fresh.sourceHead != expected.sourceHead) {
        return null;
      }

      final List<String> listed;
      switch (kind) {
        case AgentWorkspaceDiffKind.committed:
          listed = fresh.committed;
        case AgentWorkspaceDiffKind.pending:
          listed = fresh.pending;
        case AgentWorkspaceDiffKind.conflict:
          listed = fresh.conflicts;
      }
      if (!listed.contains(path)) return null;

      if (!await _matchesRecord(tree, active)) return null;
      if (!active()) return null;

      final List<String> diffArgs;
      switch (kind) {
        case AgentWorkspaceDiffKind.committed:
          diffArgs = [
            'diff',
            ..._diffFlags,
            tree.base,
            expected.head,
            '--',
            path,
          ];
        case AgentWorkspaceDiffKind.conflict:
          diffArgs = [
            'diff',
            ..._diffFlags,
            expected.sourceHead,
            expected.head,
            '--',
            path,
          ];
        case AgentWorkspaceDiffKind.pending:
          if (!await _isTracked(tree.directory, expected.head, path, active)) {
            return null;
          }
          if (!active()) return null;
          diffArgs = ['diff', ..._diffFlags, expected.head, '--', path];
      }

      final output = await _runner.run(
        tree.directory,
        diffArgs,
        maxBytes: maxBytes,
        timeout: timeout,
        active: active,
      );
      if (output == null || output.timedOut) return null;
      if (!active()) return null;
      if (output.exitCode != 0 && !output.truncated) return null;

      var truncated = output.truncated;
      var text = output.stdout;
      final encoded = utf8.encode(text);
      if (encoded.length > maxBytes) {
        text = utf8.decode(
          _trimUtf8Tail(encoded.sublist(0, maxBytes)),
          allowMalformed: true,
        );
        truncated = true;
      } else if (truncated) {
        text = utf8.decode(_trimUtf8Tail(encoded), allowMalformed: true);
      }
      if (truncated && text.isEmpty) return null;
      if (_looksBinary(text)) {
        return const AgentWorkspaceDiff(patch: binaryNotice, binary: true);
      }
      return AgentWorkspaceDiff(patch: text, truncated: truncated);
    } on Object {
      return null;
    }
  }

  static bool _validTree(AgentWorkspace tree) {
    if (!p.isAbsolute(tree.source) || !p.isAbsolute(tree.directory)) {
      return false;
    }
    if (_samePath(tree.source, tree.directory)) return false;
    return tree.branch.trim().isNotEmpty && tree.targetBranch.trim().isNotEmpty;
  }

  /// Reject absolute paths, `.`/`..`, control characters, backslashes, drive
  /// prefixes, option-like segments, pathspec magic and sensitive files
  /// (`.git`, `.env*`, keys, `.ssh`, ...). Anything git will receive as a
  /// pathspec goes through [PairingWorkbenchFiles.allowed] per component.
  static bool _safePath(String path) {
    if (path.isEmpty || path.length > maxPathLength) return false;
    if (path.startsWith('/') || path.endsWith('/')) return false;
    if (_control.hasMatch(path)) return false;
    final segments = path.split('/');
    if (segments.length > maxPathSegments) return false;
    for (final segment in segments) {
      if (segment.isEmpty || segment == '.' || segment == '..') return false;
      if (segment.startsWith('-') || segment.startsWith(':')) return false;
      if (!PairingWorkbenchFiles.allowed(segment)) return false;
    }
    return true;
  }

  static bool _looksBinary(String text) =>
      text.contains('\x00') || _binaryOutput.hasMatch(text);

  Future<String?> _query(
    String directory,
    List<String> args,
    bool Function() active,
  ) async {
    final output = await _runner.run(
      directory,
      args,
      maxBytes: maxStderrBytes,
      timeout: timeout,
      active: active,
    );
    if (output == null ||
        output.timedOut ||
        output.truncated ||
        output.exitCode != 0) {
      return null;
    }
    return output.stdout;
  }

  /// Both worktrees must still be the recorded checkouts of the same
  /// repository on the recorded branches.
  Future<bool> _matchesRecord(
    AgentWorkspace tree,
    bool Function() active,
  ) async {
    final results = await Future.wait([
      _query(tree.source, const ['rev-parse', '--show-toplevel'], active),
      _query(tree.directory, const ['rev-parse', '--show-toplevel'], active),
      _query(tree.source, const [
        'symbolic-ref',
        '--quiet',
        '--short',
        'HEAD',
      ], active),
      _query(tree.directory, const [
        'symbolic-ref',
        '--quiet',
        '--short',
        'HEAD',
      ], active),
      _query(tree.source, const [
        'rev-parse',
        '--path-format=absolute',
        '--git-common-dir',
      ], active),
      _query(tree.directory, const [
        'rev-parse',
        '--path-format=absolute',
        '--git-common-dir',
      ], active),
    ]);
    if (results.any((value) => value == null)) return false;
    return _samePath(results[0]!.trim(), tree.source) &&
        _samePath(results[1]!.trim(), tree.directory) &&
        results[2]!.trim() == tree.targetBranch.trim() &&
        results[3]!.trim() == tree.branch.trim() &&
        _samePath(results[4]!.trim(), results[5]!.trim());
  }

  /// A pending path must be in the index or in [head]'s tree. Untracked files
  /// are never read.
  Future<bool> _isTracked(
    String directory,
    String head,
    String path,
    bool Function() active,
  ) async {
    final output = await _runner.run(
      directory,
      ['ls-files', '--with-tree=$head', '-z', '--', path],
      maxBytes: maxStderrBytes,
      timeout: timeout,
      active: active,
    );
    if (output == null ||
        output.timedOut ||
        output.truncated ||
        output.exitCode != 0) {
      return false;
    }
    return output.stdout.split('\x00').contains(path);
  }

  static String _normalizePath(String path) {
    var value = path.trim().replaceAll('\\', '/');
    while (value.length > 1 && value.endsWith('/')) {
      if (RegExp(r'^[A-Za-z]:/$').hasMatch(value)) break;
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  static bool _samePath(String left, String right) {
    final a = _normalizePath(left);
    final b = _normalizePath(right);
    if (a == b) return true;
    if (Platform.isWindows &&
        RegExp(r'^[A-Za-z]:/').hasMatch(a) &&
        RegExp(r'^[A-Za-z]:/').hasMatch(b)) {
      return a.toLowerCase() == b.toLowerCase();
    }
    return false;
  }
}

String _decodeUtf8(List<int> bytes, {required bool truncated}) {
  final slice = truncated ? _trimUtf8Tail(bytes) : bytes;
  return utf8.decode(slice, allowMalformed: true);
}

/// Drop a trailing incomplete UTF-8 sequence cut by the byte limit.
List<int> _trimUtf8Tail(List<int> bytes) {
  var end = bytes.length;
  if (end == 0) return bytes;
  var start = end;
  while (start > 0 && end - start < 3 && (bytes[start - 1] & 0xc0) == 0x80) {
    start--;
  }
  if (start == 0) return bytes;
  final lead = bytes[start - 1];
  if (lead < 0x80) return bytes;
  final need = (lead & 0xf8) == 0xf0
      ? 4
      : (lead & 0xf0) == 0xe0
      ? 3
      : (lead & 0xe0) == 0xc0
      ? 2
      : 1;
  if (need > 1 && end - (start - 1) < need) {
    end = start - 1;
    return bytes.sublist(0, end);
  }
  return bytes;
}
