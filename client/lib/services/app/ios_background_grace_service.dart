import 'dart:io';

import 'package:flutter/services.dart';

import '../../utils/logging/logger.dart';

/// Extends the iOS background execution window while the app is backgrounded.
///
/// iOS suspends the process a few seconds after the UI leaves the screen; a
/// `beginBackgroundTask` assertion stretches that to ~30s, covering the
/// "switch away briefly and come right back" pattern without any background
/// entitlement. The pairing mirror's keep-alive pings keep flowing during the
/// window. [end] must be called on foreground return — the native side owns
/// the task id, so an assertion that expired while backgrounded is simply
/// never re-ended (re-used ids cannot be killed by a stale call).
///
/// Lifecycle callbacks arrive without being awaited, so `hidden` → `resumed`
/// can reach this service while the `beginBackgroundTask` reply is still in
/// flight. Channel round-trips are therefore serialized: an [end] issued
/// mid-begin waits for that reply and then releases whatever the runtime
/// granted, instead of being dropped because nothing was marked held yet.
class IosBackgroundGraceService {
  IosBackgroundGraceService({MethodChannel? channel, bool? enabled})
    : _channel = channel ?? const MethodChannel('teampilot/background_grace'),
      _enabled = enabled ?? Platform.isIOS;

  final MethodChannel _channel;
  final bool _enabled;

  bool _held = false;

  /// True from the moment a `beginBackgroundTask` call is dispatched until a
  /// matching `endBackgroundTask` is. Native's `graceTaskId == .invalid` guard
  /// makes the extra end call safe, so a begin whose reply was rejected still
  /// releases on the next [end].
  bool _nativeMayHold = false;

  /// Tail of the serialized channel queue.
  Future<void> _serialized = Future<void>.value();

  bool get isHeld => _held;

  /// Starts a background task assertion. No-op when disabled (non-iOS) or one
  /// is already held.
  Future<void> begin() => _serialize(() async {
    if (!_enabled || _held) return;
    _nativeMayHold = true;
    try {
      final granted = await _channel.invokeMethod<int>('beginBackgroundTask');
      _held = granted != null && granted >= 0;
      _nativeMayHold = _held;
      if (_held) {
        appLogger.d('[background-grace] assertion held');
      } else {
        appLogger.d('[background-grace] no background time granted');
      }
    } on MissingPluginException {
      _nativeMayHold = false;
      appLogger.d('[background-grace] native handler missing');
    } on PlatformException catch (e) {
      // The reply failed after the call reached native, so the assertion may
      // exist: leave [_nativeMayHold] set for the next [end] to release.
      _held = false;
      appLogger.d('[background-grace] begin failed: ${e.message}');
    }
  });

  /// Releases the assertion. Safe when none is held.
  Future<void> end() => _serialize(() async {
    if (!_enabled || (!_held && !_nativeMayHold)) return;
    _held = false;
    _nativeMayHold = false;
    try {
      await _channel.invokeMethod<void>('endBackgroundTask');
    } on MissingPluginException {
      // Process teardown or engine not ready; nothing to recover.
    } on PlatformException catch (e) {
      appLogger.d('[background-grace] end failed: ${e.message}');
    }
  });

  /// Runs [action] after every previously queued request settled, keeping the
  /// queue alive even if an action escapes with an error.
  Future<void> _serialize(Future<void> Function() action) {
    final result = _serialized.then((_) => action());
    _serialized = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return result;
  }
}
