import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/pane_mode.dart';

/// A desktop the mobile client has paired with, pinned locally so future
/// connects skip the QR step: the host static public key (MITM pin), the LAN
/// URLs last seen, and the device credential to re-auth with.
class PairedDesktop {
  const PairedDesktop({
    required this.id,
    required this.name,
    required this.wsUrls,
    required this.hostPublicKeyB64,
    required this.deviceToken,
    this.resumeSecret,
    this.lastConnectedAt,
    this.lastConnectedUrl,
    this.pinnedWorkspaceIds = const {},
    this.newTabMode = PaneMode.chat,
  });

  final String id;
  final String name;
  final List<String> wsUrls;
  final String hostPublicKeyB64;
  final String deviceToken;
  final String? resumeSecret;

  /// Last successful connect, stamped locally (the host reports nothing here).
  /// Null for desktops paired before this field existed.
  final DateTime? lastConnectedAt;

  /// Which of [wsUrls] actually worked last time.
  ///
  /// A host that listens on every interface advertises every local address, and
  /// `wsUrls.first` is regularly a dead VPN route rather than the reachable
  /// address — surfacing it sends the user chasing the wrong IP. Null for
  /// desktops paired before this field existed.
  final String? lastConnectedUrl;

  /// Device-local favorites for this pairing. No workspace paths or titles.
  final Set<String> pinnedWorkspaceIds;

  /// Mobile launch mode saved separately for each paired desktop.
  final PaneMode newTabMode;

  /// Address to show for this desktop: the one that last worked, else the first
  /// advertised candidate, else the bare id.
  String get displayUrl =>
      lastConnectedUrl ?? (wsUrls.isEmpty ? id : wsUrls.first);

  /// URLs to dial, best first.
  ///
  /// A desktop with several NICs advertises several addresses and the first is
  /// regularly a dead VPN/virtual route — every reconnect that starts at
  /// `wsUrls.first` pays a connect timeout before reaching the address that
  /// worked last time. Leading with [lastConnectedUrl] turns that into a single
  /// attempt, and the rest stay as fallbacks.
  List<String> get connectCandidates {
    final last = lastConnectedUrl;
    if (last == null || last.isEmpty) return wsUrls;
    return [last, ...wsUrls.where((url) => url != last)];
  }

  PairedDesktop copyWith({
    String? name,
    List<String>? wsUrls,
    String? resumeSecret,
    DateTime? lastConnectedAt,
    String? lastConnectedUrl,
    Set<String>? pinnedWorkspaceIds,
    PaneMode? newTabMode,
  }) => PairedDesktop(
    id: id,
    name: name ?? this.name,
    wsUrls: wsUrls ?? this.wsUrls,
    hostPublicKeyB64: hostPublicKeyB64,
    deviceToken: deviceToken,
    resumeSecret: resumeSecret ?? this.resumeSecret,
    lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
    lastConnectedUrl: lastConnectedUrl ?? this.lastConnectedUrl,
    pinnedWorkspaceIds: pinnedWorkspaceIds ?? this.pinnedWorkspaceIds,
    newTabMode: newTabMode ?? this.newTabMode,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'wsUrls': wsUrls,
    'pk': hostPublicKeyB64,
    'deviceToken': deviceToken,
    if (resumeSecret != null) 'resume': resumeSecret,
    if (lastConnectedAt != null)
      'lastConnectedAt': lastConnectedAt!.millisecondsSinceEpoch,
    if (lastConnectedUrl != null) 'lastConnectedUrl': lastConnectedUrl,
    if (pinnedWorkspaceIds.isNotEmpty) 'pins': pinnedWorkspaceIds.toList(),
    'newTabMode': newTabMode.wire,
  };

  static PairedDesktop? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final pk = raw['pk'];
    final token = raw['deviceToken'];
    final pins = raw['pins'];
    if (id is! String || pk is! String || token is! String) return null;
    return PairedDesktop(
      id: id,
      name: raw['name'] is String ? raw['name'] as String : id,
      wsUrls:
          (raw['wsUrls'] as List?)?.whereType<String>().toList() ?? const [],
      hostPublicKeyB64: pk,
      deviceToken: token,
      // Older pairings omitted the mode when the desktop chose it.
      newTabMode: raw['newTabMode'] == PaneMode.terminal.wire
          ? PaneMode.terminal
          : PaneMode.chat,
      pinnedWorkspaceIds: pins is List
          ? Set<String>.unmodifiable(
              pins.whereType<String>().where((id) => id.isNotEmpty),
            )
          : const {},
      resumeSecret: raw['resume'] is String ? raw['resume'] as String : null,
      lastConnectedAt: _readTimestamp(raw['lastConnectedAt']),
      lastConnectedUrl: raw['lastConnectedUrl'] is String
          ? raw['lastConnectedUrl'] as String
          : null,
    );
  }

  /// Tolerant read: epoch millis (what we write), an ISO string (hand-edited
  /// blobs), missing key (pre-field pairings), or junk → null.
  static DateTime? _readTimestamp(Object? raw) {
    if (raw is int) return DateTime.fromMillisecondsSinceEpoch(raw);
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }
}

/// Control-plane settings for pairing: the host on/off switch (desktop) and the
/// paired-desktop list (mobile). JSON blob under one versioned key, matching
/// [AppSettingsRepository]'s shape.
abstract class PairingSettingsRepository {
  Future<bool> loadPairingHostEnabled();
  Future<void> savePairingHostEnabled(bool value);

  /// Address the offer should advertise ("此电脑的地址"), or null for every
  /// interface.
  ///
  /// A desktop with a VPN or a virtual adapter advertises several addresses,
  /// and the phone pays a connect timeout on each dead route before reaching
  /// the reachable one. Picking one here collapses that to a single attempt.
  Future<String?> loadPairingHostAddress();
  Future<void> savePairingHostAddress(String? address);

  Future<List<PairedDesktop>> loadPairedDesktops();
  Future<void> savePairedDesktops(List<PairedDesktop> desktops);
}

class SharedPrefsPairingSettingsRepository
    implements PairingSettingsRepository {
  const SharedPrefsPairingSettingsRepository(this._preferences);

  static const storageKey = 'teampilot.pairing_settings.v1';
  static const _hostEnabledKey = 'hostEnabled';
  static const _hostAddressKey = 'hostAddress';
  static const _pairedDesktopsKey = 'pairedDesktops';

  final SharedPreferences _preferences;

  @override
  Future<bool> loadPairingHostEnabled() async =>
      _readMap()[_hostEnabledKey] == true;

  @override
  Future<void> savePairingHostEnabled(bool value) async {
    final current = _readMap();
    current[_hostEnabledKey] = value;
    await _writeMap(current);
  }

  @override
  Future<String?> loadPairingHostAddress() async {
    final raw = _readMap()[_hostAddressKey];
    return raw is String && raw.isNotEmpty ? raw : null;
  }

  @override
  Future<void> savePairingHostAddress(String? address) async {
    final current = _readMap();
    if (address == null || address.isEmpty) {
      current.remove(_hostAddressKey);
    } else {
      current[_hostAddressKey] = address;
    }
    await _writeMap(current);
  }

  @override
  Future<List<PairedDesktop>> loadPairedDesktops() async {
    final raw = _readMap()[_pairedDesktopsKey];
    if (raw is! List) return const [];
    return raw
        .map(PairedDesktop.fromJson)
        .whereType<PairedDesktop>()
        .toList(growable: false);
  }

  @override
  Future<void> savePairedDesktops(List<PairedDesktop> desktops) async {
    final current = _readMap();
    current[_pairedDesktopsKey] = desktops.map((d) => d.toJson()).toList();
    await _writeMap(current);
  }

  Future<void> _writeMap(Map<String, Object?> current) async {
    if (current.isEmpty) {
      await _preferences.remove(storageKey);
    } else {
      await _preferences.setString(storageKey, jsonEncode(current));
    }
  }

  Map<String, Object?> _readMap() {
    final stored = _preferences.getString(storageKey);
    if (stored == null || stored.isEmpty) return <String, Object?>{};
    try {
      final decoded = jsonDecode(stored);
      if (decoded is! Map) return <String, Object?>{};
      return Map<String, Object?>.from(decoded);
    } on FormatException {
      return <String, Object?>{};
    }
  }
}

class InMemoryPairingSettingsRepository implements PairingSettingsRepository {
  InMemoryPairingSettingsRepository({
    bool hostEnabled = false,
    String? hostAddress,
    List<PairedDesktop>? pairedDesktops,
  }) : _hostEnabled = hostEnabled,
       _hostAddress = hostAddress,
       _pairedDesktops = pairedDesktops ?? [];

  bool _hostEnabled;
  String? _hostAddress;
  List<PairedDesktop> _pairedDesktops;

  @override
  Future<bool> loadPairingHostEnabled() async => _hostEnabled;

  @override
  Future<void> savePairingHostEnabled(bool value) async {
    _hostEnabled = value;
  }

  @override
  Future<String?> loadPairingHostAddress() async => _hostAddress;

  @override
  Future<void> savePairingHostAddress(String? address) async {
    _hostAddress = address;
  }

  @override
  Future<List<PairedDesktop>> loadPairedDesktops() async =>
      List.unmodifiable(_pairedDesktops);

  @override
  Future<void> savePairedDesktops(List<PairedDesktop> desktops) async {
    _pairedDesktops = List.of(desktops);
  }
}
