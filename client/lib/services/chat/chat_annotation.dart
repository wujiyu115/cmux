import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/foundation.dart';

/// One box drawn on a screenshot. [rect] is normalized (0..1) against the
/// source image, so the same annotation survives re-encoding and scaling.
@immutable
class ChatAnnotation {
  const ChatAnnotation({required this.rect, this.note = ''});

  final Rect rect;
  final String note;

  ChatAnnotation copyWith({Rect? rect, String? note}) =>
      ChatAnnotation(rect: rect ?? this.rect, note: note ?? this.note);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatAnnotation && other.rect == rect && other.note == note;

  @override
  int get hashCode => Object.hash(rect, note);
}

/// An immutable annotation document with its own undo stack (the previous
/// documents are kept, so undo never mutates a box the UI is painting).
@immutable
class ChatAnnotations {
  const ChatAnnotations._(this.boxes, this._undo);

  const ChatAnnotations.empty() : this._(const <ChatAnnotation>[], const []);

  /// Hard caps: a screenshot with dozens of boxes is neither readable nor
  /// cheap to rasterize.
  static const int maxBoxes = 24;
  static const int maxNoteLength = 280;

  /// A drag smaller than this fraction of the image is treated as a tap.
  static const double minSide = 0.012;

  final List<ChatAnnotation> boxes;
  final List<List<ChatAnnotation>> _undo;

  bool get isEmpty => boxes.isEmpty;
  bool get isFull => boxes.length >= maxBoxes;
  bool get canUndo => _undo.isNotEmpty;
  int get length => boxes.length;

  /// Clamps [rect] into the image and returns null when it is too small.
  static Rect? normalize(Rect rect) {
    final left = rect.left.clamp(0.0, 1.0);
    final top = rect.top.clamp(0.0, 1.0);
    final right = rect.right.clamp(0.0, 1.0);
    final bottom = rect.bottom.clamp(0.0, 1.0);
    if (right - left < minSide || bottom - top < minSide) return null;
    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// Adds a box (already normalized by [normalize]) or returns this document
  /// unchanged when the template is full.
  ChatAnnotations add(Rect rect, {String note = ''}) {
    if (isFull) return this;
    final box = ChatAnnotation(rect: rect, note: _cleanNote(note));
    return ChatAnnotations._([...boxes, box], [..._undo, boxes]);
  }

  ChatAnnotations undo() {
    if (_undo.isEmpty) return this;
    return ChatAnnotations._(_undo.last, _undo.sublist(0, _undo.length - 1));
  }

  /// Notes are metadata, not boxes: editing one never pushes an undo step.
  ChatAnnotations updateNote(int index, String note) {
    if (index < 0 || index >= boxes.length) return this;
    final next = [...boxes];
    next[index] = next[index].copyWith(note: _cleanNote(note));
    if (next[index].note == boxes[index].note) return this;
    return ChatAnnotations._(next, _undo);
  }

  ChatAnnotations removeAt(int index) {
    if (index < 0 || index >= boxes.length) return this;
    final next = [...boxes]..removeAt(index);
    return ChatAnnotations._(next, [..._undo, boxes]);
  }

  /// Free-text block kept next to the annotated image: one numbered line per
  /// box that carries a note.
  String get notesText {
    final lines = <String>[];
    for (var i = 0; i < boxes.length; i++) {
      final note = boxes[i].note.trim();
      if (note.isNotEmpty) lines.add('${i + 1}. $note');
    }
    return lines.join('\n');
  }

  /// Maps a point in image pixels to normalized coordinates.
  static Offset toNormalized(Offset point, Size size) {
    if (size.width <= 0 || size.height <= 0) return Offset.zero;
    return Offset(
      (point.dx / size.width).clamp(0.0, 1.0),
      (point.dy / size.height).clamp(0.0, 1.0),
    );
  }

  static String _cleanNote(String value) {
    final trimmed = value.trim();
    return trimmed.length <= maxNoteLength
        ? trimmed
        : trimmed.substring(0, maxNoteLength);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatAnnotations &&
          listEquals(other.boxes, boxes) &&
          _undo.length == other._undo.length;

  @override
  int get hashCode => Object.hash(Object.hashAll(boxes), _undo.length);
}
