import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/models/port_forward.dart';
import 'package:teampilot/services/ports/port_output_parser.dart';

const _windowsNetstat = '''
Active Connections

  Proto  Local Address          Foreign Address        State           PID
  TCP    0.0.0.0:135            0.0.0.0:0              LISTENING       1080
  TCP    127.0.0.1:3000         0.0.0.0:0              LISTENING       4321
  TCP    127.0.0.1:5173         127.0.0.1:50000        ESTABLISHED     9876
  TCP    [::]:135               [::]:0                 LISTENING       1080
  TCP    [::1]:8080             [::]:0                 LISTENING       2222
  UDP    0.0.0.0:5353           *:*                                    4444
''';

const _taskList = '''
"chrome.exe","4321","Console","1","123,456 K"
"svchost.exe","1080","Services","0","12,000 K"
"node.exe","2222","Console","1","88,000 K"
''';

const _lsof = '''
COMMAND   PID   USER   FD   TYPE             DEVICE SIZE/OFF NODE NAME
node    4321 hhoa   23u  IPv4 0x8f1a2b3c4d5e6f70      0t0  TCP *:3000 (LISTEN)
node    4321 hhoa   24u  IPv6 0x8f1a2b3c4d5e6f71      0t0  TCP [::1]:8080 (LISTEN)
python  2222 hhoa    4u  IPv4 0x8f1a2b3c4d5e6f72      0t0  TCP 127.0.0.1:5000 (LISTEN)
postgres 555 hhoa    7u  IPv4 0x8f1a2b3c4d5e6f73      0t0  TCP 127.0.0.1:5432 (ESTABLISHED)
''';

const _ss = '''
State  Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
LISTEN 0      511          0.0.0.0:80         0.0.0.0:*     users:(("nginx",pid=1234,fd=6))
LISTEN 0      128             [::]:22            [::]:*     users:(("sshd",pid=99,fd=3))
LISTEN 0      4096   127.0.0.53%lo:53      0.0.0.0:*     users:(("systemd-resolve",pid=555,fd=12))
LISTEN 0      244          127.0.0.1:5432     0.0.0.0:*
ESTAB  0      0          127.0.0.1:5432     127.0.0.1:50000
''';

const _linuxNetstat = '''
Active Internet connections (only servers)
Proto Recv-Q Send-Q Local Address           Foreign Address         State       PID/Program name
tcp        0      0 0.0.0.0:22              0.0.0.0:*               LISTEN      1234/sshd
tcp6       0      0 :::80                   :::*                    LISTEN      4321/nginx
udp        0      0 0.0.0.0:68              0.0.0.0:*                           5678/dhclient
tcp        0      0 127.0.0.1:5432          127.0.0.1:50000         ESTABLISHED 555/postgres
''';

void main() {
  group('parseHostPort', () {
    test('parses IPv4, IPv6, wildcard and scoped addresses', () {
      expect(
        PortOutputParser.parseHostPort('0.0.0.0:80'),
        isA<ParsedPortAddress>()
            .having((a) => a.host, 'host', '0.0.0.0')
            .having((a) => a.port, 'port', 80),
      );
      expect(
        PortOutputParser.parseHostPort('[::1]:8080'),
        isA<ParsedPortAddress>()
            .having((a) => a.host, 'host', '::1')
            .having((a) => a.port, 'port', 8080),
      );
      expect(
        PortOutputParser.parseHostPort('*:3000'),
        isA<ParsedPortAddress>()
            .having((a) => a.host, 'host', '*')
            .having((a) => a.port, 'port', 3000),
      );
      expect(
        PortOutputParser.parseHostPort('127.0.0.53%lo:53'),
        isA<ParsedPortAddress>()
            .having((a) => a.host, 'host', '127.0.0.53')
            .having((a) => a.port, 'port', 53),
      );
      expect(PortOutputParser.parseHostPort('0.0.0.0:*'), isNull);
      expect(PortOutputParser.parseHostPort('garbage'), isNull);
    });
  });

  group('parseWindowsNetstat', () {
    test('keeps only listening TCP rows and UDP sockets', () {
      final ports = PortOutputParser.parseWindowsNetstat(_windowsNetstat);
      expect(ports, hasLength(5));
      final tcp = ports.where((p) => p.protocol == PortProtocol.tcp).toList();
      expect(tcp.map((p) => p.port), [135, 3000, 135, 8080]);
      expect(tcp.every((p) => p.scope == PortScope.local), isTrue);
      expect(tcp.map((p) => p.host), ['0.0.0.0', '127.0.0.1', '::', '::1']);
      expect(tcp.map((p) => p.pid), [1080, 4321, 1080, 2222]);
      // ESTABLISHED row is excluded.
      expect(ports.any((p) => p.port == 5173), isFalse);
      final udp = ports.singleWhere((p) => p.protocol == PortProtocol.udp);
      expect(udp.port, 5353);
      expect(udp.pid, 4444);
    });

    test('can drop UDP rows', () {
      final ports = PortOutputParser.parseWindowsNetstat(
        _windowsNetstat,
        includeUdp: false,
      );
      expect(ports, hasLength(4));
      expect(ports.every((p) => p.protocol == PortProtocol.tcp), isTrue);
    });

    test('enriches process names from tasklist output', () {
      final names = PortOutputParser.parseTaskListCsv(_taskList);
      expect(names[4321], 'chrome.exe');
      expect(names[1080], 'svchost.exe');
      expect(names[2222], 'node.exe');
      final ports = PortOutputParser.parseWindowsNetstat(
        _windowsNetstat,
        processNames: names,
      );
      final port3000 = ports.singleWhere((p) => p.port == 3000);
      expect(port3000.processName, 'chrome.exe');
      expect(port3000.displayProcess, 'chrome.exe (pid 4321)');
      final port5353 = ports.singleWhere((p) => p.protocol == PortProtocol.udp);
      expect(port5353.processName, isNull);
    });

    test('ignores junk lines', () {
      final ports = PortOutputParser.parseWindowsNetstat(
        'Active Connections\n\nnot a row\n  TCP  oops\n',
      );
      expect(ports, isEmpty);
    });
  });

  group('parseLsof', () {
    test('parses listeners and skips established rows', () {
      final ports = PortOutputParser.parseLsof(_lsof);
      expect(ports, hasLength(3));
      final byPort = {for (final p in ports) p.port: p};
      expect(byPort[3000]!.processName, 'node');
      expect(byPort[3000]!.pid, 4321);
      expect(byPort[3000]!.host, '*');
      expect(byPort[8080]!.host, '::1');
      expect(byPort[5000]!.pid, 2222);
      expect(byPort.containsKey(5432), isFalse);
      expect(ports.every((p) => p.protocol == PortProtocol.tcp), isTrue);
    });

    test('returns empty for header only', () {
      expect(
        PortOutputParser.parseLsof(
          'COMMAND   PID   USER   FD   TYPE  DEVICE SIZE/OFF NODE NAME\n',
        ),
        isEmpty,
      );
    });
  });

  group('parseSs', () {
    test('parses listening rows with and without process info', () {
      final ports = PortOutputParser.parseSs(_ss);
      expect(ports, hasLength(4));
      final byPort = {for (final p in ports) p.port: p};
      expect(byPort[80]!.processName, 'nginx');
      expect(byPort[80]!.pid, 1234);
      expect(byPort[22]!.host, '::');
      expect(byPort[22]!.processName, 'sshd');
      expect(byPort[53]!.host, '127.0.0.53');
      expect(byPort[53]!.pid, 555);
      expect(byPort[5432]!.processName, isNull);
      expect(byPort[5432]!.pid, isNull);
      expect(byPort.keys, isNot(contains(50000)));
    });

    test('marks scope for remote scans', () {
      final ports = PortOutputParser.parseSs(_ss, scope: PortScope.remote);
      expect(ports.every((p) => p.scope == PortScope.remote), isTrue);
      expect(ports.every((p) => p.id.startsWith('remote-')), isTrue);
    });
  });

  group('parseLinuxNetstat', () {
    test('parses tcp/tcp6/udp listener rows', () {
      final ports = PortOutputParser.parseLinuxNetstat(_linuxNetstat);
      expect(ports, hasLength(3));
      final byPort = {for (final p in ports) p.port: p};
      expect(byPort[22]!.processName, 'sshd');
      expect(byPort[22]!.pid, 1234);
      expect(byPort[80]!.host, '::');
      expect(byPort[80]!.processName, 'nginx');
      expect(byPort[68]!.protocol, PortProtocol.udp);
      expect(byPort[68]!.processName, 'dhclient');
      expect(byPort[68]!.pid, 5678);
      expect(byPort.containsKey(50000), isFalse);
    });
  });

  group('PortInfo model', () {
    test('round-trips through JSON with equality', () {
      const info = PortInfo(
        scope: PortScope.remote,
        protocol: PortProtocol.tcp,
        port: 8080,
        host: '127.0.0.1',
        address: '127.0.0.1:8080',
        processName: 'node',
        pid: 42,
        forward: PortForwardConfig(
          localPort: 18080,
          remoteHost: 'example.com',
          remotePort: 8080,
        ),
        forwardStatus: PortForwardStatus.active,
      );
      final decoded = PortInfo.fromJson(info.toJson());
      expect(decoded, info);
      expect(decoded.displayAddress, '127.0.0.1:8080');
      expect(decoded.displayProcess, 'node (pid 42)');
      expect(decoded.id, 'remote-tcp-127.0.0.1-8080-42');
    });

    test('PortForwardConfig validates ranges and host', () {
      const valid = PortForwardConfig(
        localPort: 18080,
        remoteHost: 'example.com',
        remotePort: 80,
      );
      expect(valid.isValid, isTrue);
      expect(valid.validationError, isNull);
      const auto = PortForwardConfig(
        localPort: 0,
        remoteHost: '127.0.0.1',
        remotePort: 5432,
      );
      expect(auto.autoLocalPort, isTrue);
      expect(auto.isValid, isTrue);
      const badPort = PortForwardConfig(
        localPort: 18080,
        remoteHost: 'example.com',
        remotePort: 70000,
      );
      expect(badPort.isValid, isFalse);
      expect(badPort.validationError, 'remotePort out of range');
      const noHost = PortForwardConfig(
        localPort: 18080,
        remoteHost: '   ',
        remotePort: 80,
      );
      expect(noHost.isValid, isFalse);
      expect(noHost.validationError, 'remoteHost is empty');
      expect(PortForwardConfig.fromJson(valid.toJson()), valid);
    });

    test('PortForwardEntry serializes and copies', () {
      final entry = PortForwardEntry(
        id: 'fwd-1',
        config: const PortForwardConfig(
          localPort: 0,
          remoteHost: 'example.com',
          remotePort: 443,
        ),
        status: PortForwardStatus.active,
        boundLocalPort: 19000,
        startedAt: DateTime.utc(2024, 1, 2, 3, 4, 5),
      );
      final decoded = PortForwardEntry.fromJson(entry.toJson());
      expect(decoded, entry);
      expect(entry.effectiveLocalPort, 19000);
      final failed = entry.copyWith(
        status: PortForwardStatus.failed,
        error: 'boom',
      );
      expect(failed.status, PortForwardStatus.failed);
      expect(failed.error, 'boom');
      expect(failed.copyWith(clearError: true).error, isNull);
      expect(failed.effectiveLocalPort, 19000);
    });
  });
}
