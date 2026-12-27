import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/pairing_transfer_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import 'mobile_layout.dart';

String _size(int bytes) {
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(2)} GiB';
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MiB';
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
  return '$bytes B';
}

/// Follows the connection-owned transfer, so this card can move between the
/// mirror and workbench without losing the checkpoint or controls.
class MobileTransferBar extends StatelessWidget {
  const MobileTransferBar({super.key, required this.cubit});
  final PairingTransferCubit cubit;

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<PairingTransferCubit, PairingTransferState>(
    bloc: cubit,
    builder: (context, state) {
      if (state.phase == TransferPhase.idle) return const SizedBox.shrink();
      final l = context.l10n;
      final running = state.phase == TransferPhase.running;
      final paused = state.phase == TransferPhase.paused;
      final failed = state.phase == TransferPhase.failed;
      final complete = state.phase == TransferPhase.complete;
      final action = state.upload
          ? l.mobileTransferUploadAction
          : l.mobileTransferDownloadAction;
      final ratio = state.total > 0
          ? (state.sent / state.total).clamp(0.0, 1.0)
          : null;
      final progress = complete
          ? 1.0
          : state.phase == TransferPhase.picking
          ? null
          : ratio;
      final trailing = <Widget>[
        if (running)
          IconButton(
            tooltip: l.mobileTransferPause,
            icon: const Icon(Icons.pause, size: 20),
            onPressed: cubit.pause,
          ),
        if (paused || failed)
          IconButton(
            tooltip: l.mobileTransferResume,
            icon: const Icon(Icons.play_arrow, size: 20),
            onPressed: cubit.resume,
          ),
        if (!complete)
          IconButton(
            tooltip: l.mobileTransferCancel,
            icon: const Icon(Icons.close, size: 20),
            onPressed: cubit.cancel,
          )
        else
          IconButton(
            tooltip: l.mobileTransferDismiss,
            icon: const Icon(Icons.close, size: 20),
            onPressed: cubit.cancel,
          ),
      ];
      final String status = switch (state.phase) {
        TransferPhase.picking => l.mobileTransferPick,
        TransferPhase.pausing => l.mobileTransferPausing,
        TransferPhase.paused =>
          '${l.mobileTransferPaused} · ${_size(state.sent)} / ${_size(state.total)}',
        TransferPhase.offline => l.mobileTransferOffline,
        TransferPhase.saving => l.mobileTransferSaving,
        TransferPhase.failed => l.mobileTransferFailed,
        TransferPhase.complete => l.mobileTransferComplete(
          state.name,
          _size(state.total),
        ),
        TransferPhase.running => [
          l.mobileTransferRunning(action),
          if (state.total > 0) '${_size(state.sent)} / ${_size(state.total)}',
          if (running && state.speed > 0) '${_size(state.speed)}/s',
        ].join(' · '),
        TransferPhase.idle => '',
      };
      return Card(
        margin: const EdgeInsets.fromLTRB(
          MobileLayout.gutter,
          MobileLayout.smallGap,
          MobileLayout.gutter,
          MobileLayout.smallGap,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MobileLayout.radius),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            MobileLayout.inset,
            MobileLayout.gap,
            MobileLayout.smallGap,
            MobileLayout.gap,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    state.upload ? Icons.upload_file : Icons.download,
                    size: 20,
                  ),
                  const SizedBox(width: MobileLayout.smallGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          state.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          status,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  ...trailing,
                ],
              ),
              if (!complete)
                Padding(
                  padding: const EdgeInsets.only(right: MobileLayout.smallGap),
                  child: LinearProgressIndicator(value: progress, minHeight: 4),
                ),
              if (complete && state.path != null)
                Padding(
                  padding: const EdgeInsets.only(
                    top: MobileLayout.smallGap,
                    right: MobileLayout.smallGap,
                  ),
                  child: SelectableText(
                    l.mobileTransferSaved(state.path!),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
