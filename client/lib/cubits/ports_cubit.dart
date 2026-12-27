import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/port_forward.dart';
import '../services/ports/port_discovery_service.dart';
import '../services/ports/port_forward_manager.dart';
import '../services/ports/remote_port_discovery.dart';

/// State of the ports tool: discovered listeners plus managed forwards.
@immutable
class PortsState extends Equatable {
  const PortsState({
    this.localPorts = const [],
    this.remotePorts = const [],
    this.forwards = const [],
    this.loading = false,
    this.remoteLoading = false,
    this.error,
    this.lastScanAt,
  });

  final List<PortInfo> localPorts;
  final List<PortInfo> remotePorts;

  /// Non-stopped forwards owned by the manager (starting/active/stopping/failed).
  final List<PortForwardEntry> forwards;

  /// A local scan is in flight.
  final bool loading;

  /// A remote (SSH) scan is in flight.
  final bool remoteLoading;

  /// Technical error from the last scan/forward action; `null` when clean.
  final String? error;

  final DateTime? lastScanAt;

  bool get isScanning => loading || remoteLoading;

  bool get hasPorts => localPorts.isNotEmpty || remotePorts.isNotEmpty;

  bool get hasActiveForwards =>
      forwards.any((entry) => entry.status == PortForwardStatus.active);

  PortsState copyWith({
    List<PortInfo>? localPorts,
    List<PortInfo>? remotePorts,
    List<PortForwardEntry>? forwards,
    bool? loading,
    bool? remoteLoading,
    String? error,
    bool clearError = false,
    DateTime? lastScanAt,
  }) {
    return PortsState(
      localPorts: localPorts ?? this.localPorts,
      remotePorts: remotePorts ?? this.remotePorts,
      forwards: forwards ?? this.forwards,
      loading: loading ?? this.loading,
      remoteLoading: remoteLoading ?? this.remoteLoading,
      error: clearError ? null : (error ?? this.error),
      lastScanAt: lastScanAt ?? this.lastScanAt,
    );
  }

  @override
  List<Object?> get props => [
    localPorts,
    remotePorts,
    forwards,
    loading,
    remoteLoading,
    error,
    lastScanAt,
  ];
}

/// Coordinates port discovery and forwarding for the ports panel.
///
/// The cubit performs no IO in `build` — callers trigger [refresh],
/// [scanLocal], [scanRemote], [addForward], [stopForward] explicitly.
class PortsCubit extends Cubit<PortsState> {
  PortsCubit({
    PortDiscoveryService? localDiscovery,
    RemotePortDiscoveryService? remoteDiscovery,
    PortForwardManager? forwardManager,
    DateTime Function()? now,
    bool disposeForwardManager = false,
  }) : _localDiscovery = localDiscovery ?? PortDiscoveryService(),
       _remoteDiscovery = remoteDiscovery,
       _forwardManager = forwardManager,
       _disposeForwardManager = disposeForwardManager,
       _now = now ?? DateTime.now,
       super(const PortsState()) {
    final manager = _forwardManager;
    if (manager != null) {
      _forwardsSub = manager.entriesStream.listen(_onForwardsChanged);
      _syncForwards(manager.entries, force: true);
    }
  }

  final PortDiscoveryService _localDiscovery;
  final RemotePortDiscoveryService? _remoteDiscovery;
  final PortForwardManager? _forwardManager;
  final bool _disposeForwardManager;
  final DateTime Function() _now;

  StreamSubscription<List<PortForwardEntry>>? _forwardsSub;
  int _localToken = 0;
  int _remoteToken = 0;

  bool get supportsRemoteScan => _remoteDiscovery != null;

  bool get supportsForwards => _forwardManager != null;

  /// Scans local listeners, then remote ones when a remote discovery service
  /// was configured.
  Future<void> refresh() async {
    await scanLocal();
    if (_remoteDiscovery != null) {
      await scanRemote();
    }
  }

  /// Scans local listening ports. Never throws; failures land in
  /// [PortsState.error].
  Future<void> scanLocal() async {
    if (isClosed) return;
    final token = ++_localToken;
    emit(state.copyWith(loading: true, clearError: true));
    try {
      final result = await _localDiscovery.discoverLocal();
      if (isClosed || token != _localToken) return;
      if (result.failed) {
        emit(state.copyWith(loading: false, error: result.error));
      } else {
        emit(
          state.copyWith(
            localPorts: result.ports,
            loading: false,
            lastScanAt: _now(),
            clearError: true,
          ),
        );
      }
    } catch (error) {
      if (isClosed || token != _localToken) return;
      emit(state.copyWith(loading: false, error: _describe(error)));
    }
  }

  /// Scans remote listeners when a remote discovery service exists; otherwise a
  /// no-op.
  Future<void> scanRemote() async {
    final discovery = _remoteDiscovery;
    if (discovery == null || isClosed) return;
    final token = ++_remoteToken;
    emit(state.copyWith(remoteLoading: true, clearError: true));
    try {
      final result = await discovery.discover();
      if (isClosed || token != _remoteToken) return;
      if (result.failed) {
        emit(state.copyWith(remoteLoading: false, error: result.error));
      } else {
        emit(
          state.copyWith(
            remotePorts: result.ports,
            remoteLoading: false,
            lastScanAt: _now(),
            clearError: true,
          ),
        );
      }
    } catch (error) {
      if (isClosed || token != _remoteToken) return;
      emit(state.copyWith(remoteLoading: false, error: _describe(error)));
    }
  }

  /// Requests a new forward. Returns the resulting entry (which may carry
  /// [PortForwardStatus.failed]) or `null` when the request could not be
  /// dispatched.
  Future<PortForwardEntry?> addForward(PortForwardConfig config) async {
    final manager = _forwardManager;
    if (manager == null) {
      if (!isClosed) {
        emit(state.copyWith(error: 'port forwarding is not configured'));
      }
      return null;
    }
    try {
      final entry = await manager.start(config);
      if (isClosed) return entry;
      _syncForwards(manager.entries);
      if (entry.status == PortForwardStatus.failed) {
        emit(state.copyWith(error: entry.error ?? 'forward failed'));
      } else {
        emit(state.copyWith(clearError: true));
      }
      return entry;
    } catch (error) {
      if (!isClosed) emit(state.copyWith(error: _describe(error)));
      return null;
    }
  }

  /// Stops (and forgets) one forward.
  Future<void> stopForward(String id) async {
    final manager = _forwardManager;
    if (manager == null) return;
    try {
      await manager.stop(id);
      if (isClosed) return;
      await manager.remove(id);
      if (isClosed) return;
      _syncForwards(manager.entries);
      if (!isClosed) emit(state.copyWith(clearError: true));
    } catch (error) {
      if (!isClosed) emit(state.copyWith(error: _describe(error)));
    }
  }

  /// Drops a failed/stopped forward from the list.
  Future<void> dismissForward(String id) async {
    final manager = _forwardManager;
    if (manager == null) return;
    try {
      await manager.remove(id);
      if (isClosed) return;
      _syncForwards(manager.entries);
      if (!isClosed) emit(state.copyWith(clearError: true));
    } catch (error) {
      if (!isClosed) emit(state.copyWith(error: _describe(error)));
    }
  }

  void clearError() {
    if (isClosed || state.error == null) return;
    emit(state.copyWith(clearError: true));
  }

  void _onForwardsChanged(List<PortForwardEntry> entries) {
    _syncForwards(entries);
  }

  void _syncForwards(List<PortForwardEntry> entries, {bool force = false}) {
    if (isClosed) return;
    final visible = entries
        .where((entry) => entry.status != PortForwardStatus.stopped)
        .toList(growable: false);
    if (!force && listEquals(state.forwards, visible)) return;
    emit(state.copyWith(forwards: visible));
  }

  static String _describe(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  bool _closed = false;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final sub = _forwardsSub;
    _forwardsSub = null;
    try {
      await sub?.cancel();
    } catch (_) {
      // Ignore teardown errors.
    }
    if (_disposeForwardManager) {
      // Do not await manager disposal here: broadcast controller teardown can
      // stay pending under fake-async widget tests, and app teardown never
      // awaits cubit.close anyway. The manager still drains its queue.
      final manager = _forwardManager;
      if (manager != null) {
        unawaited(manager.dispose().catchError((Object _) {}));
      }
    }
    // A broadcast state stream's close future can stay pending while a
    // widget-test listener is torn down in fake-async; kick it off without
    // blocking callers (the controller still closes once listeners detach).
    unawaited(super.close());
  }

  /// Alias kept for callers/tests that treat cubit teardown as `dispose`.
  Future<void> dispose() => close();
}
