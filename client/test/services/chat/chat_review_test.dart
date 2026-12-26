import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_review.dart';
import 'package:teampilot/services/diff/unified_diff_parser.dart';

const _diffV1 = '''diff --git a/lib/a.dart b/lib/a.dart
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -1,5 +1,6 @@
 line1
 line2
-oldLine3
+newLine3
+addedLine4
 line5
 line6
''';

const _diffV2 = '''diff --git a/lib/a.dart b/lib/a.dart
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -1,5 +1,6 @@
 line1
 line2
-oldLine3
+rewrittenLine3
+addedLine4
 line5
 line6
''';

const _diffTiny = '''diff --git a/lib/a.dart b/lib/a.dart
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -1 +1 @@
-only
+only2
''';

const _diffOtherFile = '''diff --git a/lib/b.dart b/lib/b.dart
--- a/lib/b.dart
+++ b/lib/b.dart
@@ -1,3 +1,4 @@
 alpha
+beta
 gamma
 delta
''';

void main() {
  group('captureChatReviewNote', () {
    test('captures a single right-side line with context', () {
      final result = parseUnifiedDiffToResult(_diffV1);
      final note = captureChatReviewNote(
        result: result,
        id: 'n1',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 3,
        endLine: 3,
        comment: 'rename this',
      );
      expect(note, isNotNull);
      expect(note!.lines, ['newLine3']);
      expect(note.before, ['line1', 'line2']);
      expect(note.after, ['addedLine4', 'line5']);
    });

    test('captures a multi-line range on the left side', () {
      final result = parseUnifiedDiffToResult(_diffV1);
      final note = captureChatReviewNote(
        result: result,
        id: 'n2',
        path: 'lib/a.dart',
        side: ChatReviewSide.left,
        startLine: 1,
        endLine: 3,
        comment: 'whole block',
      );
      expect(note, isNotNull);
      expect(note!.lines, ['line1', 'line2', 'oldLine3']);
      expect(note.startLine, 1);
      expect(note.endLine, 3);
      expect(note.lineCount, 3);
    });

    test('normalises a reversed range and rejects missing lines', () {
      final result = parseUnifiedDiffToResult(_diffV1);
      final note = captureChatReviewNote(
        result: result,
        id: 'n3',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 4,
        endLine: 2,
        comment: 'x',
        contextLines: 1,
      );
      expect(note!.startLine, 2);
      expect(note.endLine, 4);
      final missing = captureChatReviewNote(
        result: result,
        id: 'n4',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 90,
        endLine: 91,
        comment: 'x',
      );
      expect(missing, isNull);
    });
  });

  group('stale rejection', () {
    test('keeps notes whose anchor survived a diff change', () {
      final result = parseUnifiedDiffToResult(_diffV2);
      final note = captureChatReviewNote(
        result: parseUnifiedDiffToResult(_diffV1),
        id: 'n1',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 2,
        endLine: 2,
        comment: 'touch line2',
        contextLines: 0,
      )!;
      final check = checkChatReviewNote(note, result);
      expect(check.isValid, isTrue);
    });

    test('rejects a note whose anchored line was rewritten', () {
      final note = captureChatReviewNote(
        result: parseUnifiedDiffToResult(_diffV1),
        id: 'n1',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 3,
        endLine: 3,
        comment: 'rename',
      )!;
      final check = checkChatReviewNote(
        note,
        parseUnifiedDiffToResult(_diffV2),
      );
      expect(check.status, ChatReviewNoteStatus.changed);
      expect(check.isValid, isFalse);
    });

    test('rejects a note whose anchored lines disappeared', () {
      final note = captureChatReviewNote(
        result: parseUnifiedDiffToResult(_diffV1),
        id: 'n1',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 3,
        endLine: 3,
        comment: 'rename',
      )!;
      final check = checkChatReviewNote(
        note,
        parseUnifiedDiffToResult(_diffTiny),
      );
      expect(check.status, ChatReviewNoteStatus.removed);
    });

    test('revalidates a whole list and filters invalid notes', () {
      final v1 = parseUnifiedDiffToResult(_diffV1);
      final keep = captureChatReviewNote(
        result: v1,
        id: 'keep',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 2,
        endLine: 2,
        comment: 'still valid',
        contextLines: 0,
      )!;
      final stale = captureChatReviewNote(
        result: v1,
        id: 'stale',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 3,
        endLine: 3,
        comment: 'now stale',
      )!;
      final checks = revalidateChatReviewNotes([keep, stale], _diffV2);
      expect(checks.map((c) => c.isValid), [true, false]);
      expect(checks.last.status, ChatReviewNoteStatus.changed);
    });
  });

  group('buildChatReviewDraft', () {
    test('merges notes grouped by path and sorted by line', () {
      final result = parseUnifiedDiffToResult(_diffV1);
      final other = parseUnifiedDiffToResult(_diffOtherFile);
      final late = captureChatReviewNote(
        result: result,
        id: 'n2',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 4,
        endLine: 4,
        comment: 'drop this',
      )!;
      final early = captureChatReviewNote(
        result: result,
        id: 'n1',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 3,
        endLine: 3,
        comment: 'rename this',
      )!;
      final bNote = captureChatReviewNote(
        result: other,
        id: 'n3',
        path: 'lib/b.dart',
        side: ChatReviewSide.right,
        startLine: 2,
        endLine: 2,
        comment: 'typo',
      )!;
      final draft = buildChatReviewDraft([late, bNote, early]);
      expect(
        draft.indexOf('### lib/a.dart'),
        lessThan(draft.indexOf('### lib/b.dart')),
      );
      expect(draft.indexOf('right:3-3'), lessThan(draft.indexOf('right:4-4')));
      expect(draft, contains('> 3 | newLine3'));
      expect(draft, contains('  2 | line2'));
      expect(draft, contains('comment: rename this'));
      expect(draft, contains('comment: typo'));
    });

    test('drops empty comments and returns empty without notes', () {
      final result = parseUnifiedDiffToResult(_diffV1);
      final blank = captureChatReviewNote(
        result: result,
        id: 'n1',
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 3,
        endLine: 3,
        comment: '   ',
      )!;
      expect(buildChatReviewDraft([blank]), '');
      expect(buildChatReviewDraft(const []), '');
    });
  });

  group('ChatReviewNoteStore', () {
    test('rejects stale anchors and keeps them out of the draft', () {
      final store = ChatReviewNoteStore(workspaceId: 'ws-1');
      final v1 = parseUnifiedDiffToResult(_diffV1);
      final valid = captureChatReviewNote(
        result: v1,
        id: store.nextId(),
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 2,
        endLine: 2,
        comment: 'keep',
        contextLines: 0,
      )!;
      final stale = captureChatReviewNote(
        result: v1,
        id: store.nextId(),
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 3,
        endLine: 3,
        comment: 'stale',
      )!;
      store.add(valid);
      store.add(stale);
      expect(store.notesFor('lib/a.dart'), hasLength(2));

      final survivors = store.revalidatePath(
        'lib/a.dart',
        parseUnifiedDiffToResult(_diffV2),
      );
      expect(survivors.map((n) => n.comment), ['keep']);
      expect(store.rejectedFor('lib/a.dart'), hasLength(1));
      expect(store.draftFor('lib/a.dart'), isNot(contains('stale')));
      expect(store.draftFor('lib/a.dart'), contains('keep'));
    });

    test('keeps workspaces apart', () {
      final first = ChatReviewStores.of('ws-a');
      final second = ChatReviewStores.of('ws-b');
      expect(identical(first, second), isFalse);
      final note = captureChatReviewNote(
        result: parseUnifiedDiffToResult(_diffV1),
        id: first.nextId(),
        path: 'lib/a.dart',
        side: ChatReviewSide.right,
        startLine: 2,
        endLine: 2,
        comment: 'only in a',
      )!;
      first.add(note);
      expect(first.notesFor('lib/a.dart'), hasLength(1));
      expect(second.notesFor('lib/a.dart'), isEmpty);
      expect(second.draftFor('lib/a.dart'), '');
      ChatReviewStores.reset();
    });
  });

  group('ChatReviewDrafts channel', () {
    late ChatReviewDrafts channel;
    late List<String> desktopInbox;
    late List<String> otherWorkspaceInbox;
    late List<String> phoneInbox;

    setUp(() {
      channel = ChatReviewDrafts();
      desktopInbox = [];
      otherWorkspaceInbox = [];
      phoneInbox = [];
      channel.register(
        ChatReviewTarget(
          workspaceId: 'ws-1',
          paneId: 'pane-a',
          label: 'A',
          applyDraft: desktopInbox.add,
        ),
      );
      channel.register(
        ChatReviewTarget(
          workspaceId: 'ws-1',
          paneId: 'pane-b',
          label: 'B',
          applyDraft: (text) => desktopInbox.add('B:$text'),
        ),
      );
      channel.register(
        ChatReviewTarget(
          workspaceId: 'ws-1',
          paneId: 'phone-current',
          label: 'current',
          isCurrent: true,
          applyDraft: phoneInbox.add,
        ),
      );
      channel.register(
        ChatReviewTarget(
          workspaceId: 'ws-2',
          paneId: 'pane-other',
          label: 'Other',
          applyDraft: otherWorkspaceInbox.add,
        ),
      );
    });

    test('lists targets for the workspace, current first', () {
      final targets = channel.targetsFor('ws-1');
      expect(targets.map((t) => t.paneId), [
        'phone-current',
        'pane-a',
        'pane-b',
      ]);
      expect(channel.targetsFor('ws-3'), isEmpty);
    });

    test('delivers to the chosen desktop pane', () {
      final result = channel.deliver(
        workspaceId: 'ws-1',
        text: 'draft',
        paneId: 'pane-a',
      );
      expect(result.isOk, isTrue);
      expect(desktopInbox, ['draft']);
      expect(otherWorkspaceInbox, isEmpty);
    });

    test('refuses a target from another workspace', () {
      final result = channel.deliver(
        workspaceId: 'ws-1',
        text: 'draft',
        paneId: 'pane-other',
      );
      expect(result.status, ChatReviewDeliveryStatus.crossWorkspace);
      expect(otherWorkspaceInbox, isEmpty);
    });

    test('refuses unknown targets and empty drafts', () {
      expect(
        channel.deliver(workspaceId: 'ws-1', text: 'x', paneId: 'nope').status,
        ChatReviewDeliveryStatus.unknownTarget,
      );
      expect(
        channel
            .deliver(workspaceId: 'ws-1', text: '   ', paneId: 'pane-a')
            .status,
        ChatReviewDeliveryStatus.emptyDraft,
      );
      expect(
        channel.deliver(workspaceId: 'ws-9', text: 'x').status,
        ChatReviewDeliveryStatus.noTarget,
      );
    });

    test('phone delivery lands in the current session of that workspace', () {
      final result = channel.deliverToCurrentSession(
        workspaceId: 'ws-1',
        text: 'phone draft',
      );
      expect(result.isOk, isTrue);
      expect(phoneInbox, ['phone draft']);
      expect(desktopInbox, isEmpty);
    });

    test('unregister removes the pane from the picker', () {
      channel.unregister('pane-b');
      expect(channel.targetsFor('ws-1').map((t) => t.paneId), [
        'phone-current',
        'pane-a',
      ]);
    });
  });

  test('note json round-trips', () {
    final note = captureChatReviewNote(
      result: parseUnifiedDiffToResult(_diffV1),
      id: 'n1',
      path: 'lib/a.dart',
      side: ChatReviewSide.left,
      startLine: 3,
      endLine: 3,
      comment: 'left note',
    )!;
    final restored = ChatReviewNote.fromJson(note.toJson());
    expect(restored.lines, note.lines);
    expect(restored.side, ChatReviewSide.left);
    expect(restored.comment, 'left note');
    expect(restored.before, note.before);
  });
}
