import 'package:flutter/foundation.dart';

/// A phone currently mirroring a terminal. While non-null the desktop pane
/// yields the grid: it stops pushing SIGWINCH and refuses input, so the two
/// ends never fight over the shared PTY's size.
@immutable
class TerminalMirrorTakeover {
  const TerminalMirrorTakeover({
    required this.viewers,
    required this.cols,
    required this.rows,
    this.inputOwnedByPhone = true,
  });

  /// Refcount: more than one phone can mirror the same terminal.
  final int viewers;

  /// The grid the PTY is currently sized to (banner copy). Phone-driven while
  /// [inputOwnedByPhone] holds, desktop-driven once the desktop reclaims it.
  final int cols;
  final int rows;

  /// Whether a mirroring phone still owns the shared input. When false the
  /// desktop pane becomes writable again even though phones stay attached
  /// (explicit release of the input right).
  final bool inputOwnedByPhone;

  TerminalMirrorTakeover copyWith({
    int? viewers,
    int? cols,
    int? rows,
    bool? inputOwnedByPhone,
  }) {
    return TerminalMirrorTakeover(
      viewers: viewers ?? this.viewers,
      cols: cols ?? this.cols,
      rows: rows ?? this.rows,
      inputOwnedByPhone: inputOwnedByPhone ?? this.inputOwnedByPhone,
    );
  }
}
