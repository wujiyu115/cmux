import 'dart:async';

import 'package:flutter_alacritty/flutter_alacritty.dart';

import 'terminal_mirror_takeover.dart';

/// Grace window after the last mirroring phone leaves before the desktop grid
/// is pushed back to the PTY. A quick tab switch (A→B→A) resubscribes inside
/// this window and cancels the restore, so the PTY never pays a pointless
/// phone→desktop→phone resize round trip.
const Duration kMirrorDesktopRestoreDelay = Duration(milliseconds: 300);

/// Who currently owns the shared PTY's cell grid.
enum TerminalGridOwner {
  /// The desktop pane's own layout.
  desktop,

  /// The most recent phone-driven resize.
  phone,
}

/// Arbitrates a terminal's single PTY grid between the desktop pane and any
/// number of mirroring phones, and owns input-right ownership separately from
/// grid ownership.
///
/// Rules:
/// - No phone attached (`viewers == 0`): the desktop is the only writer. Desktop
///   resizes push immediately — there is no unconditional delay.
/// - At least one phone attached and holding input: desktop resizes are only
///   remembered as the restore baseline, never pushed, so the two ends never
///   fight over SIGWINCH.
/// - The last phone leaves: the takeover clears synchronously (the desktop pane
///   becomes visible/writable at once), and the desktop grid is pushed after
///   [restoreDelay] — or right away if the desktop already owns the grid, or if
///   the desktop really resizes inside the window.
/// - Input ownership is released independently of the grid: [releaseInput] hands
///   the keyboard to the desktop and pushes the desktop grid at once, so the
///   desktop never types on a phone-sized PTY.
class TerminalMirrorArbitrator {
  TerminalMirrorArbitrator({
    required void Function(int columns, int rows) pushPtyResize,
    Duration restoreDelay = kMirrorDesktopRestoreDelay,
    Timer Function(Duration duration, void Function() callback)? timerFactory,
  }) : _pushPtyResize = pushPtyResize,
       _restoreDelay = restoreDelay,
       _timerFactory = timerFactory ?? Timer.new;

  final void Function(int columns, int rows) _pushPtyResize;
  final Duration _restoreDelay;
  final Timer Function(Duration duration, void Function() callback)
  _timerFactory;

  int _viewers = 0;
  bool _inputOwnedByPhone = false;
  TerminalGridOwner _gridOwner = TerminalGridOwner.desktop;

  /// Last grid the PTY was actually sized to; seeds the banner before the
  /// first phone resize arrives.
  int _ptyCols = 0;
  int _ptyRows = 0;

  /// The desktop pane's own grid: the restore target, kept current while a
  /// phone owns the PTY.
  int _desktopCols = 0;
  int _desktopRows = 0;

  Timer? _restoreTimer;
  int _restoreGeneration = 0;
  bool _disposed = false;

  /// Phones currently mirroring this terminal.
  int get viewers => _viewers;

  /// Whether a phone currently owns the shared grid (desktop must not push).
  bool get phoneOwnsGrid =>
      _viewers > 0 &&
      _inputOwnedByPhone &&
      _gridOwner == TerminalGridOwner.phone;

  /// Whether the desktop pane must refuse input.
  bool get inputOwnedByPhone => _inputOwnedByPhone;

  /// Whether a desktop-size restore is waiting for the grace window to pass.
  bool get hasPendingDesktopRestore => _restoreTimer != null;

  /// Snapshot for listeners; null with zero viewers (desktop owns everything).
  TerminalMirrorTakeover? get takeover {
    if (_viewers == 0) return null;
    return TerminalMirrorTakeover(
      viewers: _viewers,
      cols: _ptyCols,
      rows: _ptyRows,
      inputOwnedByPhone: _inputOwnedByPhone,
    );
  }

  /// A phone began mirroring. [desktopCols]/[desktopRows] seed the desktop
  /// baseline the PTY returns to once every phone leaves.
  TerminalMirrorTakeover? attach({
    required int desktopCols,
    required int desktopRows,
  }) {
    if (_disposed) return null;
    _cancelRestore();
    _seed(desktopCols, desktopRows);
    _viewers++;
    _inputOwnedByPhone = true;
    // Re-subscribing inside the grace window keeps phone grid ownership, so
    // the pending desktop restore never fires; a fresh phone that never
    // resizes leaves the desktop as the grid owner and schedules nothing.
    return takeover;
  }

  /// A phone stopped mirroring (unsubscribe, host PTY end, or dropped link).
  /// Survivors keep the grid; the last one schedules the desktop restore.
  ///
  /// Callers that already applied the returned takeover must refresh listeners:
  /// the takeover turns null synchronously when the last viewer leaves.
  TerminalMirrorTakeover? detach() {
    if (_disposed || _viewers == 0) return takeover;
    _viewers--;
    if (_viewers > 0) return takeover;
    _inputOwnedByPhone = false;
    if (_gridOwner == TerminalGridOwner.phone) {
      _scheduleRestore();
    }
    return null;
  }

  /// The desktop pane reported its own grid (real size change / reveal fit).
  /// Returns true when the caller should push the resize to the PTY now.
  bool desktopResize(int columns, int rows) {
    if (_disposed) return false;
    if (columns < kMinTerminalColumns || rows < kMinTerminalRows) return false;
    _desktopCols = columns;
    _desktopRows = rows;
    if (phoneOwnsGrid) return false;
    // A real desktop size change supersedes a pending grace-window restore.
    _cancelRestore();
    _gridOwner = TerminalGridOwner.desktop;
    _ptyCols = columns;
    _ptyRows = rows;
    return true;
  }

  /// A phone reported its own grid. Returns true when the caller should push
  /// the resize to the PTY now.
  bool mirrorResize(int columns, int rows) {
    if (_disposed || _viewers == 0) return false;
    if (columns < kMinTerminalColumns || rows < kMinTerminalRows) return false;
    // After an explicit input release the desktop owns the PTY; a stale resize
    // from a still-attached phone must not steal it back.
    if (!_inputOwnedByPhone) return false;
    _gridOwner = TerminalGridOwner.phone;
    _ptyCols = columns;
    _ptyRows = rows;
    return true;
  }

  /// Explicitly releases the phone's input right while phones may stay
  /// attached. Returns the grid to push to the PTY right away, or null when
  /// nothing changed.
  ({int cols, int rows})? releaseInput() {
    if (_disposed || _viewers == 0 || !_inputOwnedByPhone) return null;
    _inputOwnedByPhone = false;
    _cancelRestore();
    _gridOwner = TerminalGridOwner.desktop;
    if (_desktopCols < kMinTerminalColumns || _desktopRows < kMinTerminalRows) {
      return null;
    }
    _ptyCols = _desktopCols;
    _ptyRows = _desktopRows;
    return (cols: _desktopCols, rows: _desktopRows);
  }

  /// Session teardown: a late timer must never resize a dead session.
  void dispose() {
    _disposed = true;
    _cancelRestore();
    _viewers = 0;
    _inputOwnedByPhone = false;
  }

  void _seed(int desktopCols, int desktopRows) {
    if (desktopCols >= kMinTerminalColumns && desktopRows >= kMinTerminalRows) {
      _desktopCols = desktopCols;
      _desktopRows = desktopRows;
    }
    if (_ptyCols < kMinTerminalColumns || _ptyRows < kMinTerminalRows) {
      _ptyCols = _desktopCols;
      _ptyRows = _desktopRows;
    }
  }

  void _scheduleRestore() {
    _cancelRestore();
    if (_desktopCols < kMinTerminalColumns || _desktopRows < kMinTerminalRows) {
      return;
    }
    final generation = _restoreGeneration;
    _restoreTimer = _timerFactory(_restoreDelay, () {
      if (_disposed || generation != _restoreGeneration) return;
      if (_restoreTimer == null) return;
      _restoreTimer = null;
      if (_viewers > 0 || _gridOwner != TerminalGridOwner.phone) return;
      _gridOwner = TerminalGridOwner.desktop;
      _ptyCols = _desktopCols;
      _ptyRows = _desktopRows;
      _pushPtyResize(_desktopCols, _desktopRows);
    });
  }

  void _cancelRestore() {
    _restoreGeneration++;
    _restoreTimer?.cancel();
    _restoreTimer = null;
  }
}
