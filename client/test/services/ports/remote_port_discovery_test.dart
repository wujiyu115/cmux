import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/port_forward.dart';
import 'package:teampilot/services/ports/port_command_runner.dart';
import 'package:teampilot/services/ports/remote_port_discovery.dart';

const _ss = '''
State  Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
LISTEN 0      511          0.0.0.0:80         0.0.0.0:*     users:(("nginx",pid=1234,fd=6))
LISTEN 0      128             [::]:22            [::]:*     users:(("sshd",pid=99,fd=3))
''';

const _linuxNetstat = '''
Proto Recv-Q Send-Q Local Address           Foreign Address         State       PID/Program name
tcp        0      0 0.0.0.0:22              0.0.0.0:*               LISTEN      1234/sshd
tcp6       0      0 :::3000                 :::*                    LISTEN      4321/node
''';

const _windowsNetstat = '''
  Proto  Local Address          Foreign Address        State           PID
  TCP    0.0.0.0:3389           0.0.0.0:0              LISTENING       900
  TCP    127.0.0.1:3000         127.0.0.1:50000        ESTABLISHED     901
''';

class _FakeRemoteExecutor implements RemotePortCommandExecutor {
  _FakeRemoteExecutor(this.responses);

  final Map<String, PortCommandResult> responses;
  final List<String> calls = <String>[];

  @override
  Future<PortCommandResult> exec(
    String executable,
    List<String> arguments,
  ) async {
    final key = '$executable ${arguments.join(' ')}';
    calls.add(key);
    return responses[key] ??
        PortCommandResult.failure('command not found: $executable');
  }
}

SSHRunResult _sshResult({
  required String stdout,
  String stderr = '',
  int? exitCode = 0,
}) {
  return SSHRunResult(
    output: Uint8List.fromList(utf8.encode(stdout)),
    stdout: Uint8List.fromList(utf8.encode(stdout)),
    stderr: Uint8List.fromList(utf8.encode(stderr)),
    exitCode: exitCode,
    exitSignal: null,
  );
}

void main() {
  group('RemotePortDiscoveryService', () {
    test('parses ss -ltnp output with remote scope', () async {
      final executor = _FakeRemoteExecutor({
        'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _ss),
      });
      final result = await RemotePortDiscoveryService(
        executor: executor,
      ).discover();
      expect(result.failed, isFalse);
      expect(result.ports.map((p) => p.port), [80, 22]);
      expect(result.ports.every((p) => p.scope == PortScope.remote), isTrue);
      expect(result.ports.first.processName, 'nginx');
      expect(executor.calls, ['ss -ltnp']);
    });

    test('falls back to netstat -ltnp when ss is missing', () async {
      final executor = _FakeRemoteExecutor({
        'netstat -ltnp': const PortCommandResult(
          exitCode: 0,
          stdout: _linuxNetstat,
        ),
      });
      final result = await RemotePortDiscoveryService(
        executor: executor,
      ).discover();
      expect(result.failed, isFalse);
      expect(result.ports.map((p) => p.port), [22, 3000]);
      expect(result.ports.last.host, '::');
      expect(result.ports.last.scope, PortScope.remote);
      expect(executor.calls, ['ss -ltnp', 'netstat -ltnp']);
    });

    test(
      'falls back to windows netstat -ano and keeps listeners only',
      () async {
        final executor = _FakeRemoteExecutor({
          'netstat -ano': const PortCommandResult(
            exitCode: 0,
            stdout: _windowsNetstat,
          ),
        });
        final result = await RemotePortDiscoveryService(
          executor: executor,
        ).discover();
        expect(result.failed, isFalse);
        expect(result.ports.single.port, 3389);
        expect(result.ports.single.pid, 900);
        expect(result.ports.single.scope, PortScope.remote);
        expect(executor.calls, ['ss -ltnp', 'netstat -ltnp', 'netstat -ano']);
      },
    );

    test('reports an error when every probe fails', () async {
      final executor = _FakeRemoteExecutor({});
      final result = await RemotePortDiscoveryService(
        executor: executor,
      ).discover();
      expect(result.failed, isTrue);
      expect(result.ports, isEmpty);
      expect(result.error, contains('not found'));
      expect(executor.calls, ['ss -ltnp', 'netstat -ltnp', 'netstat -ano']);
    });

    test(
      'returns empty (not error) when tools run without listeners',
      () async {
        final executor = _FakeRemoteExecutor({
          'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: ''),
          'netstat -ltnp': const PortCommandResult(exitCode: 0, stdout: ''),
          'netstat -ano': const PortCommandResult(exitCode: 0, stdout: ''),
        });
        final result = await RemotePortDiscoveryService(
          executor: executor,
        ).discover();
        expect(result.failed, isFalse);
        expect(result.ports, isEmpty);
      },
    );
  });

  group('SshRemotePortExecutor', () {
    test('runs argv through a single-quoted command string', () async {
      String? seenCommand;
      final executor = SshRemotePortExecutor(
        execShell: (command) async {
          seenCommand = command;
          return _sshResult(stdout: 'out', stderr: '');
        },
      );
      final result = await executor.exec('ss', const ['-ltnp', '-n']);
      expect(seenCommand, "'ss' '-ltnp' '-n'");
      expect(result.succeeded, isTrue);
      expect(result.stdout, 'out');
    });

    test('quotes shell metacharacters in arguments', () async {
      String? seenCommand;
      final executor = SshRemotePortExecutor(
        execShell: (command) async {
          seenCommand = command;
          return _sshResult(stdout: '');
        },
      );
      await executor.exec('echo', const ["a b; rm -rf /", "it's"]);
      expect(seenCommand, "'echo' 'a b; rm -rf /' 'it'\\''s'");
    });

    test('null exit code without signal counts as success', () async {
      final executor = SshRemotePortExecutor(
        execShell: (command) async =>
            _sshResult(stdout: 'ss-out', exitCode: null),
      );
      final result = await executor.exec('ss', const ['-ltnp']);
      expect(result.succeeded, isTrue);
    });

    test('non-zero exit code is propagated', () async {
      final executor = SshRemotePortExecutor(
        execShell: (command) async =>
            _sshResult(stdout: '', stderr: 'ss: not found', exitCode: 127),
      );
      final result = await executor.exec('ss', const ['-ltnp']);
      expect(result.succeeded, isFalse);
      expect(result.failureDetail, 'ss: not found');
    });

    test('transport exceptions become failure results', () async {
      final executor = SshRemotePortExecutor(
        execShell: (command) async => throw StateError('channel closed'),
      );
      final result = await executor.exec('ss', const ['-ltnp']);
      expect(result.succeeded, isFalse);
      expect(result.stderr, contains('channel closed'));
    });

    test('bounds exec with the timeout', () async {
      final completer = Completer<SSHRunResult>();
      final executor = SshRemotePortExecutor(
        execShell: (command) => completer.future,
        timeout: const Duration(milliseconds: 10),
      );
      final result = await executor.exec('ss', const ['-ltnp']);
      expect(result.succeeded, isFalse);
      expect(result.stderr, contains('timed out'));
      completer.complete(_sshResult(stdout: ''));
      await Future<void>.delayed(Duration.zero);
    });
  });
}
