import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// Where a listening port was discovered.
enum PortScope {
  /// A listener on the machine running TeamPilot.
  local,

  /// A listener on a remote host reached over SSH.
  remote,
}

/// Transport protocol of a listening socket.
enum PortProtocol {
  tcp,
  udp;

  /// Stable lowercase wire name used in ids and JSON.
  String get wireName => name;

  /// Parses `tcp`/`TCP`/`udp`/`UDP`; defaults to [PortProtocol.tcp].
  static PortProtocol fromWire(Object? value) {
    final text = value?.toString().trim().toLowerCase() ?? '';
    return text == 'udp' ? PortProtocol.udp : PortProtocol.tcp;
  }
}

/// Direction of a port forward.
///
/// * [localToRemote] — `ssh -L`: bind a local port, tunnel each connection to
///   `remoteHost:remotePort`.
/// * [remoteToLocal] — `ssh -R`: ask the remote host to bind `remotePort` and
///   relay each inbound connection to `localHost:localPort`.
enum PortForwardDirection {
  localToRemote,
  remoteToLocal;

  static PortForwardDirection fromWire(Object? value) {
    final text = value?.toString().trim().toLowerCase() ?? '';
    return text == 'remoteToLocal'.toLowerCase()
        ? PortForwardDirection.remoteToLocal
        : PortForwardDirection.localToRemote;
  }
}

/// Lifecycle of one port forward owned by `PortForwardManager`.
enum PortForwardStatus {
  starting,
  active,
  stopping,
  stopped,
  failed;

  bool get isTerminal =>
      this == PortForwardStatus.stopped || this == PortForwardStatus.failed;

  bool get isBusy =>
      this == PortForwardStatus.starting || this == PortForwardStatus.stopping;

  static PortForwardStatus fromWire(Object? value) {
    final text = value?.toString().trim().toLowerCase() ?? '';
    for (final status in PortForwardStatus.values) {
      if (status.name.toLowerCase() == text) return status;
    }
    return PortForwardStatus.starting;
  }
}

/// Declarative description of a port forward requested by the user.
@immutable
class PortForwardConfig extends Equatable {
  const PortForwardConfig({
    required this.localPort,
    required this.remoteHost,
    required this.remotePort,
    this.localHost = defaultLocalHost,
    this.direction = PortForwardDirection.localToRemote,
  });

  static const int minPort = 1;
  static const int maxPort = 65535;
  static const String defaultLocalHost = '127.0.0.1';

  /// Local side port. `0` means "allocate a free port".
  final int localPort;

  /// Local bind host (for [PortForwardDirection.localToRemote]) or local target
  /// host (for [PortForwardDirection.remoteToLocal]).
  final String localHost;

  /// Remote target host (for [PortForwardDirection.localToRemote]) or remote
  /// bind host (for [PortForwardDirection.remoteToLocal]).
  final String remoteHost;

  /// Remote side port — always a concrete port in
  /// [minPort]..[maxPort].
  final int remotePort;

  final PortForwardDirection direction;

  /// True when the local port should be picked by the OS/allocator.
  bool get autoLocalPort => localPort == 0;

  /// Pure validation used by both the manager and the add-forward form.
  bool get isValid {
    if (remotePort < minPort || remotePort > maxPort) return false;
    if (localPort < 0 || localPort > maxPort) return false;
    if (remoteHost.trim().isEmpty) return false;
    if (direction == PortForwardDirection.remoteToLocal) {
      if (localPort < minPort) return false;
      if (localHost.trim().isEmpty) return false;
    }
    return true;
  }

  /// Why [isValid] is false, or `null` when valid. Kept technical (no UI text);
  /// the panel maps it onto localized messages.
  String? get validationError {
    if (remoteHost.trim().isEmpty) return 'remoteHost is empty';
    if (remotePort < minPort || remotePort > maxPort) {
      return 'remotePort out of range';
    }
    if (localPort < 0 || localPort > maxPort) return 'localPort out of range';
    if (direction == PortForwardDirection.remoteToLocal) {
      if (localPort < minPort) return 'localPort is required';
      if (localHost.trim().isEmpty) return 'localHost is empty';
    }
    return null;
  }

  PortForwardConfig copyWith({
    int? localPort,
    String? localHost,
    String? remoteHost,
    int? remotePort,
    PortForwardDirection? direction,
  }) {
    return PortForwardConfig(
      localPort: localPort ?? this.localPort,
      localHost: localHost ?? this.localHost,
      remoteHost: remoteHost ?? this.remoteHost,
      remotePort: remotePort ?? this.remotePort,
      direction: direction ?? this.direction,
    );
  }

  Map<String, Object?> toJson() => {
    'localPort': localPort,
    'localHost': localHost,
    'remoteHost': remoteHost,
    'remotePort': remotePort,
    'direction': direction.name,
  };

  factory PortForwardConfig.fromJson(Map<String, Object?> json) {
    return PortForwardConfig(
      localPort: _asInt(json['localPort']),
      localHost: json['localHost']?.toString() ?? defaultLocalHost,
      remoteHost: json['remoteHost']?.toString() ?? '',
      remotePort: _asInt(json['remotePort']),
      direction: PortForwardDirection.fromWire(json['direction']),
    );
  }

  /// `127.0.0.1:8080 -> remote:80` style summary.
  String get label =>
      '$localHost:${autoLocalPort ? 'auto' : localPort}'
      ' -> $remoteHost:$remotePort';

  @override
  List<Object?> get props => [
    localPort,
    localHost,
    remoteHost,
    remotePort,
    direction,
  ];
}

/// Runtime state of one managed forward.
@immutable
class PortForwardEntry extends Equatable {
  const PortForwardEntry({
    required this.id,
    required this.config,
    this.status = PortForwardStatus.starting,
    this.boundLocalPort,
    this.error,
    this.startedAt,
  });

  final String id;
  final PortForwardConfig config;
  final PortForwardStatus status;

  /// Local port actually bound (resolved after allocation/collision handling).
  final int? boundLocalPort;

  final String? error;
  final DateTime? startedAt;

  bool get isActive => status == PortForwardStatus.active;

  /// Port the user should connect to on the local side.
  int get effectiveLocalPort => boundLocalPort ?? config.localPort;

  PortForwardEntry copyWith({
    PortForwardStatus? status,
    int? boundLocalPort,
    String? error,
    bool clearError = false,
    DateTime? startedAt,
  }) {
    return PortForwardEntry(
      id: id,
      config: config,
      status: status ?? this.status,
      boundLocalPort: boundLocalPort ?? this.boundLocalPort,
      error: clearError ? null : (error ?? this.error),
      startedAt: startedAt ?? this.startedAt,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'config': config.toJson(),
    'status': status.name,
    'boundLocalPort': boundLocalPort,
    'error': error,
    'startedAt': startedAt?.toIso8601String(),
  };

  factory PortForwardEntry.fromJson(Map<String, Object?> json) {
    final rawConfig = json['config'];
    final startedAtRaw = json['startedAt']?.toString();
    return PortForwardEntry(
      id: json['id']?.toString() ?? '',
      config: PortForwardConfig.fromJson(
        rawConfig is Map ? rawConfig.cast<String, Object?>() : const {},
      ),
      status: PortForwardStatus.fromWire(json['status']),
      boundLocalPort: json['boundLocalPort'] == null
          ? null
          : _asInt(json['boundLocalPort']),
      error: json['error']?.toString(),
      startedAt: startedAtRaw == null ? null : DateTime.tryParse(startedAtRaw),
    );
  }

  @override
  List<Object?> get props => [
    id,
    config,
    status,
    boundLocalPort,
    error,
    startedAt,
  ];
}

/// One discovered listening port (local or remote).
@immutable
class PortInfo extends Equatable {
  const PortInfo({
    required this.port,
    this.scope = PortScope.local,
    this.protocol = PortProtocol.tcp,
    this.host = '',
    this.address,
    this.processName,
    this.pid,
    this.forward,
    this.forwardStatus,
  });

  final PortScope scope;
  final PortProtocol protocol;

  /// Port number the socket listens on.
  final int port;

  /// Normalized bind host (`0.0.0.0`, `127.0.0.1`, `::`, `*`, …). May be empty
  /// when the discovery tool omitted it.
  final String host;

  /// Raw `host:port` address string reported by the discovery tool, if any.
  final String? address;

  final String? processName;
  final int? pid;

  /// Forward configuration bound to this listener, when the listener is one of
  /// our own forwarded ports.
  final PortForwardConfig? forward;

  /// Status of [forward], when set.
  final PortForwardStatus? forwardStatus;

  bool get isRemote => scope == PortScope.remote;

  String get displayAddress {
    final raw = address;
    if (raw != null && raw.isNotEmpty) return raw;
    final h = host.isEmpty ? '*' : host;
    return protocol == PortProtocol.tcp ? '$h:$port' : '$h:$port/udp';
  }

  String get displayProcess {
    final name = (processName ?? '').trim();
    final pidValue = pid;
    if (name.isEmpty && pidValue == null) return '';
    if (pidValue == null) return name;
    if (name.isEmpty) return 'pid $pidValue';
    return '$name (pid $pidValue)';
  }

  /// Stable identity used for widget keys and list diffing.
  String get id {
    final pidPart = pid == null ? '' : '-$pid';
    return '${scope.name}-${protocol.name}-${host.isEmpty ? '*' : host}-$port$pidPart';
  }

  PortInfo copyWith({
    PortScope? scope,
    PortProtocol? protocol,
    int? port,
    String? host,
    String? address,
    String? processName,
    int? pid,
    PortForwardConfig? forward,
    PortForwardStatus? forwardStatus,
  }) {
    return PortInfo(
      scope: scope ?? this.scope,
      protocol: protocol ?? this.protocol,
      port: port ?? this.port,
      host: host ?? this.host,
      address: address ?? this.address,
      processName: processName ?? this.processName,
      pid: pid ?? this.pid,
      forward: forward ?? this.forward,
      forwardStatus: forwardStatus ?? this.forwardStatus,
    );
  }

  Map<String, Object?> toJson() => {
    'scope': scope.name,
    'protocol': protocol.name,
    'port': port,
    'host': host,
    'address': address,
    'processName': processName,
    'pid': pid,
    'forward': forward?.toJson(),
    'forwardStatus': forwardStatus?.name,
  };

  factory PortInfo.fromJson(Map<String, Object?> json) {
    final rawForward = json['forward'];
    return PortInfo(
      scope: json['scope']?.toString() == PortScope.remote.name
          ? PortScope.remote
          : PortScope.local,
      protocol: PortProtocol.fromWire(json['protocol']),
      port: _asInt(json['port']),
      host: json['host']?.toString() ?? '',
      address: json['address']?.toString(),
      processName: json['processName']?.toString(),
      pid: json['pid'] == null ? null : _asInt(json['pid']),
      forward: rawForward is Map
          ? PortForwardConfig.fromJson(rawForward.cast<String, Object?>())
          : null,
      forwardStatus: json['forwardStatus'] == null
          ? null
          : PortForwardStatus.fromWire(json['forwardStatus']),
    );
  }

  @override
  List<Object?> get props => [
    scope,
    protocol,
    port,
    host,
    address,
    processName,
    pid,
    forward,
    forwardStatus,
  ];
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString().trim() ?? '') ?? 0;
}
