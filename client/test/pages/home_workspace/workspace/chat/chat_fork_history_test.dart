import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_fork_history_sheet.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/pi_branch.dart';

ChatTranscriptSnapshot _snapshot() => const ChatTranscriptSnapshot(
  family: 'pi',
  sessionId: 's1',
  busy: false,
  rows: [
    ChatTranscriptRow(
      id: 'a',
      kind: ChatTranscriptRowKind.assistant,
      text: 'working on it',
    ),
  ],
  controls: ChatControls(ready: true),
);

final _messages = <PiForkMessage>[
  PiForkMessage(entryId: 'e1', text: 'first question'),
  PiForkMessage(entryId: 'e2', text: 'second question about the parser'),
];

Widget _host(
  ValueListenable<ChatTranscriptSnapshot> transcript, {
  required Future<List<PiForkMessage>?> Function() listForkMessages,
  required Future<bool> Function(String entryId) forkFrom,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: ChatTranscriptPane(
      transcript: transcript,
      canSend: true,
      onAction: (action, value, id) => true,
      listForkMessages: listForkMessages,
      forkFrom: forkFrom,
    ),
  ),
);

Finder get _historyButton => find.byKey(chatForkHistoryButtonKey);

bool _historyEnabled(WidgetTester tester) =>
    tester.widget<TpIconButton>(_historyButton).enabled;

void main() {
  testWidgets('the history button needs both fork callbacks', (tester) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: ChatTranscriptPane(
            transcript: transcript,
            canSend: true,
            onAction: (action, value, id) => true,
          ),
        ),
      ),
    );
    expect(_historyButton, findsNothing);
  });

  testWidgets('the picker lists the messages and branches from the pick', (
    tester,
  ) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    final listed = Completer<List<PiForkMessage>?>();
    final forked = <String>[];
    var listCalls = 0;
    await tester.pumpWidget(
      _host(
        transcript,
        listForkMessages: () {
          listCalls++;
          return listed.future;
        },
        forkFrom: (entryId) async {
          forked.add(entryId);
          return true;
        },
      ),
    );
    expect(_historyButton, findsOneWidget);
    await tester.tap(_historyButton);
    await tester.pump();
    // Loading state goes up before the list resolves.
    expect(listCalls, 1);
    expect(_historyEnabled(tester), isFalse);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    listed.complete(_messages);
    await tester.pumpAndSettle();
    expect(find.text('Choose a message to branch from'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('second question about the parser'), findsOneWidget);

    await tester.tap(find.byKey(chatForkHistoryItemKey('e2')));
    await tester.pump();
    await tester.tap(find.byKey(chatForkHistoryConfirmKey));
    await tester.pumpAndSettle();
    expect(forked, ['e2']);
    expect(find.text('Choose a message to branch from'), findsNothing);
    expect(_historyEnabled(tester), isTrue);
  });

  testWidgets('cancelling the picker never forks', (tester) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    final forked = <String>[];
    await tester.pumpWidget(
      _host(
        transcript,
        listForkMessages: () async => _messages,
        forkFrom: (entryId) async {
          forked.add(entryId);
          return true;
        },
      ),
    );
    await tester.tap(_historyButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(chatForkHistoryItemKey('e1')));
    await tester.pump();
    await tester.tap(find.byKey(chatForkHistoryCancelKey));
    await tester.pumpAndSettle();
    expect(forked, isEmpty);
    expect(find.text('Choose a message to branch from'), findsNothing);
    expect(_historyEnabled(tester), isTrue);
  });

  testWidgets('an empty history says so and cannot be confirmed', (
    tester,
  ) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    final forked = <String>[];
    await tester.pumpWidget(
      _host(
        transcript,
        listForkMessages: () async => const <PiForkMessage>[],
        forkFrom: (entryId) async {
          forked.add(entryId);
          return true;
        },
      ),
    );
    await tester.tap(_historyButton);
    await tester.pumpAndSettle();
    expect(find.text('No user messages to branch from yet.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(chatForkHistoryConfirmKey))
          .enabled,
      isFalse,
    );
    await tester.tap(find.byKey(chatForkHistoryCancelKey));
    await tester.pumpAndSettle();
    expect(forked, isEmpty);
  });

  testWidgets('a failed history load says so instead of failing silently', (
    tester,
  ) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(
        transcript,
        listForkMessages: () async => null,
        forkFrom: (entryId) async => true,
      ),
    );
    await tester.tap(_historyButton);
    await tester.pumpAndSettle();
    expect(find.text('Could not load the message history.'), findsOneWidget);
    await tester.tap(find.byKey(chatForkHistoryCancelKey));
    await tester.pumpAndSettle();

    // A throwing loader lands in the same failed state, and the button works
    // again afterwards.
    await tester.pumpWidget(
      _host(
        transcript,
        listForkMessages: () async => throw StateError('closed'),
        forkFrom: (entryId) async => true,
      ),
    );
    await tester.tap(_historyButton);
    await tester.pumpAndSettle();
    expect(find.text('Could not load the message history.'), findsOneWidget);
    await tester.tap(find.byKey(chatForkHistoryCancelKey));
    await tester.pumpAndSettle();
    expect(_historyEnabled(tester), isTrue);
  });

  testWidgets('a second tap cannot list or fork twice', (tester) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    final listed = Completer<List<PiForkMessage>?>();
    final gate = Completer<bool>();
    var listCalls = 0;
    final forked = <String>[];
    await tester.pumpWidget(
      _host(
        transcript,
        listForkMessages: () {
          listCalls++;
          return listed.future;
        },
        forkFrom: (entryId) {
          forked.add(entryId);
          return gate.future;
        },
      ),
    );
    await tester.tap(_historyButton);
    await tester.pump();
    await tester.tap(_historyButton);
    await tester.pump();
    expect(listCalls, 1);

    listed.complete(_messages);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(chatForkHistoryItemKey('e1')));
    await tester.pump();
    await tester.tap(find.byKey(chatForkHistoryConfirmKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(forked, ['e1']);
    expect(_historyEnabled(tester), isFalse);
    await tester.tap(_historyButton, warnIfMissed: false);
    await tester.pump();
    expect(forked, ['e1']);
    expect(listCalls, 1);

    gate.complete(false);
    await tester.pumpAndSettle();
    expect(_historyEnabled(tester), isTrue);
    // A rejected branch stays recoverable.
    await tester.tap(_historyButton);
    await tester.pumpAndSettle();
    expect(find.text('Choose a message to branch from'), findsOneWidget);
  });

  testWidgets('switching transcript ignores the old history response', (
    tester,
  ) async {
    final first = ValueNotifier(_snapshot());
    final second = ValueNotifier(_snapshot());
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final which = ValueNotifier(0);
    addTearDown(which.dispose);
    final listed = Completer<List<PiForkMessage>?>();
    final forked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: ValueListenableBuilder<int>(
            valueListenable: which,
            builder: (context, index, _) => ChatTranscriptPane(
              transcript: index == 0 ? first : second,
              canSend: true,
              onAction: (action, value, id) => true,
              listForkMessages: () => listed.future,
              forkFrom: (entryId) async {
                forked.add(entryId);
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(_historyButton);
    await tester.pump();
    expect(_historyEnabled(tester), isFalse);

    which.value = 1;
    await tester.pump();
    expect(_historyEnabled(tester), isTrue);

    listed.complete(_messages);
    await tester.pumpAndSettle();
    expect(find.text('Choose a message to branch from'), findsNothing);
    expect(_historyEnabled(tester), isTrue);
    expect(forked, isEmpty);
  });
}
