import 'dart:convert';

import '../diff/diff_model.dart';
import '../diff/unified_diff_parser.dart';

/// Which side of a diff a review note is anchored to.
enum ChatReviewSide {
  left('left'),
  right('right');

  const ChatReviewSide(this.wire);

  /// Stable identifier used in JSON and in the merged prompt text.
  final String wire;

  static ChatReviewSide fromWire(String value) =>
      value == left.wire ? left : right;
}

/// One annotation anchored to a 1-based inclusive line range on one side of a
/// file diff, together with the surrounding context captured at anchor time.
///
/// The captured [lines] and [before]/[after] context are what makes a note
/// verifiable: when the diff changes the anchor is re-checked against the new
/// rows and a note whose lines no longer match is rejected instead of being
/// silently attached to the wrong code.
class ChatReviewNote {
  const ChatReviewNote({
    required this.id,
    required this.path,
    required this.side,
    required this.startLine,
    required this.endLine,
    required this.lines,
    required this.comment,
    this.before = const [],
    this.after = const [],
  });

  final String id;

  /// Repository-relative path, forward slashes.
  final String path;

  final ChatReviewSide side;

  /// 1-based inclusive line range.
  final int startLine;
  final int endLine;

  /// Anchored source lines on [side], in order (no diff markers, no CR).
  final List<String> lines;

  /// Context lines immediately before / after the range on [side].
  final List<String> before;
  final List<String> after;

  final String comment;

  int get lineCount => endLine - startLine + 1;

  ChatReviewNote copyWith({String? comment}) => ChatReviewNote(
    id: id,
    path: path,
    side: side,
    startLine: startLine,
    endLine: endLine,
    lines: lines,
    before: before,
    after: after,
    comment: comment ?? this.comment,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'side': side.wire,
    'startLine': startLine,
    'endLine': endLine,
    'lines': lines,
    'before': before,
    'after': after,
    'comment': comment,
  };

  static ChatReviewNote fromJson(Map<String, Object?> json) => ChatReviewNote(
    id: json['id']! as String,
    path: json['path']! as String,
    side: ChatReviewSide.fromWire(json['side']! as String),
    startLine: json['startLine']! as int,
    endLine: json['endLine']! as int,
    lines: (json['lines']! as List).cast<String>(),
    before: ((json['before'] as List?) ?? const []).cast<String>(),
    after: ((json['after'] as List?) ?? const []).cast<String>(),
    comment: json['comment']! as String,
  );

  /// One block of the merged review draft: location, context and the ask.
  String toPromptBlock() {
    final buffer = StringBuffer()
      ..writeln('#### ${side.wire}:$startLine-$endLine')
      ..writeln('context:');
    var lineNo = startLine - before.length;
    for (final line in before) {
      buffer.writeln('  $lineNo | $line');
      lineNo++;
    }
    for (final line in lines) {
      buffer.writeln('> $lineNo | $line');
      lineNo++;
    }
    for (final line in after) {
      buffer.writeln('  $lineNo | $line');
      lineNo++;
    }
    buffer.write('comment: ${comment.trim()}');
    return buffer.toString();
  }
}

/// Validity of a note against a freshly parsed diff.
enum ChatReviewNoteStatus {
  valid,

  /// The anchored lines still exist but their content changed.
  changed,

  /// The anchored line range no longer exists on that side.
  removed,
}

/// Result of a stale check: a note plus why it was kept or rejected.
class ChatReviewCheck {
  const ChatReviewCheck({required this.note, required this.status});

  final ChatReviewNote note;
  final ChatReviewNoteStatus status;

  bool get isValid => status == ChatReviewNoteStatus.valid;
}

/// Captures a note from parsed diff [result] for [path].
///
/// Returns null when the requested range has no lines on [side].
ChatReviewNote? captureChatReviewNote({
  required DiffResult result,
  required String id,
  required String path,
  required ChatReviewSide side,
  required int startLine,
  required int endLine,
  required String comment,
  int contextLines = 2,
}) {
  final start = startLine <= endLine ? startLine : endLine;
  final end = startLine <= endLine ? endLine : startLine;
  final lines = _rangeLines(result, side, start, end);
  if (lines.isEmpty || lines.any((line) => line == null)) return null;
  final before = <String>[];
  for (var i = 1; i <= contextLines; i++) {
    final text = _lineText(result, side, start - i);
    if (text == null) break;
    before.insert(0, text);
  }
  final after = <String>[];
  for (var i = 1; i <= contextLines; i++) {
    final text = _lineText(result, side, end + i);
    if (text == null) break;
    after.add(text);
  }
  return ChatReviewNote(
    id: id,
    path: path,
    side: side,
    startLine: start,
    endLine: end,
    lines: lines.cast<String>(),
    before: before,
    after: after,
    comment: comment,
  );
}

/// Re-checks [note] against a freshly parsed diff. Any mismatch rejects it.
ChatReviewCheck checkChatReviewNote(ChatReviewNote note, DiffResult result) {
  final lines = _rangeLines(result, note.side, note.startLine, note.endLine);
  if (lines.length != note.lines.length || lines.any((line) => line == null)) {
    return ChatReviewCheck(note: note, status: ChatReviewNoteStatus.removed);
  }
  for (var i = 0; i < lines.length; i++) {
    if (lines[i] != note.lines[i]) {
      return ChatReviewCheck(note: note, status: ChatReviewNoteStatus.changed);
    }
  }
  // Context is a soft signal: only reject when the line exists and differs, so
  // a narrower `-U` context never invalidates an otherwise intact anchor.
  for (var i = 0; i < note.before.length; i++) {
    final lineNo = note.startLine - note.before.length + i;
    final text = _lineText(result, note.side, lineNo);
    if (text != null && text != note.before[i]) {
      return ChatReviewCheck(note: note, status: ChatReviewNoteStatus.changed);
    }
  }
  for (var i = 0; i < note.after.length; i++) {
    final text = _lineText(result, note.side, note.endLine + 1 + i);
    if (text != null && text != note.after[i]) {
      return ChatReviewCheck(note: note, status: ChatReviewNoteStatus.changed);
    }
  }
  return ChatReviewCheck(note: note, status: ChatReviewNoteStatus.valid);
}

/// Validates [notes] against [diffText]; returns one check per note in order.
List<ChatReviewCheck> revalidateChatReviewNotes(
  List<ChatReviewNote> notes,
  String diffText,
) {
  final result = parseUnifiedDiffToResult(diffText);
  return [for (final note in notes) checkChatReviewNote(note, result)];
}

/// Merges valid notes into one editable draft text, grouped by path.
///
/// Returns an empty string when no note is valid.
String buildChatReviewDraft(List<ChatReviewNote> notes) {
  final valid = [
    for (final note in notes)
      if (note.comment.trim().isNotEmpty) note,
  ];
  if (valid.isEmpty) return '';
  final order = <String>[];
  final byPath = <String, List<ChatReviewNote>>{};
  for (final note in valid) {
    if (!byPath.containsKey(note.path)) {
      order.add(note.path);
      byPath[note.path] = [];
    }
    byPath[note.path]!.add(note);
  }
  final buffer = StringBuffer();
  for (final path in order) {
    buffer.writeln('### $path');
    final pathNotes = byPath[path]!
      ..sort((a, b) {
        final byLine = a.startLine.compareTo(b.startLine);
        return byLine != 0 ? byLine : a.endLine.compareTo(b.endLine);
      });
    for (final note in pathNotes) {
      buffer.writeln(note.toPromptBlock());
    }
    buffer.writeln();
  }
  return buffer.toString().trimRight();
}

/// Diff text fingerprint: a stable, cheap digest of the raw unified diff.
String chatReviewDiffDigest(String diffText) {
  var hash = 2166136261;
  for (final code in utf8.encode(diffText.replaceAll('\r\n', '\n'))) {
    hash ^= code;
    hash = (hash * 16777619) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// Per-workspace, per-path review note storage with stale rejection.
///
/// Scoped to one [workspaceId] so drafts never leak between workspaces. Notes
/// are only loaded/validated when a path's review UI asks for them.
class ChatReviewNoteStore {
  ChatReviewNoteStore({required this.workspaceId});

  final String workspaceId;
  final _notes = <String, List<ChatReviewNote>>{};
  final _rejected = <String, List<ChatReviewCheck>>{};
  final _listeners = <void Function()>[];
  int _seq = 0;

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  /// Creates an id that is unique within this store.
  String nextId() => 'rv-${workspaceId.hashCode}-${_seq++}';

  List<ChatReviewNote> notesFor(String path) =>
      List.unmodifiable(_notes[path] ?? const <ChatReviewNote>[]);

  List<ChatReviewCheck> rejectedFor(String path) =>
      List.unmodifiable(_rejected[path] ?? const <ChatReviewCheck>[]);

  int get totalCount {
    var count = 0;
    for (final notes in _notes.values) {
      count += notes.length;
    }
    return count;
  }

  void add(ChatReviewNote note) {
    final list = _notes.putIfAbsent(note.path, () => []);
    final index = list.indexWhere((existing) => existing.id == note.id);
    if (index >= 0) {
      list[index] = note;
    } else {
      list.add(note);
    }
    _notify();
  }

  void remove(String path, String id) {
    final list = _notes[path];
    if (list == null) return;
    list.removeWhere((note) => note.id == id);
    if (list.isEmpty) _notes.remove(path);
    final rejected = _rejected[path];
    rejected?.removeWhere((check) => check.note.id == id);
    if (rejected != null && rejected.isEmpty) _rejected.remove(path);
    _notify();
  }

  /// Drops every note and rejected anchor for [path] (e.g. file reverted).
  void clearPath(String path) {
    final removed = _notes.remove(path);
    final rejected = _rejected.remove(path);
    if (removed != null || rejected != null) _notify();
  }

  void clearAll() {
    if (_notes.isEmpty && _rejected.isEmpty) return;
    _notes.clear();
    _rejected.clear();
    _notify();
  }

  /// Re-checks every note of [path] against a freshly parsed [result].
  ///
  /// Invalid anchors are moved out of the draft into [rejectedFor] rather than
  /// being rebased onto unrelated code. Returns the surviving notes.
  List<ChatReviewNote> revalidatePath(String path, DiffResult result) {
    final checks = [
      for (final note in notesFor(path)) checkChatReviewNote(note, result),
    ];
    final valid = <ChatReviewNote>[];
    final rejected = <ChatReviewCheck>[];
    for (final check in checks) {
      if (check.isValid) {
        valid.add(check.note);
      } else {
        rejected.add(check);
      }
    }
    if (valid.isEmpty) {
      _notes.remove(path);
    } else {
      _notes[path] = valid;
    }
    if (rejected.isEmpty) {
      _rejected.remove(path);
    } else {
      _rejected[path] = rejected;
    }
    _notify();
    return List.unmodifiable(valid);
  }

  /// Merged editable draft of the surviving notes for [path].
  String draftFor(String path) => buildChatReviewDraft(notesFor(path));
}

/// Workspace-scoped stores so notes never leak across workspaces.
class ChatReviewStores {
  ChatReviewStores._();

  static final _stores = <String, ChatReviewNoteStore>{};

  static ChatReviewNoteStore of(String workspaceId) => _stores.putIfAbsent(
    workspaceId,
    () => ChatReviewNoteStore(workspaceId: workspaceId),
  );

  /// Test hook: forget every cached store.
  static void reset() => _stores.clear();
}

/// Applies a review draft to one chat composer. Implemented by the registered
/// chat pane: it replaces/inserts [text] into that pane's composer without
/// sending it, so the user still edits/confirms.
typedef ChatReviewDraftSink = void Function(String text);

/// A registered destination for review drafts.
class ChatReviewTarget {
  const ChatReviewTarget({
    required this.workspaceId,
    required this.paneId,
    required this.label,
    required this.applyDraft,
    this.isCurrent = false,
  });

  final String workspaceId;

  /// Stable chat pane identity within [workspaceId].
  final String paneId;

  /// Label shown in the desktop target picker.
  final String label;

  /// True for the phone's active mirrored session.
  final bool isCurrent;

  final ChatReviewDraftSink applyDraft;
}

/// Outcome of a delivery attempt.
enum ChatReviewDeliveryStatus {
  ok,
  noTarget,
  unknownTarget,
  crossWorkspace,
  emptyDraft,
}

class ChatReviewDeliveryResult {
  const ChatReviewDeliveryResult(this.status, {this.target});

  final ChatReviewDeliveryStatus status;
  final ChatReviewTarget? target;

  bool get isOk => status == ChatReviewDeliveryStatus.ok;
}

/// Process-wide channel that lets diff review UIs hand a merged editable draft
/// to a chat pane.
///
/// Desktop callers pick one of [targetsFor] and pass its `paneId` to [deliver];
/// the phone calls [deliverToCurrentSession] and lands in the live session.
/// Every delivery checks the target's workspace, so a draft can never cross
/// into another workspace's chat.
class ChatReviewDrafts {
  ChatReviewDrafts();

  static final ChatReviewDrafts instance = ChatReviewDrafts();

  final _targets = <String, ChatReviewTarget>{};

  void register(ChatReviewTarget target) {
    _targets[target.paneId] = target;
  }

  void unregister(String paneId) => _targets.remove(paneId);

  /// Targets scoped to [workspaceId], current session first.
  List<ChatReviewTarget> targetsFor(String workspaceId) {
    final matches = _targets.values
        .where((target) => target.workspaceId == workspaceId)
        .toList();
    matches.sort((a, b) {
      if (a.isCurrent == b.isCurrent) return a.label.compareTo(b.label);
      return a.isCurrent ? -1 : 1;
    });
    return List.unmodifiable(matches);
  }

  /// Delivers [text] to [paneId] (or the workspace's only target when null).
  ChatReviewDeliveryResult deliver({
    required String workspaceId,
    required String text,
    String? paneId,
  }) {
    if (text.trim().isEmpty) {
      return const ChatReviewDeliveryResult(
        ChatReviewDeliveryStatus.emptyDraft,
      );
    }
    ChatReviewTarget? target;
    if (paneId != null) {
      target = _targets[paneId];
      if (target == null) {
        return const ChatReviewDeliveryResult(
          ChatReviewDeliveryStatus.unknownTarget,
        );
      }
      if (target.workspaceId != workspaceId) {
        return const ChatReviewDeliveryResult(
          ChatReviewDeliveryStatus.crossWorkspace,
        );
      }
    } else {
      final candidates = targetsFor(workspaceId);
      if (candidates.isEmpty) {
        return const ChatReviewDeliveryResult(
          ChatReviewDeliveryStatus.noTarget,
        );
      }
      target = candidates.first;
    }
    try {
      target.applyDraft(text);
    } on StateError {
      return const ChatReviewDeliveryResult(ChatReviewDeliveryStatus.noTarget);
    }
    return ChatReviewDeliveryResult(
      ChatReviewDeliveryStatus.ok,
      target: target,
    );
  }

  /// Phone path: returns the draft to the active mirrored session.
  ChatReviewDeliveryResult deliverToCurrentSession({
    required String workspaceId,
    required String text,
  }) {
    final current = targetsFor(workspaceId).where((t) => t.isCurrent);
    return deliver(
      workspaceId: workspaceId,
      text: text,
      paneId: current.isEmpty ? null : current.first.paneId,
    );
  }
}

List<String?> _rangeLines(
  DiffResult result,
  ChatReviewSide side,
  int start,
  int end,
) {
  final lines = <String?>[];
  for (var lineNo = start; lineNo <= end; lineNo++) {
    lines.add(_lineText(result, side, lineNo));
  }
  return lines;
}

/// Text of [lineNo] on [side], or null when the diff has no row for it.
String? _lineText(DiffResult result, ChatReviewSide side, int lineNo) {
  for (final row in result.rows) {
    final matches = side == ChatReviewSide.left
        ? row.leftLineNo == lineNo
        : row.rightLineNo == lineNo;
    if (!matches) continue;
    final text = side == ChatReviewSide.left ? row.leftText : row.rightText;
    if (text == null) return null;
    return text.endsWith('\r') ? text.substring(0, text.length - 1) : text;
  }
  return null;
}
