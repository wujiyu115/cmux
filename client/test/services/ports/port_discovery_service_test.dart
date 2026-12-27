import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/port_forward.dart';
import 'package:teampilot/services/ports/port_command_runner.dart';
import 'package:teampilot/services/ports/port_discovery_service.dart';

const _windowsNetstat = '''
  Proto  Local Address          Foreign Address        State           PID
  TCP    0.0.0.0:135            0.0.0.0:0              LISTENING       1080
  TCP    127.0.0.1:3000         0.0.0.0:0              LISTENING       4321
  TCP    127.0.0.1:5173         127.0.0.1:50000        ESTABLISHED     9876
''';

const _taskList = '''
"svchost.exe","1080","Services","0","12,000 K"
"chrome.exe","4321","Console","1","123,456 K"
''';

const _ss = '''
State  Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
LISTEN 0      511          0.0.0.0:80         0.0.0.0:*     users:(("nginx",pid=1234,fd=6))
LISTEN 0      128             [::]:22            [::]:*     users:(("sshd",pid=99,fd=3))
''';

const _lsof = '''
COMMAND   PID   USER   FD   TYPE             DEVICE SIZE/OFF NODE NAME
node    4321 hhoa   23u  IPv4 0x8f1a2b3c4d5e6f70      0t0  TCP *:3000 (LISTEN)
''';

const _linuxNetstat = '''
Proto Recv-Q Send-Q Local Address           Foreign Address         State       PID/Program name
tcp        0      0 0.0.0.0:22              0.0.0.0:*               LISTEN      1234/sshd
''';

/// Records every invocation and answers from a fixed `exe args` map.
class _FakeRunner implements PortCommandRunner {
  _FakeRunner(this.responses);

  final Map<String, PortCommandResult> responses;
  final List<String> calls = <String>[];

  @override
  Future<PortCommandResult> run(
    String executable,
    List<String> arguments,
  ) async {
    final key = '$executable ${arguments.join(' ')}';
    calls.add(key);
    return responses[key] ??
        PortCommandResult.failure('not found: $executable');
  }
}

PortDiscoveryService _service(_FakeRunner runner, PortHostPlatform platform) {
  return PortDiscoveryService(runner: runner, platform: platform);
}

void main() {
  group('windows discovery', () {
    test('runs netstat -ano then tasklist for process names', () async {
      final runner = _FakeRunner({
        'netstat -ano': const PortCommandResult(
          exitCode: 0,
          stdout: _windowsNetstat,
        ),
        'tasklist /FO CSV /NH': const PortCommandResult(
          exitCode: 0,
          stdout: _taskList,
        ),
      });
      final result = await _service(
        runner,
        PortHostPlatform.windows,
      ).discoverLocal();
      expect(result.failed, isFalse);
      expect(result.ports, hasLength(2));
      expect(result.ports.map((p) => p.port), [135, 3000]);
      expect(result.ports.last.processName, 'chrome.exe');
      expect(result.ports.first.processName, 'svchost.exe');
      expect(runner.calls, ['netstat -ano', 'tasklist /FO CSV /NH']);
    });

    test('missing netstat reports an error and skips tasklist', () async {
      final runner = _FakeRunner({});
      final result = await _service(
        runner,
        PortHostPlatform.windows,
      ).discoverLocal();
      expect(result.failed, isTrue);
      expect(result.ports, isEmpty);
      expect(result.error, contains('not found'));
      expect(runner.calls, ['netstat -ano']);
    });

    test(
      'tasklist failure still returns ports without process names',
      () async {
        final runner = _FakeRunner({
          'netstat -ano': const PortCommandResult(
            exitCode: 0,
            stdout: _windowsNetstat,
          ),
        });
        final result = await _service(
          runner,
          PortHostPlatform.windows,
        ).discoverLocal();
        expect(result.failed, isFalse);
        expect(result.ports, hasLength(2));
        expect(result.ports.every((p) => p.processName == null), isTrue);
      },
    );
  });

  group('macos discovery', () {
    test('runs lsof with argv list and parses listeners', () async {
      final runner = _FakeRunner({
        'lsof -nP -iTCP -sTCP:LISTEN': const PortCommandResult(
          exitCode: 0,
          stdout: _lsof,
        ),
      });
      final result = await _service(
        runner,
        PortHostPlatform.macos,
      ).discoverLocal();
      expect(result.failed, isFalse);
      expect(result.ports.single.port, 3000);
      expect(result.ports.single.processName, 'node');
      expect(runner.calls, ['lsof -nP -iTCP -sTCP:LISTEN']);
    });

    test('lsof exit 1 with empty stdout means no listeners', () async {
      final runner = _FakeRunner({
        'lsof -nP -iTCP -sTCP:LISTEN': const PortCommandResult(exitCode: 1),
      });
      final result = await _service(
        runner,
        PortHostPlatform.macos,
      ).discoverLocal();
      expect(result.failed, isFalse);
      expect(result.ports, isEmpty);
    });

    test('lsof missing tool reports an error', () async {
      final runner = _FakeRunner({});
      final result = await _service(
        runner,
        PortHostPlatform.macos,
      ).discoverLocal();
      expect(result.failed, isTrue);
      expect(result.error, isNotNull);
    });
  });

  group('linux discovery', () {
    test('uses ss when available', () async {
      final runner = _FakeRunner({
        'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _ss),
      });
      final result = await _service(
        runner,
        PortHostPlatform.linux,
      ).discoverLocal();
      expect(result.failed, isFalse);
      expect(result.ports.map((p) => p.port), [80, 22]);
      expect(result.ports.map((p) => p.scope), everyElement(PortScope.local));
      expect(runner.calls, ['ss -ltnp']);
    });

    test('falls back to netstat -ltnp when ss fails', () async {
      final runner = _FakeRunner({
        'netstat -ltnp': const PortCommandResult(
          exitCode: 0,
          stdout: _linuxNetstat,
        ),
      });
      final result = await _service(
        runner,
        PortHostPlatform.linux,
      ).discoverLocal();
      expect(result.failed, isFalse);
      expect(result.ports.single.port, 22);
      expect(runner.calls, ['ss -ltnp', 'netstat -ltnp']);
    });

    test('reports error when both tools are missing', () async {
      final runner = _FakeRunner({});
      final result = await _service(
        runner,
        PortHostPlatform.linux,
      ).discoverLocal();
      expect(result.failed, isTrue);
      expect(result.ports, isEmpty);
      expect(runner.calls, ['ss -ltnp', 'netstat -ltnp']);
    });
  });

  group('LocalPortCommandRunner', () {
    test('returns a failure result on missing executable', () async {
      final runner = LocalPortCommandRunner(
        processInvoker: (executable, arguments, {runInShell = false}) async {
          throw ProcessException(executable, arguments, 'not found');
        },
        timeout: const Duration(milliseconds: 50),
      );
      final result = await runner.run('ss', const ['-ltnp']);
      expect(result.succeeded, isFalse);
      expect(result.stderr, contains('not found'));
      expect(runner.timeout, const Duration(milliseconds: 50));
    });

    test('bounds the command with the timeout', () async {
      final completer = Completer<ProcessResult>();
      final runner = LocalPortCommandRunner(
        processInvoker: (executable, arguments, {runInShell = false}) =>
            completer.future,
        timeout: const Duration(milliseconds: 10),
      );
      final result = await runner.run('ss', const ['-ltnp']);
      expect(result.succeeded, isFalse);
      expect(result.stderr, contains('timed out'));
      // Release the dangling future so no async work is left behind.
      completer.complete(ProcessResult(0, 0, '', ''));
      await Future<void>.delayed(Duration.zero);
    });

    test('never runs through a shell and keeps argv intact', () async {
      var seenRunInShell = true;
      List<String>? seenArguments;
      final runner = LocalPortCommandRunner(
        processInvoker: (executable, arguments, {runInShell = false}) async {
          seenRunInShell = runInShell;
          seenArguments = List<String>.of(arguments);
          return ProcessResult(1, 0, 'out', '');
        },
      );
      final result = await runner.run('ss', const ['-ltnp']);
      expect(result.succeeded, isTrue);
      expect(seenRunInShell, isFalse);
      expect(seenArguments, ['-ltnp']);
      expect(result.stdout, 'out');
    });

    test('converts invalid UTF-8 bytes instead of throwing', () async {
      final runner = LocalPortCommandRunner(
        processInvoker: (executable, arguments, {runInShell = false}) async {
          return ProcessResult(1, 0, [0xff, 0xfe], '');
        },
      );
      final result = await runner.run('ss', const ['-ltnp']);
      expect(result.succeeded, isTrue);
      expect(result.stdout, isNotEmpty);
    });
  });
}
