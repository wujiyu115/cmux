import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_find_bar.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

Widget _host(ValueListenable<ChatTranscriptSnapshot> transcript) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: ChatTranscriptPane(
      transcript: transcript,
      canSend: true,
      onSend: (_) {},
    ),
  ),
);

ChatTranscriptRow _row(String id, ChatTranscriptRowKind kind, String text) =>
    ChatTranscriptRow(id: id, kind: kind, text: text);

ChatTranscriptSnapshot _snapshot(List<ChatTranscriptRow> rows) =>
    ChatTranscriptSnapshot(rows: rows, family: 'claude', sessionId: 's1');

/// Lets a reveal finish its per-frame scroll steps.
Future<void> _pumpFrames(WidgetTester tester, [int frames = 30]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Finder get _findField => find.descendant(
  of: find.byType(ChatFindBar),
  matching: find.byType(TextField),
);

TextField _composer(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).last);

Future<void> _pressCtrlF(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

void main() {
  testWidgets(
    'the search button opens the bar, expands a match, keeps the draft',
    (tester) async {
      final transcript = ValueNotifier(
        _snapshot([
          _row('u1', ChatTranscriptRowKind.user, 'first prompt'),
          _row('t1', ChatTranscriptRowKind.thought, 'hidden needle reasoning'),
          _row('a1', ChatTranscriptRowKind.assistant, 'answer'),
        ]),
      );
      addTearDown(transcript.dispose);
      await tester.pumpWidget(_host(transcript));
      await tester.enterText(find.byType(TextField).last, 'draft stays');
      await tester.pump();
      expect(find.byType(ChatFindBar), findsNothing);
      expect(find.text('hidden needle reasoning'), findsNothing);

      await tester.tap(find.byIcon(Icons.search));
      await tester.pump();
      expect(find.byType(ChatFindBar), findsOneWidget);
      expect(find.text('0/0'), findsOneWidget);

      await tester.enterText(_findField, 'needle');
      await _pumpFrames(tester);
      expect(find.text('1/1'), findsOneWidget);
      // The collapsed thought was expanded to show the selected hit.
      expect(find.text('hidden needle reasoning'), findsOneWidget);
      // Opening the bar and searching left the composer draft alone.
      expect(_composer(tester).controller!.text, 'draft stays');

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.byType(ChatFindBar), findsNothing);
      expect(_composer(tester).controller!.text, 'draft stays');
    },
  );

  testWidgets('Ctrl+F steps between hits and moves a long list to each one', (
    tester,
  ) async {
    final rows = <ChatTranscriptRow>[
      for (var i = 0; i < 120; i++)
        _row(
          'r$i',
          i.isEven
              ? ChatTranscriptRowKind.user
              : ChatTranscriptRowKind.assistant,
          i == 4 || i == 110
              ? 'row $i needle target'
              : 'row $i ${'filler ' * (1 + i % 5)}',
        ),
    ];
    final transcript = ValueNotifier(_snapshot(rows));
    addTearDown(transcript.dispose);
    await tester.pumpWidget(_host(transcript));
    await _pumpFrames(tester, 10);

    // Focus the pane (the composer is part of it) and press Ctrl+F.
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    await _pressCtrlF(tester);
    expect(find.byType(ChatFindBar), findsOneWidget);

    await tester.enterText(_findField, 'needle target');
    await _pumpFrames(tester, 60);
    expect(find.text('1/2'), findsOneWidget);
    // The first hit is near the top of a list that opened at the bottom: the
    // list really scrolled to the row instead of only counting the hit.
    expect(find.text('row 4 needle target'), findsOneWidget);
    expect(find.text('row 110 needle target'), findsNothing);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await _pumpFrames(tester, 60);
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('row 110 needle target'), findsOneWidget);
    expect(find.text('row 4 needle target'), findsNothing);

    // Stepping back returns to the earlier hit.
    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await _pumpFrames(tester, 60);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('row 4 needle target'), findsOneWidget);
  });

  testWidgets('a new query drops the previous hits and reports no match', (
    tester,
  ) async {
    final transcript = ValueNotifier(
      _snapshot([
        _row('a', ChatTranscriptRowKind.user, 'alpha bravo'),
        _row('b', ChatTranscriptRowKind.user, 'bravo charlie'),
      ]),
    );
    addTearDown(transcript.dispose);
    await tester.pumpWidget(_host(transcript));
    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();

    await tester.enterText(_findField, 'bravo');
    await _pumpFrames(tester, 10);
    expect(find.text('1/2'), findsOneWidget);

    await tester.enterText(_findField, 'absent');
    await _pumpFrames(tester, 10);
    expect(find.text('0/0'), findsOneWidget);
    expect(find.text('1/2'), findsNothing);

    // Escape closes the bar without touching the transcript.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byType(ChatFindBar), findsNothing);
  });

  testWidgets('opening and closing the bar keeps the scroll offset', (
    tester,
  ) async {
    final rows = <ChatTranscriptRow>[
      for (var i = 0; i < 80; i++)
        _row('r$i', ChatTranscriptRowKind.user, 'row $i ${'filler ' * 3}'),
    ];
    final transcript = ValueNotifier(_snapshot(rows));
    addTearDown(transcript.dispose);
    await tester.pumpWidget(_host(transcript));
    await _pumpFrames(tester, 10);
    await tester.enterText(find.byType(TextField).last, 'keep me');
    await tester.pump();

    final position = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    position.jumpTo(140);
    await tester.pump();
    expect(position.pixels, 140);

    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
    await tester.enterText(_findField, 'nothing here');
    await _pumpFrames(tester, 10);
    expect(find.text('0/0'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(find.byType(ChatFindBar), findsNothing);
    expect(position.pixels, closeTo(140, 1));
    expect(_composer(tester).controller!.text, 'keep me');
  });

  testWidgets('the find bar fits a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(240, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final transcript = ValueNotifier(
      _snapshot([
        _row('a', ChatTranscriptRowKind.user, 'a narrow prompt'),
        _row('b', ChatTranscriptRowKind.assistant, 'a narrow answer'),
      ]),
    );
    addTearDown(transcript.dispose);
    await tester.pumpWidget(_host(transcript));
    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
    expect(find.byType(ChatFindBar), findsOneWidget);
    await tester.enterText(_findField, 'narrow');
    await _pumpFrames(tester, 10);
    expect(find.text('1/2'), findsOneWidget);
    // Nothing overflowed the 240px-wide layout.
    expect(tester.takeException(), isNull);
  });
}
