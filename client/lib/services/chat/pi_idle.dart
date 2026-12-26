import 'dart:async';
import 'dart:io';

/// Opt-in per local Pi session. Only an observed completed turn can arm the
/// timer. A silent terminal or a transient loss of network is never evidence.
class PiIdle {
  PiIdle({
    required this.inspect,
    required this.suspend,
    required this.resume,
    required this.eligible,
    required this.changed,
    this.delay = const Duration(minutes: 30),
  });
  final Future<Map?> Function() inspect;
  final void Function() suspend, resume, changed;
  final bool Function() eligible;
  final Duration delay;
  bool enabled = false, sleeping = false;
  bool _visible = true, _disposed = false;
  Timer? _timer;
  int _ticket = 0;
  DateTime? _lastMirror;

  void mirrorOpened() {
    _lastMirror = DateTime.now();
    if (sleeping) wake();
  }

  void setEnabled(bool value) {
    if (_disposed || enabled == value) return;
    enabled = value;
    reset();
    changed();
  }

  void visible(bool value) {
    if (_disposed || value == _visible) return;
    _visible = value;
    reset();
    if (_visible && sleeping) wake();
  }

  void wake() {
    if (_disposed || !sleeping) return;
    sleeping = false;
    reset();
    resume();
  }

  bool get _canSleep =>
      enabled && !_disposed && !_visible && !sleeping && eligible();
  bool get _mirrored =>
      _lastMirror != null &&
      DateTime.now().difference(_lastMirror!) < const Duration(seconds: 15);

  void reset() {
    _ticket++;
    _timer?.cancel();
    _timer = null;
    if (_canSleep) _timer = Timer(delay, () => unawaited(_trySleep(_ticket)));
  }

  Future<void> _trySleep(int ticket) async {
    if (!_canSleep || _mirrored) {
      reset();
      return;
    }
    try {
      final state = await inspect();
      final path = state?['sessionFile'];
      if (state == null ||
          path is! String ||
          path.isEmpty ||
          state['isStreaming'] != false ||
          state['isCompacting'] != false ||
          state['pendingMessageCount'] != 0 ||
          state['messageCount'] is! int ||
          (state['messageCount'] as int) <= 0 ||
          (await File(path).length()) <= 0) {
        return;
      }
      if (_ticket != ticket || !_canSleep || _mirrored) return;
      sleeping = true;
      suspend();
    } on Object {
      // A state timeout or inaccessible store leaves the session alive.
    } finally {
      if (_ticket == ticket && !sleeping) reset();
    }
  }

  void dispose() {
    _disposed = true;
    reset();
  }
}
