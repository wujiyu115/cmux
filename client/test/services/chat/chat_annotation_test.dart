import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_annotation.dart';

void main() {
  const box = Rect.fromLTRB(0.1, 0.2, 0.5, 0.6);

  test('rejects boxes that are too small or outside the image', () {
    expect(ChatAnnotations.normalize(Rect.zero), isNull);
    expect(
      ChatAnnotations.normalize(const Rect.fromLTRB(0.2, 0.2, 0.205, 0.9)),
      isNull,
    );
    expect(
      ChatAnnotations.normalize(const Rect.fromLTRB(-1, -1, 2, 2)),
      const Rect.fromLTRB(0, 0, 1, 1),
    );
  });

  test('adds, undoes and renumbers without touching earlier documents', () {
    const empty = ChatAnnotations.empty();
    final one = empty.add(box);
    final two = one.add(const Rect.fromLTRB(0.4, 0.4, 0.9, 0.9));
    expect(empty.isEmpty, isTrue);
    expect(one.length, 1);
    expect(two.length, 2);
    expect(two.canUndo, isTrue);
    expect(two.undo().boxes, one.boxes);
    expect(two.undo().undo().isEmpty, isTrue);
    expect(empty.undo().isEmpty, isTrue);
  });

  test('caps the number of boxes per image', () {
    var doc = const ChatAnnotations.empty();
    for (var i = 0; i < ChatAnnotations.maxBoxes + 3; i++) {
      doc = doc.add(box);
    }
    expect(doc.length, ChatAnnotations.maxBoxes);
    expect(doc.isFull, isTrue);
    expect(doc.add(box).length, ChatAnnotations.maxBoxes);
  });

  test('notes are trimmed, capped and numbered; editing is not undoable', () {
    final doc = const ChatAnnotations.empty()
        .add(box)
        .add(const Rect.fromLTRB(0.4, 0.4, 0.9, 0.9), note: '  here  ');
    expect(doc.notesText, '2. here');
    final edited = doc.updateNote(
      0,
      '${'x' * ChatAnnotations.maxNoteLength}trailing',
    );
    expect(edited.boxes.first.note.length, ChatAnnotations.maxNoteLength);
    expect(edited.notesText, startsWith('1. xxx'));
    expect(edited.canUndo, isTrue);
    expect(edited.undo().boxes.first.note, isEmpty);
  });

  test('removing a box is undoable and keeps the rest ordered', () {
    final doc = const ChatAnnotations.empty().add(box).add(box).add(box);
    final removed = doc.removeAt(1);
    expect(removed.length, 2);
    expect(removed.undo().length, 3);
    expect(doc.removeAt(9).boxes, doc.boxes);
  });

  test('maps panel points to normalized coordinates and clamps them', () {
    expect(
      ChatAnnotations.toNormalized(const Offset(50, 25), const Size(100, 100)),
      const Offset(0.5, 0.25),
    );
    expect(
      ChatAnnotations.toNormalized(const Offset(-4, 900), const Size(100, 100)),
      const Offset(0, 1),
    );
    expect(ChatAnnotations.toNormalized(Offset.zero, Size.zero), Offset.zero);
  });
}
