import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/pairing_client_cubit.dart';
import '../../l10n/l10n_extensions.dart';

/// Keep the last frame in place during a quick handoff. Input is gated by the
/// cubit immediately, independent of when the status becomes visible.
class PairingReconnectStrip extends StatelessWidget {
  const PairingReconnectStrip({super.key, required this.cubit});

  final PairingClientCubit cubit;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<PairingClientCubit, PairingClientState>(
        bloc: cubit,
        builder: (_, state) => state.reconnecting
            ? _Recovery(cubit: cubit, busy: cubit.retryInFlight)
            : const SizedBox.shrink(),
      );
}

class _Recovery extends StatefulWidget {
  const _Recovery({required this.cubit, required this.busy});
  final PairingClientCubit cubit;
  final bool busy;

  @override
  State<_Recovery> createState() => _RecoveryState();
}

class _RecoveryState extends State<_Recovery> {
  Timer? _reveal;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _reveal = Timer(
      const Duration(milliseconds: 450),
      () => setState(() => _visible = true),
    );
  }

  @override
  void dispose() {
    _reveal?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final l = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: colors.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: Row(
            children: [
              Icon(
                Icons.wifi_off_rounded,
                size: 18,
                color: colors.onTertiaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.busy ? l.mobileReconnecting : l.mobileOfflineReadOnly,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onTertiaryContainer,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.busy)
                Padding(
                  padding: const EdgeInsets.all(15),
                  child: SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.onTertiaryContainer,
                    ),
                  ),
                )
              else
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onTertiaryContainer,
                    minimumSize: const Size(64, 46),
                    maximumSize: Size.infinite,
                  ),
                  onPressed: widget.cubit.retryNow,
                  child: Text(l.mobileRetryNow),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
