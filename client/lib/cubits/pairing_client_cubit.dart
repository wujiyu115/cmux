import 'dart:async';
import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:synchronized/synchronized.dart';

import '../models/pane_mode.dart';
import '../repositories/pairing_settings_repository.dart';
import '../services/chat/agent_activity.dart';
import '../services/chat/mobile_chat_drafts.dart';
import '../services/chat/mobile_chat_disclosures.dart';
import '../services/pairing/agent_notice_message.dart';
import '../services/pairing/local_lan_ip.dart';
import '../services/pairing/pairing_client.dart';
import '../services/pairing/pairing_git_view.dart';
import '../services/pairing/pairing_offer.dart';
import '../services/pairing/pairing_upload_sender.dart';
import '../services/pairing/upload_source.dart';
import 'pairing_transfer_cubit.dart';
import 'session_inbox_cubit.dart';

/// One inbox row on the phone: a live pane plus the fact reported about it.
class PairingActivityItem {
  const PairingActivityItem({required this.pane, required this.entry});

  final PairingSessionNode pane;
  final AgentActivityEntry entry;
}

/// Client-side pairing flow, mirroring orca's screens:
/// idle → confirmAwaiting → confirmConnecting → connected → mirroring, with a
/// dedicated error phase (hard ~25s timeout on connect gives an actionable
/// failure instead of an infinite spinner).
enum PairingClientPhase {
  idle,
  confirmAwaiting,
  confirmConnecting,
  connected,
  mirroring,
  error,
}

/// A one-shot, localizable toast the UI should surface then clear. Kept as an
/// enum so the cubit stays free of display strings (mapped to l10n at render).
enum PairingNotice {
  activateFailed,
  fallbackOpenedTerminal,
  connectionLost,
  reconnected,
}

/// Outcome of one host-side request: the value, or the host's own words for why
/// it refused.
///
/// [error] is deliberately the raw host/exception text rather than a localized
/// string. A desktop that predates a feature answers `unknown method:
/// group.create`, which is the single fact identifying a stale desktop — and it
/// used to go only to the connection log, a screen unreachable once connected,
/// leaving the phone showing nothing but "could not create group". Callers pair
/// it with a localized headline; this is the diagnostic tail.
class PairingCallResult<T> {
  const PairingCallResult.ok(T value) : _value = value, error = null;
  const PairingCallResult.failed(this.error) : _value = null;

  final T? _value;
  final String? error;

  /// Non-null exactly when [ok]; callers that checked `ok` may use `value!`.
  T? get value => _value;

  bool get ok => error == null;
}

class PairingClientState extends Equatable {
  const PairingClientState({
    this.phase = PairingClientPhase.idle,
    this.pairedDesktops = const [],
    this.sessions = const [],
    this.workspaces = const [],
    this.pendingChats = const {},
    this.activities = const [],
    this.groups = const [],
    this.targets = const [],
    this.logs = const [],
    this.stageStatuses = idleStages,
    this.pendingOffer,
    this.activeHostName,
    this.activeHostUrl,
    this.activeCatalogId,
    this.activatingKey,
    this.localIp,
    this.notice,
    this.error,
    this.reconnecting = false,
    this.connectGeneration = 0,
  });

  /// One [PairingStageStatus.idle] per [PairingStage], in enum order.
  static const idleStages = <PairingStageStatus>[
    PairingStageStatus.idle,
    PairingStageStatus.idle,
    PairingStageStatus.idle,
    PairingStageStatus.idle,
  ];

  final PairingClientPhase phase;
  final List<PairedDesktop> pairedDesktops;
  final List<PairingSessionSummary> sessions;

  /// Full workspace tree (all workspaces, persisted sessions + live panes).
  final List<PairingWorkspaceNode> workspaces;
  final Set<String> pendingChats;

  /// Body-free host activity snapshot: running panes and recent outcomes.
  final List<AgentActivityEntry> activities;

  /// Live panes this phone can navigate to, keyed by catalog id.
  Map<String, PairingSessionNode> get _livePanes => {
    for (final ws in workspaces)
      for (final pane in ws.panes)
        if (pane.live && pane.catalogId != null) pane.catalogId!: pane,
  };

  /// Aggregated inbox for the activity list: running first, then recent
  /// outcomes. Empty while reconnecting so a dropped socket leaves no ghosts.
  List<PairingActivityItem> get activityFeed {
    if (reconnecting || activities.isEmpty || workspaces.isEmpty) {
      return const [];
    }
    final panes = _livePanes;
    final now = DateTime.now().millisecondsSinceEpoch;
    final items = <PairingActivityItem>[];
    for (final entry in activities) {
      final pane = panes[entry.id];
      if (pane == null) continue;
      if (entry.kind.isFinished &&
          now - entry.atMs > agentActivityTtl.inMilliseconds) {
        continue;
      }
      items.add(PairingActivityItem(pane: pane, entry: entry));
    }
    items.sort((a, b) {
      final aDone = a.entry.kind.isFinished, bDone = b.entry.kind.isFinished;
      if (aDone != bDone) return aDone ? 1 : -1;
      return b.entry.atMs.compareTo(a.entry.atMs);
    });
    return items;
  }

  List<PairingSessionNode> get pendingPanes =>
      pendingChats.isEmpty || reconnecting
      ? const []
      : [
          for (final ws in workspaces)
            for (final pane in ws.panes)
              if (pane.live && pendingChats.contains(pane.catalogId)) pane,
        ];

  /// The host's workspace groups, so the list can render folded by group.
  final List<PairingGroup> groups;

  /// The machines the host can create a workspace on. Empty when the desktop
  /// predates machine selection, which is the cue to hide the picker entirely.
  final List<PairingTarget> targets;
  final List<String> logs;

  /// Connect progress indexed by [PairingStage.index] — drives the step rail.
  final List<PairingStageStatus> stageStatuses;

  final PairingOffer? pendingOffer;
  final String? activeHostName;

  /// The LAN URL the active connection actually landed on.
  final String? activeHostUrl;

  final String? activeCatalogId;

  /// [PairingSessionNode.nodeKey] currently being activated (row-level spinner).
  final String? activatingKey;

  /// This phone's own LAN IPv4, or null while unresolved / unavailable.
  final String? localIp;

  /// One-shot toast to surface then clear via [PairingClientCubit.clearNotice].
  final PairingNotice? notice;
  final String? error;

  /// The connection dropped on its own and a retry is pending or in flight.
  ///
  /// Deliberately *not* a [PairingClientPhase]: a WiFi blip must not throw the
  /// user out of the mirror. [phase] stays put — the mirror keeps showing the
  /// last frame the desktop actually sent — and only this flag changes.
  final bool reconnecting;

  /// Bumped on every successful reconnect. The mirror's widget key includes it,
  /// so a reconnect remounts the page onto the *new* subscription instead of
  /// leaving it bound to the dead one (the catalogId alone is unchanged).
  final int connectGeneration;

  PairingClientState copyWith({
    PairingClientPhase? phase,
    List<PairedDesktop>? pairedDesktops,
    List<PairingSessionSummary>? sessions,
    List<PairingWorkspaceNode>? workspaces,
    Set<String>? pendingChats,
    List<AgentActivityEntry>? activities,
    List<PairingGroup>? groups,
    List<PairingTarget>? targets,
    List<String>? logs,
    List<PairingStageStatus>? stageStatuses,
    PairingOffer? pendingOffer,
    bool clearPendingOffer = false,
    String? activeHostName,
    String? activeHostUrl,
    String? activeCatalogId,
    bool clearActiveCatalogId = false,
    String? activatingKey,
    bool clearActivatingKey = false,
    String? localIp,
    PairingNotice? notice,
    bool clearNotice = false,
    String? error,
    bool clearError = false,
    bool? reconnecting,
    int? connectGeneration,
  }) => PairingClientState(
    phase: phase ?? this.phase,
    pairedDesktops: pairedDesktops ?? this.pairedDesktops,
    sessions: sessions ?? this.sessions,
    workspaces: workspaces ?? this.workspaces,
    pendingChats: pendingChats ?? this.pendingChats,
    activities: activities ?? this.activities,
    groups: groups ?? this.groups,
    targets: targets ?? this.targets,
    logs: logs ?? this.logs,
    stageStatuses: stageStatuses ?? this.stageStatuses,
    pendingOffer: clearPendingOffer
        ? null
        : (pendingOffer ?? this.pendingOffer),
    activeHostName: activeHostName ?? this.activeHostName,
    activeHostUrl: activeHostUrl ?? this.activeHostUrl,
    activeCatalogId: clearActiveCatalogId
        ? null
        : (activeCatalogId ?? this.activeCatalogId),
    activatingKey: clearActivatingKey
        ? null
        : (activatingKey ?? this.activatingKey),
    localIp: localIp ?? this.localIp,
    notice: clearNotice ? null : (notice ?? this.notice),
    error: clearError ? null : (error ?? this.error),
    reconnecting: reconnecting ?? this.reconnecting,
    connectGeneration: connectGeneration ?? this.connectGeneration,
  );

  @override
  List<Object?> get props => [
    phase,
    pairedDesktops,
    sessions,
    workspaces,
    pendingChats,
    activities,
    groups,
    targets,
    logs,
    stageStatuses,
    pendingOffer,
    activeHostName,
    activeHostUrl,
    activeCatalogId,
    activatingKey,
    localIp,
    notice,
    error,
    reconnecting,
    connectGeneration,
  ];

  /// Title of the mirrored pane as the workspace tree knows it — the desktop's
  /// tab label (renames included), not whatever OSC title the running program
  /// last set. Null while the tree does not know the active pane yet.
  String? get mirroredPaneTitle {
    final catalogId = activeCatalogId;
    if (catalogId == null) return null;
    for (final ws in workspaces) {
      for (final pane in ws.panes) {
        if (pane.live && pane.catalogId == catalogId) {
          return pane.title.isEmpty ? ws.title : pane.title;
        }
      }
    }
    return null;
  }
}

/// Drives [PairingClient] and persists paired desktops. UI reads [state] and,
/// for the live mirror, [activeSubscription] + [client] input helpers.
class PairingClientCubit extends Cubit<PairingClientState> {
  PairingClientCubit({
    required PairingSettingsRepository settings,
    PairingClient Function()? clientFactory,
    void Function(PairingAgentNotice notice)? onAgentNotice,
  }) : _settings = settings,
       _clientFactory = clientFactory ?? PairingClient.new,
       _onAgentNotice = onAgentNotice ?? ((_) {}),
       super(const PairingClientState()) {
    _transferChanges = stream.listen((_) => transfers.connectionChanged());
  }

  late final StreamSubscription<PairingClientState> _transferChanges;
  final sessionInbox = SessionInboxCubit();

  late final transfers = PairingTransferCubit(
    online: (id) =>
        !isClosed &&
        !state.reconnecting &&
        state.activeCatalogId == id &&
        _activeSubscription != null,
    read: (id, parts, offset, version) => workbench(id, 'download', {
      'parts': parts,
      'offset': offset,
      if (version != null) 'version': version,
    }),
    send: (name, source, progress) => _client!.uploadFile(
      sub: _activeSubscription!.sub,
      filename: name,
      source: source,
      onProgress: progress,
    ),
    pauseUpload: () => _client?.pauseFileTransfer(),
    cancelUpload: () => _client?.cancelFileTransfer(),
    discard: (key) => unawaited(_client?.discardFileTransfer(key)),
  );

  final PairingSettingsRepository _settings;
  final PairingClient Function() _clientFactory;

  /// Sink for host-pushed agent notices. Kept as a callback so the cubit never
  /// touches display strings — same rationale as [PairingNotice].
  final void Function(PairingAgentNotice notice) _onAgentNotice;

  static const connectTimeout = Duration(seconds: 25);

  /// Allow a short network handoff, then back off while the host is away.
  static const reconnectFirstBackoff = Duration(milliseconds: 160);
  static const reconnectMaxBackoff = Duration(seconds: 30);

  PairingClient? _client;
  StreamSubscription<String>? _logSub;
  StreamSubscription<PairingStageEvent>? _stageSub;
  StreamSubscription<void>? _sessionsChangedSub;
  StreamSubscription<Set<String>>? _pendingChatsSub;
  StreamSubscription<List<AgentActivityEntry>>? _activitiesSub;
  StreamSubscription<PairingAgentNotice>? _agentNoticeSub;
  StreamSubscription<void>? _disconnectedSub;
  PairingSubscription? _activeSubscription;

  /// The desktop to dial on a retry, and the mirror to restore once back. Both
  /// survive the client being thrown away and rebuilt.
  PairedDesktop? _lastDesktop;
  String? _resumeCatalogId;
  String? _recentCatalogId;
  PairingSessionNode? get recentPane => state.workspaces
      .expand((w) => w.panes)
      .where(
        (p) => p.live && p.catalogId != null && p.catalogId == _recentCatalogId,
      )
      .firstOrNull;

  /// The user wants to be connected. False after [cancel], which is what stops
  /// the retry loop — a dropped socket alone never ends it.
  bool _wantsConnection = false;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;
  int _generation = 0;

  /// A resume probe is awaiting its pong. Guards against a second resume (a
  /// quick background-foreground flip) starting a second probe — or worse,
  /// falling through to the immediate-reconnect branch on the connection the
  /// first probe is still validating.
  PairingClient? _probing;
  PairingClient? _recovering;
  bool get retryInFlight => _recovering != null;
  bool _current(PairingClient client) =>
      !isClosed && identical(_client, client);

  /// Stage the client last reported as in-flight; a thrown connect fails *this*
  /// one, which is what makes the rail's failure attribution correct.
  int? _activeStageIndex;

  PairingSubscription? get activeSubscription => _activeSubscription;
  PairingClient? get client => _client;

  Future<void> loadPairedDesktops() async {
    final desktops = await _settings.loadPairedDesktops();
    emit(state.copyWith(pairedDesktops: desktops));
  }

  /// Resolves this phone's LAN IPv4 for the hosts screen's network strip.
  Future<void> loadNetworkInfo() async {
    final ip = await readPrimaryLanIpv4();
    if (ip == null || isClosed) return;
    emit(state.copyWith(localIp: ip));
  }

  /// A QR / deep link produced a valid offer — show the confirm screen.
  void beginPairing(PairingOffer offer) {
    sessionInbox.reset();
    unawaited(transfers.cancel());
    _stopReconnecting();
    _disposeClientSync();
    _activeSubscription = null;
    _activeStageIndex = null;
    emit(
      state.copyWith(
        phase: PairingClientPhase.confirmAwaiting,
        pendingOffer: offer,
        clearActiveCatalogId: true,
        reconnecting: false,
        logs: const [],
        stageStatuses: PairingClientState.idleStages,
        clearError: true,
      ),
    );
  }

  /// Confirms the pending offer and runs the full connect + auth flow.
  ///
  /// Also the retry button's entry point: a failed reconnect leaves no offer
  /// behind, so a null offer falls back to redialing [_lastDesktop] — without
  /// this the retry tap is a silent no-op on the error screen.
  Future<void> confirmPairing() async {
    final offer = state.pendingOffer;
    if (offer == null) {
      if (state.phase == PairingClientPhase.error && _lastDesktop != null) {
        await connectToDesktop(_lastDesktop!);
      }
      return;
    }
    _activeStageIndex = null;
    emit(
      state.copyWith(
        phase: PairingClientPhase.confirmConnecting,
        stageStatuses: PairingClientState.idleStages,
        clearError: true,
      ),
    );
    final client = _spawnClient();
    try {
      final result = await client
          .connect(
            wsUrls: offer.wsUrls,
            token: offer.token,
            hostPublicKeyB64: offer.hostPublicKeyB64,
          )
          .timeout(connectTimeout);
      if (!_current(client)) return;
      final desktop = PairedDesktop(
        id: result.deviceId,
        name: result.hostName,
        wsUrls: offer.wsUrls,
        hostPublicKeyB64: offer.hostPublicKeyB64,
        deviceToken: result.deviceToken ?? '',
        lastConnectedAt: DateTime.now(),
        lastConnectedUrl: client.connectedUrl,
      );
      await _persistDesktop(desktop);
      if (!_current(client)) return;
      _lastDesktop = desktop;
      await _enterConnected(client, result.hostName);
    } on Object catch (e) {
      if (!_current(client)) return;
      _appendLog('Error: $e');
      _failActiveStage();
      // Reaching the error screen means the user has to act, so no silent retry
      // should be left ticking behind it.
      _stopReconnecting();
      emit(
        state.copyWith(
          phase: PairingClientPhase.error,
          error: '$e',
          reconnecting: false,
        ),
      );
      await _disposeClient();
    }
  }

  /// Reconnects to an already-paired desktop using its stored device token.
  Future<void> connectToDesktop(PairedDesktop desktop) async {
    if (desktop.hostPublicKeyB64 != _lastDesktop?.hostPublicKeyB64 ||
        desktop.id != _lastDesktop?.id) {
      sessionInbox.reset();
    }
    await transfers.cancel();
    // Stamped before the dial, not after: a failed attempt must still leave
    // [_lastDesktop] pointing at the desktop the user tried, so the error
    // screen's retry has something to redial. Safe because background
    // reconnect (_reconnectNow) is gated on _wantsConnection, which only a
    // successful connect sets.
    _stopReconnecting();
    _activeSubscription = null;
    _lastDesktop = desktop;
    _activeStageIndex = null;
    emit(
      state.copyWith(
        phase: PairingClientPhase.confirmConnecting,
        logs: const [],
        stageStatuses: PairingClientState.idleStages,
        // Reconnects carry no offer, so the confirm card would otherwise have
        // no host to name.
        activeHostName: desktop.name,
        clearPendingOffer: true,
        clearActiveCatalogId: true,
        reconnecting: false,
        clearError: true,
      ),
    );
    final client = _spawnClient();
    try {
      final result = await client
          .connect(
            wsUrls: desktop.connectCandidates,
            token: desktop.deviceToken,
            hostPublicKeyB64: desktop.hostPublicKeyB64,
            deviceId: desktop.id,
          )
          .timeout(connectTimeout);
      if (!_current(client)) return;
      await _enterConnected(client, result.hostName);
      if (_current(client)) await _rememberRoute(desktop, client);
    } on Object catch (e) {
      if (!_current(client)) return;
      _appendLog('Error: $e');
      _failActiveStage();
      // Reaching the error screen means the user has to act, so no silent retry
      // should be left ticking behind it.
      _stopReconnecting();
      emit(
        state.copyWith(
          phase: PairingClientPhase.error,
          error: '$e',
          reconnecting: false,
        ),
      );
      await _disposeClient();
    }
  }

  Future<void> _rememberRoute(
    PairedDesktop desktop,
    PairingClient client,
  ) async {
    final updated = desktop.copyWith(
      lastConnectedAt: DateTime.now(),
      lastConnectedUrl: client.connectedUrl,
    );
    _lastDesktop = updated;
    try {
      await _persistDesktop(updated);
    } on Object catch (e) {
      if (_current(client)) {
        _appendLog('Could not save connection preference: $e');
      }
    }
  }

  Future<void> _enterConnected(PairingClient client, String hostName) async {
    // The workspace fetch is the rail's last step, and it lives here rather than
    // in the client — so this stage is emitted by the cubit.
    _setStage(PairingStage.loadWorkspaces, PairingStageStatus.active);
    final listing = await client.listWorkspaces();
    if (!_current(client)) return;
    _wantsConnection = true;
    _setStage(PairingStage.loadWorkspaces, PairingStageStatus.done);
    emit(
      state.copyWith(
        phase: PairingClientPhase.connected,
        activeHostName: hostName,
        activeHostUrl: _client?.connectedUrl,
        workspaces: listing.workspaces,
        groups: listing.groups,
        targets: listing.targets,
        clearPendingOffer: true,
      ),
    );
  }

  // --- Reconnect ------------------------------------------------------------

  /// An established connection died on its own. Keeps the current screen (the
  /// mirror stays on its last frame) and starts retrying.
  void _onDisconnected() {
    if (isClosed || !_wantsConnection) return;
    if (state.reconnecting) {
      if (_recovering != null) {
        _recovering = null;
        _disposeClientSync();
        _appendLog('Disconnected during recovery');
        _scheduleReconnect();
      }
      return;
    }
    _probing = null;
    _openTicket++;
    // The old subscription is dead; drop it so input/upload stop pretending.
    _resumeCatalogId = state.activeCatalogId;
    _activeSubscription = null;
    _client?.pauseFileTransfer();
    _client?.pauseMediaUpload();
    _appendLog('Connection lost — reconnecting…');
    emit(
      state.copyWith(
        reconnecting: true,
        clearActivatingKey: true,
        notice: PairingNotice.connectionLost,
        activities: const [],
      ),
    );
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    const delays = [
      reconnectFirstBackoff,
      Duration(milliseconds: 800),
      Duration(milliseconds: 1800),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
    ];
    final delay = _reconnectAttempt < delays.length
        ? delays[_reconnectAttempt]
        : reconnectMaxBackoff;
    _reconnectTimer = Timer(delay, () => unawaited(_reconnectNow()));
  }

  /// Retries immediately, resetting the backoff. Called when the app returns
  /// to the foreground: the socket often died while the OS froze the process,
  /// but not always — so when a connection is still held, one application-layer
  /// probe ([_probeOnResume]) decides between keeping it and rebuilding it.
  void onAppResumed() {
    if (isClosed ||
        !_wantsConnection ||
        _recovering != null ||
        _probing != null) {
      return;
    }
    final client = _client;
    if (!state.reconnecting && client != null) {
      final established =
          state.phase == PairingClientPhase.connected ||
          state.phase == PairingClientPhase.mirroring;
      // Mid-handshake (the confirm screens): leave the in-flight connect alone
      // — a probe now would be dropped by the half-open channel and read as
      // death, aborting a connect that was about to succeed.
      if (!established) return;
      unawaited(_probeOnResume(client));
      return;
    }
    _reconnectAttempt = 0;
    _reconnectTimer?.cancel();
    if (!state.reconnecting) {
      emit(state.copyWith(reconnecting: true));
    }
    unawaited(_reconnectNow());
  }

  /// One [PairingClient.ping] settles whether the connection survived the
  /// suspend: an answer keeps it (and the mirror) exactly as it was, silence
  /// means the socket died without a FIN ever reaching the frozen event loop —
  /// so recovery starts here and now instead of on a backoff timer the user
  /// cannot see.
  Future<void> _probeOnResume(PairingClient client) async {
    _probing = client;
    var alive = false;
    try {
      alive = await client.ping();
    } on Object {
      // A transport failure has the same recovery path as a missed pong.
    }
    if (!_current(client) || !_wantsConnection || _probing != client) return;
    _probing = null;
    if (alive) return;
    _onDisconnected();
    retryNow();
  }

  void retryNow() {
    if (!state.reconnecting || _recovering != null) return;
    _reconnectTimer?.cancel();
    unawaited(_reconnectNow());
  }

  Future<void> _reconnectNow() async {
    final desktop = _lastDesktop;
    if (isClosed ||
        !_wantsConnection ||
        desktop == null ||
        _recovering != null ||
        !state.reconnecting) {
      return;
    }
    _reconnectAttempt++;
    final client = _spawnClient();
    _recovering = client;
    _appendLog('Reconnecting (attempt $_reconnectAttempt)');
    try {
      final result = await client
          .connect(
            wsUrls: desktop.connectCandidates,
            token: desktop.deviceToken,
            hostPublicKeyB64: desktop.hostPublicKeyB64,
            deviceId: desktop.id,
          )
          .timeout(connectTimeout);
      if (!_current(client) || !_wantsConnection) return;
      // The host validates the exact catalog id. Neither disk persistence nor a
      // full workspace scan should delay the first frame of the active pane.
      final resume = _resumeCatalogId;
      if (resume != null) {
        try {
          final next = await client.subscribe(resume);
          if (!_current(client) || !_wantsConnection) return;
          if (_resumeCatalogId != resume || state.activeCatalogId != resume) {
            client.unsubscribe(next.sub);
          } else {
            _activeSubscription = next;
          }
        } on Object catch (e) {
          if (!_current(client)) return;
          if (e is TimeoutException || e is StateError) rethrow;
          _appendLog('Resume mirror failed: $e');
        }
      }
      if (!_current(client) || !_wantsConnection) return;
      _recovering = null;
      _resumeCatalogId = null;
      _reconnectAttempt = 0;
      _generation++;
      _appendLog('Reconnected to ${result.hostName}');
      final watching = _activeSubscription != null;
      emit(
        state.copyWith(
          phase: watching
              ? PairingClientPhase.mirroring
              : PairingClientPhase.connected,
          clearActiveCatalogId: !watching,
          connectGeneration: _generation,
          activeHostName: result.hostName,
          activeHostUrl: client.connectedUrl,
          reconnecting: false,
          notice: PairingNotice.reconnected,
          clearError: true,
        ),
      );
      unawaited(refreshWorkspaces());
      unawaited(_rememberRoute(desktop, client));
    } on Object catch (e) {
      if (!_current(client) || !_wantsConnection) return;
      _recovering = null;
      _disposeClientSync();
      _appendLog('Reconnect failed: $e');
      _scheduleReconnect();
    }
  }

  void _stopReconnecting() {
    _wantsConnection = false;
    _probing = null;
    _recovering = null;
    _openTicket++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectAttempt = 0;
    _resumeCatalogId = null;
    _recentCatalogId = null;
  }

  void _onStageEvent(PairingStageEvent event) =>
      _setStage(event.stage, event.status);

  void _setStage(PairingStage stage, PairingStageStatus status) {
    if (isClosed) return;
    if (status == PairingStageStatus.active) _activeStageIndex = stage.index;
    final next = [...state.stageStatuses];
    next[stage.index] = status;
    emit(state.copyWith(stageStatuses: next));
  }

  void _failActiveStage() {
    final index = _activeStageIndex;
    if (index == null || isClosed) return;
    final next = [...state.stageStatuses];
    next[index] = PairingStageStatus.fail;
    emit(state.copyWith(stageStatuses: next));
  }

  Future<void> refreshSessions() async {
    final client = _client;
    if (client == null) return;
    final sessions = await client.listSessions();
    emit(state.copyWith(sessions: sessions));
  }

  /// Re-fetches the full workspace tree (pull-to-refresh / `session.changed`).
  Future<void> refreshWorkspaces() async {
    final client = _client;
    if (client == null || state.reconnecting) return;
    try {
      final listing = await client.listWorkspaces();
      if (!_current(client) || state.reconnecting) return;
      emit(
        state.copyWith(
          workspaces: listing.workspaces,
          groups: listing.groups,
          targets: listing.targets,
        ),
      );
    } on Object catch (e) {
      if (_current(client)) _appendLog('Refresh failed: $e');
    }
  }

  /// Lists directories on the desktop for the create-workspace folder picker.
  /// Carries the host's refusal reason rather than a bare null so the picker can
  /// say *why* instead of showing an empty folder. [targetId] picks the machine;
  /// null means the host's default plane.
  Future<PairingCallResult<PairingDirListing>> browseDir({
    String? path,
    String? targetId,
  }) async {
    final client = _client;
    if (client == null) {
      return const PairingCallResult<PairingDirListing>.failed('not connected');
    }
    try {
      return PairingCallResult.ok(
        await client.browseDir(path: path, targetId: targetId),
      );
    } on Object catch (e) {
      _appendLog('Browse failed: $e');
      return PairingCallResult.failed('$e');
    }
  }

  /// Asks the desktop to create a workspace over [folderPath], then refreshes
  /// the tree so the new workspace appears. Carries the new id, or the host's
  /// reason for refusing.
  Future<PairingCallResult<String>> createWorkspace({
    required String folderPath,
    String? title,
    String? groupId,
    String? targetId,
  }) async {
    final client = _client;
    if (client == null) {
      return const PairingCallResult<String>.failed('not connected');
    }
    try {
      final id = await client.createWorkspace(
        folderPath: folderPath,
        title: title,
        groupId: groupId,
        targetId: targetId,
      );
      await refreshWorkspaces();
      return PairingCallResult.ok(id);
    } on Object catch (e) {
      _appendLog('Create workspace failed: $e');
      return PairingCallResult.failed('$e');
    }
  }

  /// Asks the desktop to create a workspace group, then refreshes so it appears
  /// in the group index. Carries the new id, or the host's reason for refusing.
  Future<PairingCallResult<String>> createGroup(String name) async {
    final client = _client;
    if (client == null) {
      return const PairingCallResult<String>.failed('not connected');
    }
    try {
      final id = await client.createGroup(name);
      await refreshWorkspaces();
      return PairingCallResult.ok(id);
    } on Object catch (e) {
      _appendLog('Create group failed: $e');
      return PairingCallResult.failed('$e');
    }
  }

  /// Asks the desktop to delete a workspace, then refreshes so it disappears
  /// from the tree. The host's `session.changed` push usually refreshes first;
  /// the explicit refresh covers hosts that push before the delete settles.
  Future<PairingCallResult<void>> deleteWorkspace(String workspaceId) async {
    final client = _client;
    if (client == null) {
      return const PairingCallResult<void>.failed('not connected');
    }
    try {
      await client.deleteWorkspace(workspaceId);
      await refreshWorkspaces();
      return const PairingCallResult<void>.ok(null);
    } on Object catch (e) {
      _appendLog('Delete workspace failed: $e');
      return PairingCallResult.failed('$e');
    }
  }

  /// Asks the desktop to close one terminal pane, then refreshes so its row
  /// disappears. Same double-refresh reasoning as [deleteWorkspace].
  Future<PairingCallResult<void>> closeTerminal(String paneId) async {
    final client = _client;
    if (client == null) {
      return const PairingCallResult<void>.failed('not connected');
    }
    try {
      await client.closeTerminal(paneId);
      await refreshWorkspaces();
      return const PairingCallResult<void>.ok(null);
    } on Object catch (e) {
      _appendLog('Close terminal failed: $e');
      return PairingCallResult.failed('$e');
    }
  }

  /// Opens [node]'s live mirror, asking the host to open a terminal first when
  /// the pane is no longer alive. On failure clears the spinner and emits an
  /// error without leaving the connected screen.
  Future<void> activateAndOpen(PairingSessionNode node) async {
    final client = _client;
    if (client == null || state.reconnecting || state.activatingKey != null) {
      return;
    }
    final live = node.catalogId;
    final ticket = _openTicket;
    emit(state.copyWith(activatingKey: node.nodeKey, clearError: true));
    try {
      if (node.live && live != null && live.isNotEmpty) {
        await openSession(live);
        return;
      }
      final result = await client.activateSession(
        workspaceId: node.workspaceId,
        paneId: node.paneId,
      );
      if (!_current(client) || ticket != _openTicket) return;
      emit(
        state.copyWith(
          clearActivatingKey: true,
          notice: result.fallback ? PairingNotice.fallbackOpenedTerminal : null,
        ),
      );
      await openSession(result.catalogId);
    } on Object catch (e) {
      if (!_current(client) || state.reconnecting) return;
      _appendLog('Activate failed: $e');
      emit(
        state.copyWith(
          clearActivatingKey: true,
          notice: PairingNotice.activateFailed,
        ),
      );
    } finally {
      if (_current(client) && state.activatingKey == node.nodeKey) {
        emit(state.copyWith(clearActivatingKey: true));
      }
    }
  }

  /// Clears the one-shot [PairingClientState.notice] after the UI shows it.
  void clearNotice() {
    if (state.notice != null) emit(state.copyWith(clearNotice: true));
  }

  int _openTicket = 0;
  MobileChatDrafts _chatDrafts = MobileChatDrafts();
  MobileChatDrafts get chatDrafts => _chatDrafts;
  MobileChatDisclosures _disclosures = MobileChatDisclosures();
  MobileChatDisclosures get chatDisclosures => _disclosures;

  Future<bool> switchChatAgent(
    String source,
    String choice, {
    required bool launch,
  }) async {
    final ticket = _openTicket;
    final sub = _activeSubscription;
    if (sub == null || state.activeCatalogId != source || state.reconnecting) {
      return false;
    }
    final destination = launch
        ? (await workbench(source, 'launch', {'launch': choice}))['catalogId']
        : choice;
    if (isClosed ||
        _openTicket != ticket ||
        !identical(sub, _activeSubscription) ||
        state.reconnecting ||
        destination is! String ||
        destination.isEmpty) {
      return false;
    }
    await openSession(destination);
    return !isClosed && state.activeCatalogId == destination;
  }

  /// Subscribe before dropping the old pane, so a failed switch is reversible.
  Future<void> openSession(String catalogId) async {
    final client = _client;
    if (client == null ||
        state.reconnecting ||
        (_activeSubscription != null && state.activeCatalogId == catalogId)) {
      return;
    }
    final ticket = ++_openTicket;
    final next = await client.subscribe(catalogId);
    if (isClosed || ticket != _openTicket || client != _client) {
      client.unsubscribe(next.sub);
      return;
    }
    final previous = _activeSubscription;
    if (previous != null) transfers.pause();
    _activeSubscription = next;
    _recentCatalogId = catalogId;
    if (previous != null) client.unsubscribe(previous.sub);
    emit(
      state.copyWith(
        phase: PairingClientPhase.mirroring,
        activeCatalogId: catalogId,
        connectGeneration: _generation,
      ),
    );
  }

  /// Opens the mirror named by a tapped host notification.
  ///
  /// Notifications can outlive their pane. Refresh the catalog before opening
  /// an unfamiliar id and tolerate a pane closing during the subscription.
  Future<void> openMirrorFromNotification(String catalogId) async {
    if (_client == null) return;
    if (state.phase != PairingClientPhase.connected &&
        state.phase != PairingClientPhase.mirroring) {
      return;
    }
    if (state.activeCatalogId == catalogId) return;
    if (!_knowsLiveCatalogId(catalogId)) {
      // The pane list can lag the host by one `session.changed`.
      await refreshWorkspaces();
      if (isClosed || !_knowsLiveCatalogId(catalogId)) return;
    }
    if (state.phase == PairingClientPhase.mirroring) leaveMirror();
    try {
      await openSession(catalogId);
    } on Object catch (e) {
      _appendLog('Open from notification failed: $e');
    }
  }

  bool _knowsLiveCatalogId(String catalogId) => state.workspaces.any(
    (w) => w.panes.any((p) => p.live && p.catalogId == catalogId),
  );

  void leaveMirror() {
    transfers.pause();
    cancelUpload();
    _resumeCatalogId = null;
    _openTicket++;
    final sub = _activeSubscription;
    if (sub != null) _client?.unsubscribe(sub.sub);
    _activeSubscription = null;
    emit(
      state.copyWith(
        phase: PairingClientPhase.connected,
        clearActiveCatalogId: true,
      ),
    );
  }

  void sendInput(List<int> data) {
    final sub = _activeSubscription;
    if (sub != null) {
      _client?.sendInput(sub.sub, Uint8List.fromList(data));
    }
  }

  void sendResize(int cols, int rows) {
    final sub = _activeSubscription;
    if (sub != null) _client?.sendResize(sub.sub, cols, rows);
  }

  /// Changed files in the repository the mirrored pane sits in, or null when
  /// nothing is mirrored. Errors are logged and surface as null so the sheet can
  /// say "couldn't read" without a crash on a repo-less pane.
  /// True once the host answered that it has no `chat.read` (an older desktop),
  /// so the mirror stops asking and stays on the terminal.
  bool _chatUnsupported = false;
  bool _chatFailureLogged = false;

  /// Mode and rows of the pane being mirrored. Null when nothing is mirrored, the
  /// host predates `chat.read`, or the call could not complete — the caller keeps
  /// its current view and the next poll tries again.
  Future<Map<String, Object?>> workbench(
    String catalogId,
    String action, [
    Map<String, Object?> args = const {},
  ]) async {
    final sub = _activeSubscription;
    final client = _client;
    if (sub == null || client == null || state.activeCatalogId != catalogId) {
      throw StateError('No active mirror');
    }
    final result = await client.workbench(sub.sub, action, args);
    if (isClosed || _client != client || !identical(sub, _activeSubscription)) {
      throw StateError('Stale mirror');
    }
    return result;
  }

  Future<bool> launchPane(String workspaceId, String launch) async {
    final client = _client;
    if (client == null || state.reconnecting || state.activatingKey != null) {
      return false;
    }
    final ticket = _openTicket;
    emit(state.copyWith(activatingKey: 'launch:$workspaceId'));
    try {
      final pane = await client.launchPane(workspaceId, launch);
      if (isClosed || client != _client || ticket != _openTicket) return false;
      await openSession(pane);
      return state.activeCatalogId == pane;
    } on Object {
      return false;
    } finally {
      if (!isClosed && client == _client) {
        emit(state.copyWith(clearActivatingKey: true));
      }
    }
  }

  Future<bool> chatAction(
    String action,
    String value,
    String? requestId,
  ) async {
    final sub = _activeSubscription;
    final client = _client;
    if (sub == null || client == null) return false;
    try {
      await client.chatAction(sub.sub, action, value, requestId);
      return true;
    } on Object {
      return false;
    }
  }

  Future<PairingChatView?> chatView() async {
    final client = _client;
    final catalogId = state.activeCatalogId;
    if (_chatUnsupported || state.reconnecting) return null;
    if (client == null || catalogId == null || catalogId.isEmpty) return null;
    try {
      final view = await client.chatView(catalogId);
      return _current(client) && !state.reconnecting ? view : null;
    } on Object catch (e) {
      if (!_current(client) || state.reconnecting) return null;
      // Only an *answer* that the method is unknown means this host will never
      // serve chat. A timeout or a socket that died mid-reconnect looks the
      // same from here, and latching on those would leave the pane stuck on a
      // stale mode after every dropped connection.
      if ('$e'.contains('unknown method')) {
        _chatUnsupported = true;
        _appendLog('chat.read unsupported: $e');
      } else if (!_chatFailureLogged) {
        _chatFailureLogged = true;
        _appendLog('chat.read failed: $e');
      }
      return null;
    }
  }

  PairingSubscription? _gitReader;
  Future<PairingGitChanges?>? _gitRead;

  Future<PairingGitChanges?> gitChanges() {
    final sub = _activeSubscription;
    final client = _client;
    if (sub == null || client == null || state.reconnecting) {
      return Future.value();
    }
    final pending = _gitRead;
    if (pending != null && identical(_gitReader, sub)) return pending;
    _gitReader = sub;
    return _gitRead = _readChanges(client, sub).whenComplete(() {
      if (identical(_gitReader, sub)) {
        _gitReader = null;
        _gitRead = null;
      }
    });
  }

  Future<PairingGitChanges?> _readChanges(
    PairingClient client,
    PairingSubscription sub,
  ) async {
    try {
      final result = await client.gitChanges(sub.sub);
      return _current(client) && identical(_activeSubscription, sub)
          ? result
          : null;
    } on Object catch (e) {
      if (_current(client)) _appendLog('git.changes failed: $e');
      return null;
    }
  }

  /// Unified diff of [path], or null when the request failed. [path] must come
  /// from the [gitChanges] list — the host refuses anything else.
  Future<String?> gitDiff(String path) async {
    final sub = _activeSubscription;
    final client = _client;
    if (sub == null || client == null) return null;
    try {
      return await client.gitDiff(sub: sub.sub, path: path);
    } on Object catch (e) {
      _appendLog('git.diff failed: $e');
      return null;
    }
  }

  /// Fires when the mirrored pane's agent just finished a turn, which is the one
  /// moment its changed-file list is worth re-reading.
  ///
  /// A hint rather than the list itself: the changes view is only mounted some of
  /// the time, and fetching on every notice would run `git status` on the host
  /// for a sheet nobody has open.
  Stream<void> get gitRefreshHints => _gitRefreshHints.stream;
  final _gitRefreshHints = StreamController<void>.broadcast();

  /// Streams [source] to the host, which writes it into the mirrored pane's
  /// working directory and returns the absolute path it used.
  Future<String> uploadMedia({
    required String filename,
    required UploadSource source,
    void Function(int sent, int total)? onProgress,
  }) {
    final sub = _activeSubscription;
    final client = _client;
    if (sub == null || client == null) {
      throw const PairingUploadException('no_target');
    }
    if (source is! FileUploadSource) {
      return client.uploadFile(
        sub: sub.sub,
        filename: filename,
        source: source,
        onProgress: onProgress,
      );
    }
    return _resumeMedia(state.activeCatalogId!, filename, source, onProgress);
  }

  int _mediaTicket = 0;
  Future<String> _resumeMedia(
    String id,
    String filename,
    FileUploadSource source,
    void Function(int, int)? progress,
  ) async {
    final ticket = ++_mediaTicket;
    while (!isClosed && ticket == _mediaTicket && state.activeCatalogId == id) {
      if (state.reconnecting) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        continue;
      }
      final sub = _activeSubscription;
      final client = _client;
      if (sub == null || client == null) break;
      try {
        return await client.uploadFile(
          sub: sub.sub,
          filename: filename,
          source: source,
          onProgress: progress,
        );
      } on Object {
        await Future<void>.delayed(Duration.zero);
        if (ticket != _mediaTicket || state.activeCatalogId != id) break;
        if (!state.reconnecting && identical(_activeSubscription, sub)) rethrow;
      }
    }
    throw const PairingUploadCancelled();
  }

  /// Stops the in-flight upload. The upload future then completes with
  /// [PairingUploadCancelled], which the caller treats as a user action rather
  /// than a failure.
  void cancelUpload() {
    _mediaTicket++;
    _client?.cancelUpload();
  }

  /// Cancels pairing / disconnects and returns to the host list. Also ends any
  /// pending retry — this is the only thing that does.
  Future<void> cancel() async {
    unawaited(transfers.cancel());
    cancelUpload();
    _stopReconnecting();
    _disposeClientSync();
    _activeSubscription = null;
    emit(
      state.copyWith(
        phase: PairingClientPhase.idle,
        clearActivatingKey: true,
        clearPendingOffer: true,
        clearActiveCatalogId: true,
        clearError: true,
        reconnecting: false,
        activities: const [],
      ),
    );
  }

  PairingClient _spawnClient() {
    _disposeClientSync();
    _chatUnsupported = false;
    _chatFailureLogged = false;
    final client = _clientFactory();
    _client = client;
    if (state.pendingChats.isNotEmpty) {
      emit(state.copyWith(pendingChats: const {}));
    }
    if (state.activities.isNotEmpty) {
      emit(state.copyWith(activities: const []));
    }
    _pendingChatsSub = client.pendingChats.listen((ids) {
      if (_current(client)) emit(state.copyWith(pendingChats: ids));
    });
    _activitiesSub = client.activities.listen((entries) {
      if (_current(client)) emit(state.copyWith(activities: entries));
    });
    _logSub = client.log.listen(_appendLog);
    _stageSub = client.stages.listen(_onStageEvent);
    _sessionsChangedSub = client.sessionsChanged.listen(
      (_) => unawaited(refreshWorkspaces()),
    );
    _agentNoticeSub = client.agentNotices.listen(_onNotice);
    _disconnectedSub = client.disconnected.listen((_) => _onDisconnected());
    return client;
  }

  /// Hands the notice to the presenter, and — when it is the mirrored pane's own
  /// agent going idle — nudges the changes view to re-read.
  ///
  /// `waiting`/`interrupted` deliberately do not nudge: mid-turn the working tree
  /// is whatever the agent has written so far, so refreshing then shows a
  /// half-finished edit as if it were the result.
  void _onNotice(PairingAgentNotice notice) {
    _onAgentNotice(notice);
    if (notice.kind != PairingAgentNoticeKind.done) return;
    if (notice.catalogId == null) return;
    if (notice.catalogId != state.activeCatalogId) return;
    if (!_gitRefreshHints.isClosed) _gitRefreshHints.add(null);
  }

  void _appendLog(String message) {
    if (isClosed) return;
    final logs = state.logs;
    emit(
      state.copyWith(
        logs: [
          ...logs.skip(logs.length >= 100 ? logs.length - 99 : 0),
          message,
        ],
      ),
    );
  }

  // The route and favorites share a preferences record. Serialize read-modify-
  // write so an overlapping reconnect cannot replace a newer pin selection.
  final _desktopWrites = Lock();

  PairedDesktop? _savedPairing(PairedDesktop? desktop) => desktop == null
      ? null
      : state.pairedDesktops
            .where(
              (d) =>
                  d.id == desktop.id &&
                  d.hostPublicKeyB64 == desktop.hostPublicKeyB64,
            )
            .firstOrNull;

  Set<String> get pinnedWorkspaceIds =>
      _savedPairing(_lastDesktop)?.pinnedWorkspaceIds ?? const {};

  PaneMode? get newTabMode => _savedPairing(_lastDesktop)?.newTabMode;

  Future<bool> setNewTabMode(PaneMode? mode) {
    final desktop = _lastDesktop;
    return _desktopWrites.synchronized(() async {
      final saved = _savedPairing(desktop);
      if (isClosed || saved == null || saved != _savedPairing(_lastDesktop)) {
        return false;
      }
      try {
        await _saveDesktops([
          for (final d in state.pairedDesktops)
            if (d == saved)
              d.copyWith(newTabMode: mode, followHost: mode == null)
            else
              d,
        ]);
        return true;
      } on Object {
        return false;
      }
    });
  }

  Future<bool> toggleWorkspacePin(String workspaceId) {
    final desktop = _lastDesktop;
    return _desktopWrites.synchronized(() async {
      final saved = _savedPairing(desktop);
      if (isClosed ||
          saved == null ||
          saved != _savedPairing(_lastDesktop) ||
          !state.workspaces.any((w) => w.workspaceId == workspaceId)) {
        return false;
      }
      final pins = {...saved.pinnedWorkspaceIds};
      if (!pins.remove(workspaceId)) pins.add(workspaceId);
      try {
        await _saveDesktops([
          for (final d in state.pairedDesktops)
            if (d == saved)
              d.copyWith(pinnedWorkspaceIds: Set.unmodifiable(pins))
            else
              d,
        ]);
        return true;
      } on Object {
        return false;
      }
    });
  }

  Future<void> _saveDesktops(List<PairedDesktop> updated) async {
    await _settings.savePairedDesktops(updated);
    if (!isClosed) emit(state.copyWith(pairedDesktops: updated));
  }

  Future<void> _persistDesktop(PairedDesktop desktop) =>
      _desktopWrites.synchronized(
        () => _saveDesktops([
          ...state.pairedDesktops.where((d) => d.id != desktop.id),
          desktop.copyWith(
            pinnedWorkspaceIds: _savedPairing(desktop)?.pinnedWorkspaceIds,
            newTabMode: _savedPairing(desktop)?.newTabMode,
            followHost: _savedPairing(desktop)?.newTabMode == null,
          ),
        ]),
      );

  Future<void> removeDesktop(String id) => _desktopWrites.synchronized(
    () => _saveDesktops(state.pairedDesktops.where((d) => d.id != id).toList()),
  );

  /// Puts back a desktop the user just removed (undo toast on the hosts screen).
  Future<void> restoreDesktop(PairedDesktop desktop) =>
      _desktopWrites.synchronized(() async {
        if (state.pairedDesktops.any((d) => d.id == desktop.id)) return;
        await _saveDesktops([...state.pairedDesktops, desktop]);
      });

  void _disposeClientSync() {
    _chatDrafts = MobileChatDrafts();
    _disclosures = MobileChatDisclosures();
    _pendingChatsSub?.cancel();
    _pendingChatsSub = null;
    _activitiesSub?.cancel();
    _activitiesSub = null;
    _logSub?.cancel();
    _logSub = null;
    _stageSub?.cancel();
    _stageSub = null;
    _sessionsChangedSub?.cancel();
    _sessionsChangedSub = null;
    _agentNoticeSub?.cancel();
    _agentNoticeSub = null;
    _disconnectedSub?.cancel();
    _disconnectedSub = null;
    final client = _client;
    _client = null;
    if (client != null) unawaited(client.close());
  }

  Future<void> _disposeClient() async {
    _chatDrafts = MobileChatDrafts();
    _disclosures = MobileChatDisclosures();
    _pendingChatsSub?.cancel();
    _pendingChatsSub = null;
    _activitiesSub?.cancel();
    _activitiesSub = null;
    _logSub?.cancel();
    _logSub = null;
    _stageSub?.cancel();
    _stageSub = null;
    _sessionsChangedSub?.cancel();
    _sessionsChangedSub = null;
    _agentNoticeSub?.cancel();
    _agentNoticeSub = null;
    _disconnectedSub?.cancel();
    _disconnectedSub = null;
    final client = _client;
    _client = null;
    if (client != null) await client.close();
  }

  @override
  Future<void> close() async {
    await _transferChanges.cancel();
    await sessionInbox.close();
    await transfers.close();
    cancelUpload();
    _stopReconnecting();
    await _disposeClient();
    await _gitRefreshHints.close();
    return super.close();
  }
}
