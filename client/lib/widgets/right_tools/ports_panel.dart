import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/ports_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../models/port_forward.dart';

/// Stable widget keys for the ports panel (tests and automation).
abstract final class PortsPanelKeys {
  static const ValueKey<String> refresh = ValueKey<String>('ports-refresh');
  static const ValueKey<String> addForward = ValueKey<String>(
    'ports-add-forward',
  );
  static const ValueKey<String> addForwardDialog = ValueKey<String>(
    'ports-add-forward-dialog',
  );
  static const ValueKey<String> localPortInput = ValueKey<String>(
    'ports-forward-local-port',
  );
  static const ValueKey<String> remoteHostInput = ValueKey<String>(
    'ports-forward-remote-host',
  );
  static const ValueKey<String> remotePortInput = ValueKey<String>(
    'ports-forward-remote-port',
  );
  static const ValueKey<String> submitForward = ValueKey<String>(
    'ports-forward-submit',
  );
  static const ValueKey<String> cancelForward = ValueKey<String>(
    'ports-forward-cancel',
  );
  static const ValueKey<String> error = ValueKey<String>('ports-error');
  static const ValueKey<String> feedback = ValueKey<String>('ports-feedback');
  static const ValueKey<String> list = ValueKey<String>('ports-list');
  static const ValueKey<String> localSection = ValueKey<String>(
    'ports-section-local',
  );
  static const ValueKey<String> remoteSection = ValueKey<String>(
    'ports-section-remote',
  );
  static const ValueKey<String> forwardsSection = ValueKey<String>(
    'ports-section-forwards',
  );

  /// Start/stop button of one forward entry.
  static ValueKey<String> forwardAction(String id) =>
      ValueKey<String>('ports-forward-$id');

  /// Row for one discovered listening port.
  static ValueKey<String> portTile(PortInfo info) =>
      ValueKey<String>('port-${info.id}');
}

enum _ForwardFeedback { started, failed }

/// Right-tools "Ports" panel: local/remote listening ports + active forwards.
///
/// All IO is delegated to [PortsCubit]; `build` never scans or dials.
class PortsPanel extends StatefulWidget {
  const PortsPanel({
    required this.cubit,
    this.autoRefresh = true,
    this.initialRemoteHost = '127.0.0.1',
    super.key,
  });

  final PortsCubit cubit;

  /// Triggers one [PortsCubit.refresh] after the first frame.
  final bool autoRefresh;

  /// Prefilled remote host in the add-forward dialog (usually loopback on the
  /// SSH host).
  final String initialRemoteHost;

  @override
  State<PortsPanel> createState() => _PortsPanelState();
}

class _PortsPanelState extends State<PortsPanel> {
  _ForwardFeedback? _feedback;

  @override
  void initState() {
    super.initState();
    if (widget.autoRefresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(widget.cubit.refresh());
      });
    }
  }

  Future<void> _refresh() async {
    setState(() => _feedback = null);
    await widget.cubit.refresh();
  }

  Future<void> _openAddForward() async {
    if (!widget.cubit.supportsForwards) return;
    final config = await showTpDialog<PortForwardConfig>(
      context: context,
      builder: (_) =>
          _AddForwardDialog(initialRemoteHost: widget.initialRemoteHost),
    );
    if (config == null || !mounted) return;
    final entry = await widget.cubit.addForward(config);
    if (!mounted) return;
    setState(() {
      _feedback = entry == null || entry.status == PortForwardStatus.failed
          ? _ForwardFeedback.failed
          : _ForwardFeedback.started;
    });
  }

  Future<void> _stopForward(String id) async {
    await widget.cubit.stopForward(id);
  }

  Future<void> _dismissForward(String id) async {
    await widget.cubit.dismissForward(id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<PortsCubit, PortsState>(
      bloc: widget.cubit,
      builder: (context, state) {
        final supportsRemote = widget.cubit.supportsRemoteScan;
        final showGlobalEmpty =
            !state.hasPorts &&
            state.forwards.isEmpty &&
            !state.isScanning &&
            state.error == null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PortsHeader(
              scanning: state.isScanning,
              canForward: widget.cubit.supportsForwards,
              onRefresh: state.isScanning ? null : _refresh,
              onAddForward: _openAddForward,
            ),
            if (state.error != null) _ErrorBanner(detail: state.error!),
            if (_feedback != null) _FeedbackBanner(feedback: _feedback!),
            const TpSeparator(),
            Expanded(
              child: showGlobalEmpty
                  ? TpEmptyState(
                      icon: Icons.lan_outlined,
                      title: l10n.portsNoPorts,
                      centered: true,
                    )
                  : ListView(
                      key: PortsPanelKeys.list,
                      padding: const EdgeInsets.only(bottom: 12),
                      children: [
                        _PortSection(
                          key: PortsPanelKeys.localSection,
                          title: l10n.portsLocal,
                          scanning: state.loading,
                          ports: state.localPorts,
                        ),
                        if (supportsRemote || state.remotePorts.isNotEmpty)
                          _PortSection(
                            key: PortsPanelKeys.remoteSection,
                            title: l10n.portsRemote,
                            scanning: state.remoteLoading,
                            ports: state.remotePorts,
                          ),
                        _ForwardsSection(
                          key: PortsPanelKeys.forwardsSection,
                          forwards: state.forwards,
                          onStop: _stopForward,
                          onDismiss: _dismissForward,
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _PortsHeader extends StatelessWidget {
  const _PortsHeader({
    required this.scanning,
    required this.canForward,
    required this.onRefresh,
    required this.onAddForward,
  });

  final bool scanning;
  final bool canForward;
  final Future<void> Function()? onRefresh;
  final Future<void> Function() onAddForward;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 280;
          final addButton = compact
              ? Tooltip(
                  message: l10n.portsForwardAdd,
                  child: TpButton(
                    key: PortsPanelKeys.addForward,
                    variant: TpButtonVariant.ghost,
                    size: TpControlSize.small,
                    onPressed: onAddForward,
                    child: const Icon(Icons.add, size: 18),
                  ),
                )
              : TpButton(
                  key: PortsPanelKeys.addForward,
                  variant: TpButtonVariant.secondary,
                  size: TpControlSize.small,
                  onPressed: onAddForward,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add, size: 16),
                      const SizedBox(width: 4),
                      Text(l10n.portsForwardAdd),
                    ],
                  ),
                );
          return Row(
            children: [
              Expanded(
                child: Text(
                  l10n.portsTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Tooltip(
                message: l10n.portsRefresh,
                child: TpButton(
                  key: PortsPanelKeys.refresh,
                  variant: TpButtonVariant.ghost,
                  size: TpControlSize.small,
                  onPressed: scanning ? null : onRefresh,
                  child: scanning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh, size: 18),
                ),
              ),
              const SizedBox(width: 4),
              if (canForward) addButton,
            ],
          );
        },
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.detail});

  final String detail;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      key: PortsPanelKeys.error,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 16, color: cs.error),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.portsLoadFailed,
                  style: TextStyle(color: cs.error, fontSize: 12),
                ),
                Text(
                  detail,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.feedback});

  final _ForwardFeedback feedback;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isError = feedback == _ForwardFeedback.failed;
    return Padding(
      key: PortsPanelKeys.feedback,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            size: 16,
            color: isError ? cs.error : cs.tertiary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              isError ? l10n.portsForwardFailed : l10n.portsForwardStarted,
              style: TextStyle(
                fontSize: 12,
                color: isError ? cs.error : cs.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PortSection extends StatelessWidget {
  const _PortSection({
    required this.title,
    required this.scanning,
    required this.ports,
    super.key,
  });

  final String title;
  final bool scanning;
  final List<PortInfo> ports;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TpSectionHeader(
          title: title,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        ),
        if (ports.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                if (scanning) ...[
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    scanning ? l10n.portsScanning : l10n.portsNoPorts,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          )
        else
          for (final port in ports) _PortTile(info: port),
      ],
    );
  }
}

class _PortTile extends StatelessWidget {
  const _PortTile({required this.info});

  final PortInfo info;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final protocolLabel = info.protocol == PortProtocol.udp
        ? l10n.portsProtocolUdp
        : l10n.portsProtocolTcp;
    final process = info.displayProcess;
    final badge = TpStatusBadge(
      label: protocolLabel,
      tone: TpStatusBadgeTone.neutral,
    );
    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: '${l10n.portsAddress}: ${info.displayAddress}',
          child: Text(
            info.displayAddress,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13),
          ),
        ),
        if (process.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            '${l10n.portsProcess}: $process',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
          ),
        ],
      ],
    );

    return Padding(
      key: PortsPanelKeys.portTile(info),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 220;
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [badge, const SizedBox(height: 2), textBlock],
            );
          }
          return Row(
            children: [
              badge,
              const SizedBox(width: 8),
              Expanded(child: textBlock),
            ],
          );
        },
      ),
    );
  }
}

class _ForwardsSection extends StatelessWidget {
  const _ForwardsSection({
    required this.forwards,
    required this.onStop,
    required this.onDismiss,
    super.key,
  });

  final List<PortForwardEntry> forwards;
  final Future<void> Function(String id) onStop;
  final Future<void> Function(String id) onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TpSectionHeader(
          title: l10n.portsActiveForwards,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        ),
        if (forwards.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              l10n.portsNoPorts,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          )
        else
          for (final entry in forwards)
            _ForwardTile(
              entry: entry,
              onAction:
                  entry.status == PortForwardStatus.failed ||
                      entry.status == PortForwardStatus.stopped
                  ? () => onDismiss(entry.id)
                  : () => onStop(entry.id),
            ),
      ],
    );
  }
}

class _ForwardTile extends StatelessWidget {
  const _ForwardTile({required this.entry, required this.onAction});

  final PortForwardEntry entry;
  final Future<void> Function() onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final config = entry.config;
    final failed = entry.status == PortForwardStatus.failed;
    final actionLabel = failed ? l10n.portsCancel : l10n.portsStopForward;
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${l10n.portsLocalPort}: ${entry.effectiveLocalPort}'
          '  →  ${config.remoteHost}:${config.remotePort}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 2),
        Text(
          '${l10n.portsRemoteHost}: ${config.remoteHost} · '
          '${l10n.portsRemotePort}: ${config.remotePort}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
        ),
        if (entry.error != null) ...[
          const SizedBox(height: 2),
          Text(
            entry.error!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: cs.error),
          ),
        ],
      ],
    );
    final actionButton = TpButton(
      key: PortsPanelKeys.forwardAction(entry.id),
      variant: failed ? TpButtonVariant.outline : TpButtonVariant.secondary,
      size: TpControlSize.small,
      onPressed: () => unawaited(onAction()),
      child: Text(actionLabel),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 260;
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [summary, const SizedBox(height: 6), actionButton],
            );
          }
          return Row(
            children: [
              Expanded(child: summary),
              const SizedBox(width: 8),
              actionButton,
            ],
          );
        },
      ),
    );
  }
}

class _AddForwardDialog extends StatefulWidget {
  const _AddForwardDialog({this.initialRemoteHost = '127.0.0.1'});

  final String initialRemoteHost;

  @override
  State<_AddForwardDialog> createState() => _AddForwardDialogState();
}

class _AddForwardDialogState extends State<_AddForwardDialog> {
  final _localPortController = TextEditingController();
  late final _remoteHostController = TextEditingController(
    text: widget.initialRemoteHost,
  );
  final _remotePortController = TextEditingController();
  String? _localPortError;
  String? _remotePortError;
  bool _remoteHostError = false;

  @override
  void dispose() {
    _localPortController.dispose();
    _remoteHostController.dispose();
    _remotePortController.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    final localRaw = _localPortController.text.trim();
    final remoteHost = _remoteHostController.text.trim();
    final remoteRaw = _remotePortController.text.trim();
    // Empty local port means "pick a free port".
    final localPort = localRaw.isEmpty ? 0 : int.tryParse(localRaw);
    final remotePort = int.tryParse(remoteRaw);
    final localValid =
        localPort != null &&
        localPort >= 0 &&
        localPort <= PortForwardConfig.maxPort;
    final remoteValid =
        remotePort != null &&
        remotePort >= PortForwardConfig.minPort &&
        remotePort <= PortForwardConfig.maxPort;
    final hostValid = remoteHost.isNotEmpty;
    setState(() {
      _localPortError = localValid ? null : l10n.portsInvalidPort;
      _remotePortError = remoteValid ? null : l10n.portsInvalidPort;
      _remoteHostError = remoteHost.isEmpty;
    });
    if (!localValid || !remoteValid || !hostValid) return;
    final config = PortForwardConfig(
      localPort: localPort,
      remoteHost: remoteHost,
      remotePort: remotePort,
    );
    if (!config.isValid) return;
    Navigator.of(context).pop(config);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TpDialog(
      key: PortsPanelKeys.addForwardDialog,
      maxWidth: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TpDialogHeader(title: l10n.portsForwardTitle),
          const SizedBox(height: 4),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TpInput(
                key: PortsPanelKeys.localPortInput,
                controller: _localPortController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.portsLocalPort,
                  errorText: _localPortError,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 12),
              TpInput(
                key: PortsPanelKeys.remoteHostInput,
                controller: _remoteHostController,
                decoration: InputDecoration(
                  labelText: l10n.portsRemoteHost,
                  errorText: _remoteHostError ? l10n.portsInvalidPort : null,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 12),
              TpInput(
                key: PortsPanelKeys.remotePortInput,
                controller: _remotePortController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.portsRemotePort,
                  errorText: _remotePortError,
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
          TpDialogActions(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TpButton(
                    key: PortsPanelKeys.cancelForward,
                    variant: TpButtonVariant.outline,
                    size: TpControlSize.small,
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.portsCancel),
                  ),
                  const SizedBox(width: 8),
                  TpButton(
                    key: PortsPanelKeys.submitForward,
                    variant: TpButtonVariant.primary,
                    size: TpControlSize.small,
                    onPressed: _submit,
                    child: Text(l10n.portsForwardAdd),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
