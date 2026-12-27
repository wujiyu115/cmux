import 'dart:async';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/ports_cubit.dart';
import '../../cubits/ssh_profile_cubit.dart';
import '../../models/ssh_profile.dart';
import '../../services/ports/ports.dart';
import '../../services/ssh/ssh_client_factory.dart';
import '../../services/storage/runtime_context.dart';
import 'ports_panel.dart';

/// Workspace-scoped ports tool: scans local listeners plus the workspace's SSH
/// host (when it runs on one) and owns SSH local/remote forwards for that host.
///
/// The cubit is created lazily without IO; [PortsPanel] triggers the scan after
/// its first frame. Profile changes recreate the cubit only when the resolved
/// host identity changes, so unrelated SSH profile edits do not restart scans.
class WorkspacePortsPanel extends StatefulWidget {
  const WorkspacePortsPanel({
    required this.workContext,
    this.cubit,
    this.autoRefresh = true,
    super.key,
  });

  final RuntimeContext workContext;

  /// Test seam. When provided it is not disposed by this widget.
  final PortsCubit? cubit;
  final bool autoRefresh;

  @override
  State<WorkspacePortsPanel> createState() => _WorkspacePortsPanelState();
}

class _WorkspacePortsPanelState extends State<WorkspacePortsPanel> {
  PortsCubit? _owned;
  SshProfileCubit? _profileCubit;
  String? _signature;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _profileCubit ??= _maybeRead<SshProfileCubit>();
    if (widget.cubit != null || _initialized) return;
    _initialized = true;
    _owned = _createCubit(_profileCubit?.state);
  }

  @override
  void didUpdateWidget(WorkspacePortsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cubit != widget.cubit ||
        oldWidget.workContext.target.id != widget.workContext.target.id) {
      _signature = null;
      if (widget.cubit != null) {
        _disposeOwned();
      } else {
        _replaceCubit(_profileCubit?.state);
      }
    }
  }

  @override
  void dispose() {
    _disposeOwned();
    super.dispose();
  }

  void _disposeOwned() {
    final owned = _owned;
    _owned = null;
    if (owned != null) unawaited(owned.close());
  }

  T? _maybeRead<T extends Object>() {
    try {
      return context.read<T>();
    } on Object {
      return null;
    }
  }

  SshProfile? _profileFor(SshProfileState? state) {
    final profileId = widget.workContext.target.sshProfileId;
    if (profileId == null || profileId.isEmpty || state == null) return null;
    for (final profile in state.profiles) {
      if (profile.id == profileId) return profile;
    }
    return null;
  }

  String _signatureFor(SshProfile? profile) {
    if (profile == null) return '${widget.workContext.target.id}|local';
    return '${widget.workContext.target.id}|${profile.id}|${profile.hostIdentifier}';
  }

  PortsCubit _createCubit(SshProfileState? profileState) {
    final profile = _profileFor(profileState);
    _signature = _signatureFor(profile);
    final factory = _maybeRead<SshClientFactory>();
    if (profile == null || factory == null) {
      return PortsCubit(localDiscovery: PortDiscoveryService());
    }
    final transport = _LazySshPortForwardTransport(
      () => factory.clientForStorage(profile),
    );
    final executor = SshRemotePortExecutor(
      execShell: (command) async {
        final client = await factory.clientForStorage(profile);
        return client.runWithResult(command);
      },
    );
    return PortsCubit(
      localDiscovery: PortDiscoveryService(),
      remoteDiscovery: RemotePortDiscoveryService(executor: executor),
      forwardManager: PortForwardManager(transport: transport),
      disposeForwardManager: true,
    );
  }

  void _replaceCubit(SshProfileState? state) {
    final profile = _profileFor(state);
    final signature = _signatureFor(profile);
    if (signature == _signature && _owned != null) return;
    final old = _owned;
    _owned = _createCubit(state);
    if (old != null) unawaited(old.close());
  }

  void _onProfilesChanged(SshProfileState state) {
    if (widget.cubit != null || !mounted) return;
    final profile = _profileFor(state);
    if (_signatureFor(profile) == _signature && _owned != null) return;
    setState(() => _replaceCubit(state));
  }

  @override
  Widget build(BuildContext context) {
    final injected = widget.cubit;
    final profileCubit = _profileCubit;
    final panel = _PanelHolder(
      cubit: injected ?? _owned,
      autoRefresh: widget.autoRefresh,
    );
    if (injected != null || profileCubit == null) return panel;
    return BlocListener<SshProfileCubit, SshProfileState>(
      bloc: profileCubit,
      listener: (_, state) => _onProfilesChanged(state),
      child: panel,
    );
  }
}

class _PanelHolder extends StatelessWidget {
  const _PanelHolder({required this.cubit, required this.autoRefresh});

  final PortsCubit? cubit;
  final bool autoRefresh;

  @override
  Widget build(BuildContext context) {
    final cubit = this.cubit;
    if (cubit == null) return const SizedBox.shrink();
    return PortsPanel(cubit: cubit, autoRefresh: autoRefresh);
  }
}

/// [PortForwardTransport] that connects the workspace's pooled SSH client on
/// the first forward request instead of dialing when the ports tab mounts.
class _LazySshPortForwardTransport implements PortForwardTransport {
  _LazySshPortForwardTransport(this._clientProvider);

  final Future<SSHClient> Function() _clientProvider;
  final StreamController<Object?> _lost = StreamController<Object?>.broadcast();
  SshPortForwardTransport? _delegate;
  StreamSubscription<Object?>? _lostSub;
  Future<SshPortForwardTransport>? _pending;

  Future<SshPortForwardTransport> _ensure() {
    final existing = _delegate;
    if (existing != null) return Future.value(existing);
    final pending = _pending;
    if (pending != null) return pending;
    final future = () async {
      final client = await _clientProvider();
      final delegate = SshPortForwardTransport(client);
      _delegate = delegate;
      _lostSub = delegate.connectionLost.listen(
        (reason) => _emitLost(reason),
        onError: (Object error) => _emitLost(error),
      );
      return delegate;
    }();
    _pending = future;
    return future.whenComplete(() {
      if (identical(_pending, future)) _pending = null;
    });
  }

  void _emitLost(Object? reason) {
    if (!_lost.isClosed) _lost.add(reason);
  }

  @override
  Stream<Object?> get connectionLost => _lost.stream;

  @override
  Future<PortForwardHandle> forwardLocal({
    required String localHost,
    required int localPort,
    required String remoteHost,
    required int remotePort,
  }) async {
    final delegate = await _ensure();
    return delegate.forwardLocal(
      localHost: localHost,
      localPort: localPort,
      remoteHost: remoteHost,
      remotePort: remotePort,
    );
  }

  @override
  Future<PortForwardHandle> forwardRemote({
    required String remoteHost,
    required int remotePort,
    required String localHost,
    required int localPort,
  }) async {
    final delegate = await _ensure();
    return delegate.forwardRemote(
      remoteHost: remoteHost,
      remotePort: remotePort,
      localHost: localHost,
      localPort: localPort,
    );
  }

  @override
  Future<void> dispose() async {
    final sub = _lostSub;
    _lostSub = null;
    try {
      await sub?.cancel();
    } catch (_) {
      // Ignore teardown errors.
    }
    final delegate = _delegate;
    _delegate = null;
    if (delegate != null) {
      try {
        await delegate.dispose();
      } catch (_) {
        // Ignore teardown errors.
      }
    }
    if (!_lost.isClosed) unawaited(_lost.close());
  }
}
