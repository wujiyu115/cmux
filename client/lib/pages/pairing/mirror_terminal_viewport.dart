import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/widgets.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';
import 'package:flutter_alacritty/input/term_mode.dart' show kModeAltScreen;
import 'package:flutter_alacritty/render/cell_flags.dart'
    show kFlagInverse, kFlagStrikeout, kFlagUnderline;

/// The keyboard covers part of a terminal without changing its logical size.
/// Even a single shrink/grow pair can lose scrollback: Alacritty pulls history
/// into the enlarged grid and ConPTY then repaints over it from row zero.
class MirrorTerminalViewport extends StatefulWidget {
  const MirrorTerminalViewport({
    super.key,
    required this.keyboardHeight,
    required this.engine,
    required this.controller,
    required this.onPtyResize,
    this.theme = TerminalTheme.defaults,
    this.textStyle,
  });

  /// Read above Scaffold. The toolbar's SafeArea already occupied the bottom
  /// system padding before the IME opened, so only add back the difference.
  static double keyboardHeightOf(BuildContext context) => math.max(
    0.0,
    MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.viewPaddingOf(context).bottom,
  );

  final double keyboardHeight;
  final TerminalEngine engine;
  final TerminalController controller;
  final void Function(int columns, int rows) onPtyResize;
  final TerminalTheme theme;
  final TerminalStyle? textStyle;

  @override
  State<MirrorTerminalViewport> createState() => _MirrorTerminalViewportState();
}

class _MirrorTerminalViewportState extends State<MirrorTerminalViewport> {
  final _view = GlobalKey<TerminalViewState>();
  // Capture the row being read at the start of the animation. At the live
  // edge the entire scrollback remains available to pan through.
  double get _offset =>
      widget.engine.grid.displayOffset + widget.engine.grid.scrollFraction;
  late double _readingOffset;

  @override
  void initState() {
    super.initState();
    _readingOffset = _offset;
  }

  @override
  void didUpdateWidget(MirrorTerminalViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.keyboardHeight == 0 && widget.keyboardHeight > 0) {
      _readingOffset = _offset;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: CustomSingleChildLayout(
        delegate: _MirrorLayout(
          widget.keyboardHeight,
          widget.engine.grid,
          _view,
          _readingOffset,
          MediaQuery.devicePixelRatioOf(context),
          widget.theme.background,
        ),
        child: TerminalView(
          widget.engine,
          key: _view,
          controller: widget.controller,
          theme: widget.theme,
          textStyle: widget.textStyle,
          padding: EdgeInsets.zero,
          onPtyResize: widget.onPtyResize,
        ),
      ),
    );
  }
}

class _MirrorLayout extends SingleChildLayoutDelegate {
  _MirrorLayout(
    this.covered,
    this.grid,
    this.view,
    this.readingOffset,
    this.dpr,
    this.background,
  ) : super(relayout: covered > 0 ? grid : null);

  final double covered;
  final TerminalGridView grid;
  final GlobalKey<TerminalViewState> view;
  final double readingOffset;
  final double dpr;
  final int background;

  // Some CLIs paint a status line below the input cursor. Scan only rows
  // below it, starting at the bottom. Most prompts need no scan at all.
  int _lastContentRow() {
    const decoration = kFlagInverse | kFlagStrikeout | kFlagUnderline;
    for (var row = grid.rows - 1; row > grid.cursorRow; row--) {
      for (var col = 0; col < grid.columns; col++) {
        if (grid.codepointAt(row, col) > 32 ||
            grid.bgAt(row, col) != background ||
            grid.flagsAt(row, col) & decoration != 0) {
          return row;
        }
      }
    }
    return grid.cursorRow;
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tightFor(
        width: constraints.maxWidth,
        // Adding back a fractional inset can land just below a physical
        // pixel boundary. Keep the cell count stable without overflowing.
        height:
            ((constraints.maxHeight + covered) * dpr + precisionErrorTolerance)
                .floor() /
            dpr,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    if (covered == 0) return Offset.zero;
    final viewport = view.currentState?.viewport;
    if (viewport == null || grid.rows == 0) return Offset.zero;
    final offset = grid.displayOffset + grid.scrollFraction;
    if (readingOffset > 0 && offset >= readingOffset) return Offset.zero;

    // Use the committed cell pitch. Keep one line of breathing room below
    // ordinary prompts and the bottom edge of a full-screen TUI in view.
    // The caret takes priority when both do not fit above the keyboard.
    final pitch = viewport.cellHeight;
    final cursorTop = viewport.paddingY + grid.cursorRow * pitch;
    final maxPan = grid.cursorVisible || offset > 0
        ? math.min(covered, cursorTop)
        : covered;
    final pan = grid.modeFlags & kModeAltScreen != 0
        ? maxPan
        : (viewport.paddingY + (_lastContentRow() + 2) * pitch - size.height)
              .clamp(0.0, maxPan);
    if (offset <= 0 || pan == 0) return Offset(0, -pan);

    // Reveal the clipped rows continuously as the terminal scrolls. Snapping
    // to the top on the first fractional scroll would skip a keyboard's worth
    // of rows. At the oldest line the full top edge must be reachable.
    final limit = readingOffset > 0
        ? math.min(readingOffset, grid.historySize.toDouble())
        : grid.historySize.toDouble();
    if (offset >= limit) return Offset.zero;
    return Offset(0, -pan * (1 - offset / limit));
  }

  @override
  bool shouldRelayout(_MirrorLayout oldDelegate) =>
      covered != oldDelegate.covered ||
      grid != oldDelegate.grid ||
      readingOffset != oldDelegate.readingOffset ||
      dpr != oldDelegate.dpr ||
      background != oldDelegate.background;
}
