// Painter for one row of the commit history graph.
//
// Everything is drawn inside a single row so the list can stay a plain
// `ListView.builder`: no global canvas, no scroll offsets. Lane colours are
// keyed by lane index, so a lane keeps its colour while it runs down the list
// (and across page boundaries).

import 'package:flutter/material.dart';

import 'git_graph_layout.dart';

/// Horizontal space one lane occupies, in logical pixels.
const double gitGraphLaneWidth = 12;

/// Radius of a normal commit dot.
const double gitGraphNodeRadius = 3.2;

/// Lanes painted before the canvas clips — keeps a 248dp tool panel readable
/// when a repository has many parallel branches.
const int gitGraphMaxLanes = 5;

/// Colours cycled per lane. Chosen to stay legible on light and dark themes.
const List<Color> gitGraphPalette = [
  Color(0xFF3B82F6),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEF4444),
  Color(0xFF8B5CF6),
  Color(0xFF06B6D4),
  Color(0xFFEC4899),
  Color(0xFF84CC16),
];

/// Colour of [lane] — stable for the whole graph.
Color gitGraphLaneColor(int lane) =>
    gitGraphPalette[lane.abs() % gitGraphPalette.length];

/// Paints the edges and the node of one graph row.
class GitGraphRowPainter extends CustomPainter {
  GitGraphRowPainter({
    required this.row,
    required this.surfaceColor,
    this.selected = false,
  });

  final GitGraphRow row;

  /// Background the row is painted on, used for the merge node's inner disc.
  final Color surfaceColor;

  final bool selected;

  double _x(int lane) => lane * gitGraphLaneWidth + gitGraphLaneWidth / 2;

  Paint _stroke(Color color) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;

  Paint _fill(Color color) => Paint()
    ..color = color
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;

  void _vertical(Canvas canvas, int lane, double from, double to) {
    if (to <= from) return;
    final x = _x(lane);
    canvas.drawLine(
      Offset(x, from),
      Offset(x, to),
      _stroke(gitGraphLaneColor(lane)),
    );
  }

  void _curve(
    Canvas canvas,
    int lane,
    Offset start,
    Offset c1,
    Offset c2,
    Offset end,
  ) {
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
    canvas.drawPath(path, _stroke(gitGraphLaneColor(lane)));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final height = size.height;
    final mid = height / 2;
    final nodeX = _x(row.nodeLane);
    final nodeCenter = Offset(nodeX, mid);

    for (final lane in row.throughLanes) {
      _vertical(canvas, lane, 0, height);
    }

    for (final lane in row.incomingLanes) {
      final x = _x(lane);
      if (lane == row.nodeLane) {
        _vertical(canvas, lane, 0, mid);
      } else {
        _curve(
          canvas,
          lane,
          Offset(x, 0),
          Offset(x, mid * 0.72),
          Offset(nodeX, mid * 0.28),
          nodeCenter,
        );
      }
    }

    for (final lane in row.outgoingLanes) {
      final x = _x(lane);
      if (lane == row.nodeLane) {
        _vertical(canvas, lane, mid, height);
      } else {
        _curve(
          canvas,
          lane,
          nodeCenter,
          Offset(nodeX, height - mid * 0.28),
          Offset(x, height - mid * 0.72),
          Offset(x, height),
        );
      }
    }

    final color = gitGraphLaneColor(row.nodeLane);
    if (selected) {
      canvas.drawCircle(
        nodeCenter,
        gitGraphNodeRadius * 2.6,
        _fill(color.withValues(alpha: 0.2)),
      );
    }
    if (row.isMerge) {
      // Merge commit: a ring so joins stand out from ordinary commits.
      canvas.drawCircle(nodeCenter, gitGraphNodeRadius + 1.1, _fill(color));
      canvas.drawCircle(
        nodeCenter,
        gitGraphNodeRadius - 1.2,
        _fill(surfaceColor),
      );
    } else {
      canvas.drawCircle(nodeCenter, gitGraphNodeRadius, _fill(color));
    }
    if (row.isHead) {
      canvas.drawCircle(
        nodeCenter,
        gitGraphNodeRadius + 2.4,
        _stroke(color.withValues(alpha: 0.75))..strokeWidth = 1.1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant GitGraphRowPainter oldDelegate) =>
      oldDelegate.row != row ||
      oldDelegate.selected != selected ||
      oldDelegate.surfaceColor != surfaceColor;
}

/// Sizes and clips a [GitGraphRowPainter] for one list row.
///
/// Intended to fill a `Positioned(left: 0, top: 0, bottom: 0, width: …)` slot
/// behind a commit tile: the painter takes whatever height the row ends up
/// with, so wrapped subjects and ref labels cannot clip the graph.
class GitGraphRowView extends StatelessWidget {
  const GitGraphRowView({
    super.key,
    required this.row,
    this.selected = false,
    this.laneCount,
  });

  final GitGraphRow row;
  final bool selected;

  /// Lanes to reserve space for; defaults to all lanes of this row, capped at
  /// [gitGraphMaxLanes].
  final int? laneCount;

  /// Pixel width needed for [lanes] lanes (capped at [gitGraphMaxLanes]).
  static double widthFor(int lanes) {
    final visible = lanes < 1
        ? 1
        : lanes > gitGraphMaxLanes
        ? gitGraphMaxLanes
        : lanes;
    return visible * gitGraphLaneWidth;
  }

  @override
  Widget build(BuildContext context) {
    final lanes = laneCount ?? row.laneCount;
    final width = widthFor(lanes);
    final surface = Theme.of(context).colorScheme.surface;
    return SizedBox(
      width: width,
      height: double.infinity,
      child: ClipRect(
        child: CustomPaint(
          painter: GitGraphRowPainter(
            row: row,
            surfaceColor: surface,
            selected: selected,
          ),
          size: Size(width, 0),
        ),
      ),
    );
  }
}
