import 'dart:convert';

import '../../models/port_forward.dart';

/// Parsed `host:port` pair from a tool's address column.
class ParsedPortAddress {
  const ParsedPortAddress({required this.host, required this.port});

  final String host;
  final int port;
}

/// Pure parsers for the output of the OS listening-port tools.
///
/// Every method is static and side-effect free so it can be unit tested with
/// captured tool output — no process spawning, no sockets.
abstract final class PortOutputParser {
  const PortOutputParser._();

  static const _whitespace = r'\s+';

  /// Parses `netstat -ano` output on Windows.
  ///
  /// Keeping only TCP rows in `LISTENING` state (UDP sockets have no state and
  /// are treated as bound listeners unless [includeUdp] is false).
  static List<PortInfo> parseWindowsNetstat(
    String output, {
    bool includeUdp = true,
    Map<int, String>? processNames,
  }) {
    final result = <PortInfo>[];
    final seen = <String>{};
    for (final rawLine in const LineSplitter().convert(output)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tokens = line.split(RegExp(_whitespace));
      if (tokens.length < 4) continue;
      final proto = tokens[0].toUpperCase();
      if (proto != 'TCP' && proto != 'UDP') continue;
      final protocol = proto == 'UDP' ? PortProtocol.udp : PortProtocol.tcp;
      if (protocol == PortProtocol.udp && !includeUdp) continue;
      if (protocol == PortProtocol.tcp) {
        if (tokens.length < 5) continue;
        if (tokens[3].toUpperCase() != 'LISTENING') continue;
      }
      final local = tokens[1];
      final parsed = parseHostPort(local);
      if (parsed == null) continue;
      final pid = int.tryParse(tokens.last);
      final info = PortInfo(
        scope: PortScope.local,
        protocol: protocol,
        port: parsed.port,
        host: parsed.host,
        address: local,
        pid: pid,
        processName: pid == null ? null : processNames?[pid],
      );
      if (seen.add(info.id)) result.add(info);
    }
    return result;
  }

  /// Parses `tasklist /FO CSV /NH` output into `pid -> image name`.
  static Map<int, String> parseTaskListCsv(String output) {
    final names = <int, String>{};
    final pattern = RegExp(r'^"([^"]*)","(\d+)"');
    for (final rawLine in const LineSplitter().convert(output)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final match = pattern.firstMatch(line);
      if (match == null) continue;
      final pid = int.tryParse(match.group(2)!);
      if (pid == null) continue;
      names[pid] = match.group(1)!;
    }
    return names;
  }

  /// Parses `lsof -nP -iTCP -sTCP:LISTEN` output (macOS / Linux).
  static List<PortInfo> parseLsof(String output) {
    final result = <PortInfo>[];
    final seen = <String>{};
    for (final rawLine in const LineSplitter().convert(output)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tokens = line.split(RegExp(_whitespace));
      if (tokens.length < 3) continue;
      final pid = int.tryParse(tokens[1]);
      if (pid == null) continue; // header or malformed row
      final protoIndex = tokens.indexWhere((token) {
        final upper = token.toUpperCase();
        return upper == 'TCP' || upper == 'UDP';
      });
      if (protoIndex < 0 || protoIndex + 1 >= tokens.length) continue;
      final protocol = tokens[protoIndex].toUpperCase() == 'UDP'
          ? PortProtocol.udp
          : PortProtocol.tcp;
      final nameToken = tokens[protoIndex + 1];
      final stateToken = protoIndex + 2 < tokens.length
          ? tokens[protoIndex + 2].toUpperCase()
          : '';
      if (protocol == PortProtocol.tcp &&
          stateToken.isNotEmpty &&
          !stateToken.contains('LISTEN')) {
        continue;
      }
      final parsed = parseHostPort(nameToken);
      if (parsed == null) continue;
      final info = PortInfo(
        scope: PortScope.local,
        protocol: protocol,
        port: parsed.port,
        host: parsed.host,
        address: nameToken,
        pid: pid,
        processName: tokens[0],
      );
      if (seen.add(info.id)) result.add(info);
    }
    return result;
  }

  /// Parses `ss -ltnp` output (Linux and remote Linux hosts).
  static List<PortInfo> parseSs(
    String output, {
    PortScope scope = PortScope.local,
  }) {
    final result = <PortInfo>[];
    final seen = <String>{};
    final processPattern = RegExp(r'\("([^"]*)",pid=(\d+)');
    for (final rawLine in const LineSplitter().convert(output)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tokens = line.split(RegExp(_whitespace));
      if (tokens.length < 5) continue;
      if (tokens[0].toUpperCase() != 'LISTEN') continue;
      final local = tokens[3];
      final parsed = parseHostPort(local);
      if (parsed == null) continue;
      final rest = tokens.length > 5 ? tokens.sublist(5).join(' ') : '';
      final match = processPattern.firstMatch(rest);
      final processName = match?.group(1);
      final pid = match == null ? null : int.tryParse(match.group(2)!);
      final info = PortInfo(
        scope: scope,
        protocol: PortProtocol.tcp,
        port: parsed.port,
        host: parsed.host,
        address: local,
        pid: pid,
        processName: processName,
      );
      if (seen.add(info.id)) result.add(info);
    }
    return result;
  }

  /// Parses `netstat -ltnp` (Linux) / `netstat -ano`-free Unix output.
  static List<PortInfo> parseLinuxNetstat(
    String output, {
    PortScope scope = PortScope.local,
  }) {
    final result = <PortInfo>[];
    final seen = <String>{};
    for (final rawLine in const LineSplitter().convert(output)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final tokens = line.split(RegExp(_whitespace));
      if (tokens.length < 4) continue;
      final protoRaw = tokens[0].toLowerCase();
      final isTcp = protoRaw.startsWith('tcp');
      final isUdp = protoRaw.startsWith('udp');
      if (!isTcp && !isUdp) continue;
      final protocol = isUdp ? PortProtocol.udp : PortProtocol.tcp;
      final local = tokens[3];
      final parsed = parseHostPort(local);
      if (parsed == null) continue;
      final state = tokens.length > 5 ? tokens[5].toUpperCase() : '';
      final isTcpListener = protocol == PortProtocol.tcp;
      if (isTcpListener &&
          state.isNotEmpty &&
          state != 'LISTEN' &&
          state != 'LISTENING') {
        continue;
      }
      String? processName;
      int? pid;
      for (var i = 5; i < tokens.length; i++) {
        final token = tokens[i];
        if (token == '-') continue;
        final slash = token.indexOf('/');
        if (slash <= 0) continue;
        final parsedPid = int.tryParse(token.substring(0, slash));
        if (parsedPid == null) continue;
        pid = parsedPid;
        final name = token.substring(slash + 1);
        if (name.isNotEmpty && name != '-') processName = name;
        break;
      }
      final info = PortInfo(
        scope: scope,
        protocol: protocol,
        port: parsed.port,
        host: parsed.host,
        address: local,
        pid: pid,
        processName: processName,
      );
      if (seen.add(info.id)) result.add(info);
    }
    return result;
  }

  /// Splits a tool address token into normalized host + port.
  ///
  /// Handles `0.0.0.0:80`, `[::]:22`, `:::22`, `*:3000`,
  /// `127.0.0.53%lo:53`. Returns `null` when no numeric port is present.
  static ParsedPortAddress? parseHostPort(String raw) {
    var token = raw.trim();
    if (token.isEmpty) return null;
    // Drop trailing scope/zone suffix on the whole token (`[fe80::1%25lo]`).
    if (token.startsWith('[')) {
      final close = token.indexOf(']');
      if (close < 0) return null;
      final host = token.substring(1, close);
      final rest = token.substring(close + 1);
      if (!rest.startsWith(':')) return null;
      final port = int.tryParse(rest.substring(1));
      if (port == null) return null;
      return ParsedPortAddress(host: _normalizeHost(host), port: port);
    }
    final colon = token.lastIndexOf(':');
    if (colon < 0) return null;
    final port = int.tryParse(token.substring(colon + 1));
    if (port == null) return null;
    final host = _normalizeHost(token.substring(0, colon));
    return ParsedPortAddress(host: host, port: port);
  }

  static String _normalizeHost(String host) {
    var value = host.trim();
    final zone = value.indexOf('%');
    if (zone > 0) value = value.substring(0, zone);
    if (value == '*' || value.isEmpty) return '*';
    return value;
  }
}
