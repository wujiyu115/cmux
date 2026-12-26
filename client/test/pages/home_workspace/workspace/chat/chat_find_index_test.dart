import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/services/chat/chat_find_controller.dart';
import 'package:teampilot/services/chat/chat_find_index.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

ChatTranscriptRow _row(
  String id,
  ChatTranscriptRowKind kind,
  String text, {
  String toolName = '',
  String detail = '',
}) => ChatTranscriptRow(
  id: id,
  kind: kind,
  text: text,
  toolName: toolName,
  detail: detail,
);

/// Runs the controller's queued slices until the search settles.
Future<void> _settle(ChatFindController controller) async {
  for (var i = 0; i < 500 && controller.searching; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Lets every zero-duration slice queued right now run to completion.
Future<void> _drainEventLoop([int turns = 20]) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('ChatTranscriptFindIndex', () {
    test('matches only new or replaced rows', () {
      final index = ChatTranscriptFindIndex(rowsPerSlice: 10);
      index.track([
        _row('a', ChatTranscriptRowKind.user, 'alpha'),
        _row('b', ChatTranscriptRowKind.assistant, 'beta alpha'),
      ]);
      index.setQuery('alpha');
      expect(index.step(), isFalse);
      expect(index.hits.map((hit) => hit.rowId), ['a', 'b']);
      expect(index.debugMatchedRows, 2);

      // Same content in a fresh list: nothing is read again.
      index.update([
        _row('a', ChatTranscriptRowKind.user, 'alpha'),
        _row('b', ChatTranscriptRowKind.assistant, 'beta alpha'),
      ]);
      expect(index.step(), isFalse);
      expect(index.debugMatchedRows, 2);
      expect(index.hits.map((hit) => hit.rowId), ['a', 'b']);

      // A streaming append costs exactly one row.
      index.update([
        _row('a', ChatTranscriptRowKind.user, 'alpha'),
        _row('b', ChatTranscriptRowKind.assistant, 'beta alpha'),
        _row('c', ChatTranscriptRowKind.assistant, 'gamma alpha'),
      ]);
      expect(index.step(), isFalse);
      expect(index.debugMatchedRows, 3);
      expect(index.hits.map((hit) => hit.rowId), ['a', 'b', 'c']);
      expect(index.hits.last.rowIndex, 2);

      // A replaced tail row is re-read; the rows above it are not.
      index.update([
        _row('a', ChatTranscriptRowKind.user, 'alpha'),
        _row('b', ChatTranscriptRowKind.assistant, 'beta alpha'),
        _row('c', ChatTranscriptRowKind.assistant, 'gamma only'),
      ]);
      expect(index.step(), isFalse);
      expect(index.debugMatchedRows, 4);
      expect(index.hits.map((hit) => hit.rowId), ['a', 'b']);

      // A removed row takes its hits with it and renumbers the rest.
      index.update([
        _row('a', ChatTranscriptRowKind.user, 'alpha'),
        _row('c', ChatTranscriptRowKind.assistant, 'gamma only alpha'),
      ]);
      expect(index.step(), isFalse);
      expect(index.debugMatchedRows, 5);
      expect(index.hits.map((hit) => hit.rowId), ['a', 'c']);
      expect(index.hits.last.rowIndex, 1);
    });

    test('flags collapsed matches in thoughts and tool bodies only', () {
      final index = ChatTranscriptFindIndex();
      index.track([
        _row('t', ChatTranscriptRowKind.thought, 'thinking about needle'),
        _row(
          'h',
          ChatTranscriptRowKind.tool,
          'output without it',
          toolName: 'Bash',
          detail: 'grep needle .',
        ),
        _row(
          'b',
          ChatTranscriptRowKind.tool,
          'output needle line',
          toolName: 'Read',
          detail: 'x.txt',
        ),
        _row('n', ChatTranscriptRowKind.notice, 'needle in a notice'),
      ]);
      index.setQuery('needle');
      expect(index.step(), isFalse);
      expect(
        index.hits.map((hit) => '${hit.rowId}:${hit.collapsed}').toList(),
        ['t:true', 'h:false', 'b:true'],
      );
    });

    test('reports every occurrence and its offsets, ignoring case', () {
      final index = ChatTranscriptFindIndex();
      index.track([
        _row('a', ChatTranscriptRowKind.user, 'x needle y NEEDLE z'),
      ]);
      index.setQuery('Needle');
      expect(index.step(), isFalse);
      expect(index.hits.map((hit) => [hit.start, hit.end]).toList(), [
        [2, 8],
        [11, 17],
      ]);
    });

    test('matches in bounded slices and drops what a cancelled query found', () {
      final index = ChatTranscriptFindIndex(rowsPerSlice: 2);
      index.track([
        for (var i = 0; i < 6; i++)
          _row(
            'r$i',
            ChatTranscriptRowKind.assistant,
            i.isEven ? 'needle $i' : 'other $i',
          ),
      ]);
      index.setQuery('needle');
      expect(index.isSearching, isTrue);
      expect(index.pendingRows, 6);
      expect(index.step(), isTrue);
      expect(index.debugMatchedRows, 2);
      expect(index.hits.map((hit) => hit.rowId), ['r0']);

      // A new query throws away the partial result of the old one.
      index.setQuery('other');
      expect(index.hits, isEmpty);
      expect(index.step(), isTrue);
      expect(index.step(), isTrue);
      expect(index.step(), isFalse);
      expect(index.hits.map((hit) => hit.rowId), ['r1', 'r3', 'r5']);
      // 3 slices of 2 rows for the new query; the old one cost a single slice.
      expect(index.debugMatchedRows, 8);
    });

    test('an empty query scans nothing', () {
      final index = ChatTranscriptFindIndex();
      index.track([_row('a', ChatTranscriptRowKind.user, 'alpha')]);
      index.setQuery('');
      expect(index.step(), isFalse);
      expect(index.hits, isEmpty);
      expect(index.debugMatchedRows, 0);
    });

    test('keeps slices bounded while streaming a long transcript', () {
      const total = 2000;
      final index = ChatTranscriptFindIndex(rowsPerSlice: 250);
      index.track([
        for (var i = 0; i < total; i++)
          _row(
            'r$i',
            ChatTranscriptRowKind.assistant,
            i == total - 1 ? 'tail needle' : 'plain $i',
          ),
      ]);
      index.setQuery('needle');
      expect(index.pendingRows, total);

      // Each slice matches at most rowsPerSlice rows; nothing is matched twice.
      var slices = 0;
      var more = true;
      while (more) {
        more = index.step();
        slices++;
        expect(index.debugMatchedRows, lessThanOrEqualTo(slices * 250));
      }
      expect(slices, 8);
      expect(index.debugMatchedRows, total);
      expect(index.hits.single.rowId, 'r${total - 1}');
      expect(index.hits.single.rowIndex, total - 1);

      // A streamed tail row only costs that row, even on a long transcript.
      index.update([
        for (var i = 0; i < total; i++)
          _row(
            'r$i',
            ChatTranscriptRowKind.assistant,
            i == total - 1 ? 'tail needle' : 'plain $i',
          ),
        _row('r$total', ChatTranscriptRowKind.assistant, 'appended needle'),
      ]);
      expect(index.pendingRows, 1);
      expect(index.step(), isFalse);
      expect(index.debugMatchedRows, total + 1);
      expect(index.hits.map((hit) => hit.rowId), ['r${total - 1}', 'r$total']);

      // Editing the tail row is one row as well, and drops its old hits first.
      index.update([
        for (var i = 0; i < total; i++)
          _row(
            'r$i',
            ChatTranscriptRowKind.assistant,
            i == total - 1 ? 'tail needle' : 'plain $i',
          ),
        _row('r$total', ChatTranscriptRowKind.assistant, 'edited tail'),
      ]);
      expect(index.pendingRows, 1);
      expect(index.step(), isFalse);
      expect(index.debugMatchedRows, total + 2);
      expect(index.hits.map((hit) => hit.rowId), ['r${total - 1}']);
    });
  });

  group('ChatFindController', () {
    test('searches in yielding slices and selects the first hit', () async {
      final controller = ChatFindController(rowsPerSlice: 1);
      addTearDown(controller.dispose);
      controller.updateRows([
        for (var i = 0; i < 5; i++)
          _row(
            'r$i',
            ChatTranscriptRowKind.assistant,
            i == 3 ? 'a needle here' : 'plain $i',
          ),
      ]);
      controller.setQuery('needle');
      // One row per slice: the keystroke itself does bounded work only.
      expect(controller.debugMatchedRows, 1);
      expect(controller.searching, isTrue);
      expect(controller.hits, isEmpty);

      await _settle(controller);
      expect(controller.searching, isFalse);
      expect(controller.debugMatchedRows, 5);
      expect(controller.hits.single.rowId, 'r3');
      expect(controller.selectedIndex, 0);
      expect(controller.selected?.rowId, 'r3');
      expect(controller.revealSerial, 1);
    });

    test('a new query or clear cancels the slices still queued', () async {
      final controller = ChatFindController(rowsPerSlice: 1);
      addTearDown(controller.dispose);
      controller.updateRows([
        for (var i = 0; i < 30; i++)
          _row(
            'r$i',
            ChatTranscriptRowKind.assistant,
            i == 29 ? 'needle' : 'other $i',
          ),
      ]);

      controller.setQuery('needle');
      expect(controller.searching, isTrue);
      controller.setQuery('absent');
      await _settle(controller);
      // Nothing the cancelled 'needle' query queued survived.
      expect(controller.hits, isEmpty);
      expect(controller.selectedIndex, -1);
      expect(controller.searching, isFalse);

      controller.setQuery('needle');
      expect(controller.searching, isTrue);
      controller.clear();
      expect(controller.searching, isFalse);
      expect(controller.hits, isEmpty);
      final matched = controller.debugMatchedRows;
      await _drainEventLoop();
      expect(controller.debugMatchedRows, matched);
    });

    test('steps through hits, wraps around and asks for a reveal', () async {
      final controller = ChatFindController();
      addTearDown(controller.dispose);
      controller.updateRows([
        _row('a', ChatTranscriptRowKind.assistant, 'needle one needle two'),
        _row('b', ChatTranscriptRowKind.user, 'needle three'),
      ]);
      controller.setQuery('needle');
      await _settle(controller);
      expect(controller.hits.length, 3);
      expect(controller.selectedIndex, 0);
      final firstSerial = controller.revealSerial;

      controller.selectNext();
      expect(controller.selectedIndex, 1);
      expect(controller.revealSerial, firstSerial + 1);
      expect(controller.selected?.rowId, 'a');

      controller.selectNext();
      controller.selectNext();
      expect(controller.selectedIndex, 0);
      expect(controller.selected?.rowId, 'a');

      controller.selectPrevious();
      expect(controller.selectedIndex, 2);
      expect(controller.selected?.rowId, 'b');
      expect(controller.selected?.collapsed, isFalse);
    });

    test(
      'a tail edit during a queued search keeps the index current',
      () async {
        final controller = ChatFindController(rowsPerSlice: 2);
        addTearDown(controller.dispose);
        final rows = [
          for (var i = 0; i < 6; i++)
            _row('r$i', ChatTranscriptRowKind.assistant, 'plain $i'),
        ];
        controller.updateRows(rows);
        controller.setQuery('needle');
        expect(controller.searching, isTrue);
        expect(controller.hits, isEmpty);

        // The streamed tail row turns into a match while slices are still due.
        controller.updateRows([
          ...rows.sublist(0, 5),
          _row('r5', ChatTranscriptRowKind.assistant, 'tail needle'),
        ]);
        await _settle(controller);
        expect(controller.searching, isFalse);
        expect(controller.debugMatchedRows, 6);
        expect(controller.hits.single.rowId, 'r5');
        expect(controller.hits.single.rowIndex, 5);
        expect(controller.selected?.rowId, 'r5');

        // A new row appended after the search settled is matched on its own.
        final matched = controller.debugMatchedRows;
        controller.updateRows([
          ...rows.sublist(0, 5),
          _row('r5', ChatTranscriptRowKind.assistant, 'tail needle'),
          _row('r6', ChatTranscriptRowKind.assistant, 'one more needle'),
        ]);
        expect(controller.debugMatchedRows, matched + 1);
        expect(controller.hits.map((hit) => hit.rowId), ['r5', 'r6']);
        expect(controller.selected?.rowId, 'r5');
      },
    );

    test('an unchanged transcript is neither matched nor announced', () async {
      final controller = ChatFindController();
      addTearDown(controller.dispose);
      controller.updateRows([
        _row('a', ChatTranscriptRowKind.assistant, 'needle'),
        _row('b', ChatTranscriptRowKind.assistant, 'plain'),
      ]);
      controller.setQuery('needle');
      expect(controller.debugMatchedRows, 2);
      expect(controller.hits.length, 1);

      var notifications = 0;
      controller.addListener(() => notifications++);
      controller.updateRows([
        _row('a', ChatTranscriptRowKind.assistant, 'needle'),
        _row('b', ChatTranscriptRowKind.assistant, 'plain'),
      ]);
      expect(controller.debugMatchedRows, 2);
      expect(notifications, 0);

      // A streamed tail row is the only row read.
      controller.updateRows([
        _row('a', ChatTranscriptRowKind.assistant, 'needle'),
        _row('b', ChatTranscriptRowKind.assistant, 'plain'),
        _row('c', ChatTranscriptRowKind.assistant, 'needle too'),
      ]);
      expect(controller.debugMatchedRows, 3);
      expect(controller.hits.map((hit) => hit.rowId), ['a', 'c']);
      expect(notifications, 1);
      expect(controller.selected?.rowId, 'a');
    });
  });
}
