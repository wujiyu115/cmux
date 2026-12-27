import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/voice_input_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/stt/transcript_insertion.dart';
import 'voice/voice_settings_page.dart';

/// Dictation button for the paired mobile chat composer.
///
/// The recognition session lives in [VoiceInputCubit], which is shared with the
/// terminal composer and outlives this widget, so this control is a *guest* of
/// the cubit rather than its owner:
///
///  * It remembers whether the live session is one it opened ([_ownsSession]).
///    Only then does it insert transcripts, surface failures, or call
///    `stopListening` — a dispose, a hide, or an unrelated final must never
///    paste into this composer or kill somebody else's recording.
///  * On dispose / when [TickerMode] turns the control invisible it stops its
///    own session, because a microphone outliving the screen it was opened for
///    is a privacy problem, not a cosmetic one.
///  * Its subscriptions are cancelled in [dispose] before anything else, so a
///    late transcript can never write into a controller the page may already
///    have disposed.
class MirrorChatVoice extends StatefulWidget {
  const MirrorChatVoice({
    super.key,
    required this.controller,
    required this.enabled,
    required this.foreground,
  });

  /// The chat composer's draft controller. Final transcripts are inserted at
  /// its caret, replacing any selection.
  final TextEditingController controller;

  /// False while the mirror is offline. The control stays in the action row
  /// (no reflow) but ignores taps and drops any session it no longer owns.
  final bool enabled;

  /// Icon tint handed down by the composer, so the glyph matches the row's
  /// other controls instead of guessing at a theme color.
  final Color foreground;

  /// The slot the composer reserves for this control.
  static const double size = kMinInteractiveDimension;

  static const double _iconSize = 22;

  @override
  State<MirrorChatVoice> createState() => _MirrorChatVoiceState();
}

class _MirrorChatVoiceState extends State<MirrorChatVoice>
    with SingleTickerProviderStateMixin {
  /// Captured in [initState]: [dispose] has no usable `context` to read it
  /// with, and the stop-own-session path must run there.
  late final VoiceInputCubit _voice;

  late final AnimationController _pulse;

  StreamSubscription<String>? _transcripts;
  StreamSubscription<VoiceInputFailure>? _failures;
  StreamSubscription<VoiceInputState>? _states;

  /// Whether the currently live session is one *this* widget opened. Cleared
  /// the moment the cubit returns to idle, so a transcript or failure from a
  /// session started elsewhere is ignored.
  bool _ownsSession = false;

  /// Last [TickerMode] value seen. A hidden control (another tab, an offstage
  /// route) must not keep the microphone hot or animate its pulse ring.
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _voice = context.read<VoiceInputCubit>();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    // Broadcast streams: subscribing here does not steal events from the
    // terminal composer or the failure messenger.
    _transcripts = _voice.transcripts.listen(_onTranscript);
    _failures = _voice.failures.listen(_onFailure);
    _states = _voice.stream.listen(_onState);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reading TickerMode here registers the dependency, so this runs again the
    // instant the control is hidden or shown.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    if (!visible) _releaseOwnSession();
    _syncPulse();
  }

  @override
  void didUpdateWidget(MirrorChatVoice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _releaseOwnSession();
    _syncPulse();
  }

  /// Stops the session and drops ownership, but only if this widget owns it.
  void _releaseOwnSession() {
    if (!_ownsSession) return;
    _ownsSession = false;
    unawaited(_voice.stopListening());
    _syncPulse();
  }

  void _syncPulse() {
    if (!mounted) return;
    final live =
        _ownsSession &&
        _visible &&
        _voice.state.status == VoiceInputStatus.listening;
    if (live) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  void _onState(VoiceInputState state) {
    if (!mounted) return;
    // The session ended (tap-stop, failure, or the cubit's own cap): whatever
    // arrives next belongs to a later session, not this one.
    if (state.status == VoiceInputStatus.idle && _ownsSession) {
      setState(() => _ownsSession = false);
    }
    _syncPulse();
  }

  void _onTranscript(String text) {
    // The stale-paste guard: no ownership, hidden, disabled, or already
    // disposed means the text is not ours to insert.
    if (!mounted || !_ownsSession || !_visible || !widget.enabled) return;
    if (text.isEmpty) return;
    widget.controller.value = insertTranscript(widget.controller.value, text);
  }

  void _onFailure(VoiceInputFailure failure) {
    // A failure from another consumer's session has its own messenger; showing
    // it here too would double the snack bar.
    if (!mounted || !_ownsSession) return;
    final l10n = context.l10n;
    final message = switch (failure) {
      VoiceInputFailure.permissionDenied => l10n.voiceInputPermissionDenied,
      VoiceInputFailure.failed => l10n.voiceInputFailed,
    };
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  void _onTap() {
    if (!widget.enabled || !_visible) return;
    final state = _voice.state;
    if (_ownsSession) {
      // Still handshaking: the spinner is not tappable, matching the composer.
      if (state.status != VoiceInputStatus.listening) return;
      setState(() => _ownsSession = false);
      _syncPulse();
      unawaited(_voice.stopListening());
      return;
    }
    // Someone else holds the session: leave it alone rather than hijacking or
    // stopping a recording this button did not start.
    if (state.status != VoiceInputStatus.idle) return;
    if (!state.configured) {
      // An unconfigured backend has no credentials, so a tap could only fail
      // opaquely; configuration is the tap's only useful outcome.
      Navigator.of(context).push(VoiceSettingsPage.route(_voice));
      return;
    }
    setState(() => _ownsSession = true);
    _syncPulse();
    unawaited(_voice.startListening());
  }

  @override
  void dispose() {
    // Cancel first: a transcript landing after dispose must not write into a
    // controller the page may be about to dispose.
    unawaited(_transcripts?.cancel());
    unawaited(_failures?.cancel());
    unawaited(_states?.cancel());
    _transcripts = null;
    _failures = null;
    _states = null;
    _pulse.dispose();
    // Only stop our own recording: the terminal composer or another pane may
    // own the live session, and unmounting this button must not end it.
    if (_ownsSession) {
      _ownsSession = false;
      unawaited(_voice.stopListening());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<VoiceInputCubit, VoiceInputState>(
      // VoiceInputState has no value equality: without this guard every emit
      // would rebuild the button and restart its pulse ring.
      buildWhen: (a, b) =>
          a.status != b.status ||
          a.configured != b.configured ||
          a.available != b.available ||
          a.provider != b.provider,
      builder: (context, state) {
        final l10n = context.l10n;
        // A live session this widget does not own reads as idle: showing
        // "listening" on a button that must not stop it would be a lie.
        final status = _ownsSession && _visible && widget.enabled
            ? state.status
            : VoiceInputStatus.idle;
        final VoidCallback? onTap =
            !widget.enabled || status == VoiceInputStatus.starting
            ? null
            : _onTap;
        return SizedBox(
          width: MirrorChatVoice.size,
          height: MirrorChatVoice.size,
          child: Opacity(
            opacity: widget.enabled ? 1 : 0.38,
            child: Semantics(
              button: true,
              enabled: widget.enabled,
              label: status == VoiceInputStatus.listening
                  ? l10n.voiceInputStop
                  : l10n.voiceInputStart,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    if (status == VoiceInputStatus.listening)
                      _PulseRing(animation: _pulse, color: widget.foreground),
                    switch (status) {
                      // Minting a token and shaking hands takes a beat; a
                      // spinner reads as working, an idle glyph reads as an
                      // unresponsive tap.
                      VoiceInputStatus.starting => SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: widget.foreground,
                        ),
                      ),
                      VoiceInputStatus.listening => Icon(
                        Icons.mic,
                        size: MirrorChatVoice._iconSize,
                        color: widget.foreground,
                      ),
                      VoiceInputStatus.idle => Icon(
                        Icons.mic_none,
                        size: MirrorChatVoice._iconSize,
                        color: widget.foreground,
                      ),
                    },
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Expanding, fading ring drawn behind the mic while a session is live.
class _PulseRing extends StatelessWidget {
  const _PulseRing({required this.animation, required this.color});

  final Animation<double> animation;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = animation.value;
          return Transform.scale(
            scale: lerpDouble(1.0, 1.6, t)!,
            child: Opacity(
              opacity: lerpDouble(0.35, 0.0, t)!,
              child: Container(
                width: MirrorChatVoice._iconSize,
                height: MirrorChatVoice._iconSize,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
          );
        },
      ),
    );
  }
}
