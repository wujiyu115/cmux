import 'package:flutter/widgets.dart';

/// Shared spacing and touch targets for the paired mobile client.
abstract final class MobileLayout {
  static const double gutter = 16;
  static const double inset = 16;
  static const double gap = 12;
  static const double smallGap = 8;
  static const double sectionGap = 24;
  static const double touch = 48;
  static const double row = 56;
  static const double radius = 16;

  static const EdgeInsets pagePadding = EdgeInsets.all(gutter);
}
