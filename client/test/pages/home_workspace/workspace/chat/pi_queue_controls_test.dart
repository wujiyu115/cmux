import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/pi_queue_controls.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

ChatTranscriptSnapshot _snapshot({
  String? family = 'pi',
  bool busy = true,
  bool ready = true,
  bool failed = false,
  Map<String, Object?>? dialog,
  int pendingSteers = 0,
  int pendingFollowUps = 0,
  String? piPhase,
}) => ChatTranscriptSnapshot(
  family: family,
  sessionId: 's1',
  busy: busy,
  rows: const [
    ChatTranscriptRow(
      id: 'a',
      kind: ChatTranscriptRowKind.assistant,
      text: 'working on it',
    ),
  ],
  controls: ChatControls(
    ready: ready,
    failed: failed,
    dialog: dialog,
    pendingSteers: pendingSteers,
    pendingFollowUps: pendingFollowUps,
    piPhase: piPhase,
  ),
);

Widget _host(
  ValueListenable<ChatTranscriptSnapshot> transcript, {
  FutureOr<bool> Function(String action, String value, String? id)? onAction,
  ValueChanged<String>? onSend,
  bool canSend = true,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: ChatTranscriptPane(
      transcript: transcript,
      canSend: canSend,
      onSend: onAction == null ? (onSend ?? (_) {}) : null,
      onAction: onAction,
    ),
  ),
);

TextField _composer(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).last);

void main() {
  group('piQueueActionsAvailable', () {
    test('needs family pi, a busy ready turn, no dialog and a live action', () {
      const noAction = ChatTranscriptSnapshot(family: 'pi');
      expect(
        piQueueActionsAvailable(noAction, canSend: true, hasOnAction: true),
        isFalse,
      );
      expect(
        piQueueActionsAvailable(_snapshot(), canSend: true, hasOnAction: true),
        isTrue,
      );
      expect(
        piQueueActionsAvailable(_snapshot(), canSend: false, hasOnAction: true),
        isFalse,
      );
      expect(
        piQueueActionsAvailable(_snapshot(), canSend: true, hasOnAction: false),
        isFalse,
      );
      expect(
        piQueueActionsAvailable(
          _snapshot(busy: false),
          canSend: true,
          hasOnAction: true,
        ),
        isFalse,
      );
      expect(
        piQueueActionsAvailable(
          _snapshot(family: 'claude'),
          canSend: true,
          hasOnAction: true,
        ),
        isFalse,
      );
      expect(
        piQueueActionsAvailable(
          _snapshot(ready: false),
          canSend: true,
          hasOnAction: true,
        ),
        isFalse,
      );
      expect(
        piQueueActionsAvailable(
          _snapshot(dialog: const {'id': 'r1', 'method': 'confirm'}),
          canSend: true,
          hasOnAction: true,
        ),
        isFalse,
      );
    });
  });

  testWidgets(
    'idle Pi send keeps the draft until accepted and does not erase edits',
    (tester) async {
      final state = ValueNotifier(_snapshot(busy: false));
      addTearDown(state.dispose);
      var receipt = Completer<bool>();
      final calls = <String>[];
      await tester.pumpWidget(
        _host(
          state,
          onAction: (action, text, _) {
            calls.add('$action/$text');
            return receipt.future;
          },
        ),
      );
      await tester.enterText(find.byType(TextField).last, 'original');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(calls, ['send/original']);
      expect(_composer(tester).controller!.text, 'original');
      receipt.complete(false);
      await tester.pumpAndSettle();
      expect(_composer(tester).controller!.text, 'original');
      receipt = Completer<bool>();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.enterText(find.byType(TextField).last, 'next');
      receipt.complete(true);
      await tester.pumpAndSettle();
      expect(calls, ['send/original', 'send/original']);
      expect(_composer(tester).controller!.text, 'next');
    },
  );

  testWidgets(
    'Pi digits answer the focused selection, never a confirmation or custom input',
    (tester) async {
      ChatTranscriptSnapshot question(
        String id, {
        String method = 'select',
        bool custom = false,
      }) => _snapshot(
        dialog: {
          'id': id,
          'method': method,
          'title': 'Choose',
          'options': ['A', 'B'],
          'allowOther': custom,
        },
      );
      final state = ValueNotifier(question('q1'));
      addTearDown(state.dispose);
      final replies = <String>[];
      await tester.pumpWidget(
        _host(
          state,
          onAction: (action, value, id) {
            replies.add('$action/$id/$value');
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 · B'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(replies, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      expect(replies, ['answer/q1/B']);
      state.value = question('q2');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.numpad1);
      expect(replies.last, 'answer/q2/A');
      state.value = question('q3', method: 'confirm');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      state.value = question('q4', custom: true);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      expect(replies, hasLength(2));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Pi tool progress counts stopped work without calling tools subagents',
    (tester) async {
      final state = ValueNotifier(
        const ChatTranscriptSnapshot(
          family: 'pi',
          controls: ChatControls(
            ready: true,
            workflow: ChatWorkflowState(
              agents: [
                ChatWorkflowAgent(
                  id: 'a',
                  title: 'ask_probe',
                  phase: ChatWorkflowPhase.completed,
                ),
                ChatWorkflowAgent(
                  id: 'b',
                  title: 'read',
                  phase: ChatWorkflowPhase.stopped,
                ),
              ],
            ),
          ),
        ),
      );
      addTearDown(state.dispose);
      await tester.pumpWidget(_host(state, onAction: (_, _, _) => true));
      expect(find.text('Run progress'), findsOneWidget);
      expect(find.text('Subagents'), findsNothing);
      expect(find.text('1 done · 1 stopped'), findsOneWidget);
    },
  );

  testWidgets('the buttons follow the snapshot gate', (tester) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(transcript, onAction: (action, value, id) => true),
    );
    expect(find.byKey(piQueueSteerKey), findsOneWidget);
    expect(find.byKey(piQueueFollowUpKey), findsOneWidget);

    Future<void> update(ChatTranscriptSnapshot next) async {
      transcript.value = next;
      await tester.pump();
    }

    await update(_snapshot(busy: false));
    expect(find.byKey(piQueueSteerKey), findsNothing);
    expect(find.byKey(piQueueFollowUpKey), findsNothing);

    await update(_snapshot(ready: false));
    expect(find.byKey(piQueueSteerKey), findsNothing);

    await update(_snapshot(family: 'claude'));
    expect(find.byKey(piQueueSteerKey), findsNothing);

    await update(_snapshot(dialog: const {'id': 'r1', 'method': 'confirm'}));
    expect(find.byKey(piQueueSteerKey), findsNothing);

    await update(_snapshot(failed: true));
    expect(find.byKey(piQueueSteerKey), findsOneWidget);
  });

  testWidgets('the buttons need a native action channel', (tester) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    final sent = <String>[];
    await tester.pumpWidget(_host(transcript, onSend: sent.add));
    expect(find.byKey(piQueueSteerKey), findsNothing);
    expect(find.byKey(piQueueFollowUpKey), findsNothing);
    expect(sent, isEmpty);
  });

  testWidgets('the buttons need text to send', (tester) async {
    final actions = <String>[];
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(
        transcript,
        onAction: (action, value, id) {
          actions.add('$action/$value/$id');
          return true;
        },
      ),
    );
    await tester.tap(find.byKey(piQueueSteerKey));
    await tester.tap(find.byKey(piQueueFollowUpKey));
    await tester.pump();
    expect(actions, isEmpty);
    await tester.enterText(find.byType(TextField).last, '   ');
    await tester.pump();
    await tester.tap(find.byKey(piQueueSteerKey));
    await tester.pump();
    expect(actions, isEmpty);
  });

  testWidgets('steer sends the trimmed draft as plain text and clears it', (
    tester,
  ) async {
    final actions = <String>[];
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(
        transcript,
        onAction: (action, value, id) {
          actions.add('$action/$value/$id');
          return true;
        },
      ),
    );
    await tester.enterText(find.byType(TextField).last, '  tighten the loop ');
    await tester.pump();
    await tester.tap(find.byKey(piQueueSteerKey));
    await tester.pump();
    expect(actions, ['steer/tighten the loop/null']);
    expect(_composer(tester).controller!.text, isEmpty);
  });

  testWidgets('follow-up sends the same shape of call', (tester) async {
    final actions = <String>[];
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(
        transcript,
        onAction: (action, value, id) {
          actions.add('$action/$value/$id');
          return true;
        },
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'then add tests');
    await tester.pump();
    await tester.tap(find.byKey(piQueueFollowUpKey));
    await tester.pump();
    expect(actions, ['followUp/then add tests/null']);
    expect(_composer(tester).controller!.text, isEmpty);
  });

  testWidgets('a rejected queue request keeps the draft and says so', (
    tester,
  ) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(transcript, onAction: (action, value, id) => false),
    );
    await tester.enterText(find.byType(TextField).last, 'keep me');
    await tester.pump();
    await tester.tap(find.byKey(piQueueFollowUpKey));
    await tester.pump();
    expect(_composer(tester).controller!.text, 'keep me');
    expect(
      find.text(
        'Could not send the request. Check the connection and try again.',
      ),
      findsOneWidget,
    );
    // The same draft is still there to retry with.
    await tester.tap(find.byKey(piQueueSteerKey));
    await tester.pump();
    expect(_composer(tester).controller!.text, 'keep me');
  });

  testWidgets('a throwing queue request keeps the draft too', (tester) async {
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(
        transcript,
        onAction: (action, value, id) => throw StateError('closed'),
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'still mine');
    await tester.pump();
    await tester.tap(find.byKey(piQueueSteerKey));
    await tester.pump();
    expect(_composer(tester).controller!.text, 'still mine');
    expect(find.byKey(piQueueSteerKey), findsOneWidget);
  });

  testWidgets('Enter never queues while the agent is busy', (tester) async {
    final actions = <String>[];
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(
        transcript,
        onAction: (action, value, id) {
          actions.add('$action/$value/$id');
          return true;
        },
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'not yet');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(actions, isEmpty);
    expect(_composer(tester).controller!.text, 'not yet');
  });

  testWidgets('stop stays available while the turn is running', (tester) async {
    final actions = <String>[];
    final transcript = ValueNotifier(_snapshot(pendingSteers: 1));
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(
        transcript,
        onAction: (action, value, id) {
          actions.add('$action/$value/$id');
          return true;
        },
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'queued draft');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.stop_circle_outlined));
    await tester.pump();
    expect(actions, ['stop//null']);
    expect(_composer(tester).controller!.text, 'queued draft');
  });

  testWidgets('a second tap waits for the request in flight', (tester) async {
    final actions = <String>[];
    final gate = Completer<bool>();
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(
        transcript,
        onAction: (action, value, id) {
          actions.add('$action/$value/$id');
          return gate.future;
        },
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'once');
    await tester.pump();
    await tester.tap(find.byKey(piQueueSteerKey));
    await tester.pump();
    expect(actions, ['steer/once/null']);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    // The follow-up button and Enter both wait for the same draft.
    await tester.tap(find.byKey(piQueueFollowUpKey));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(actions, ['steer/once/null']);
    gate.complete(true);
    await tester.pump();
    expect(_composer(tester).controller!.text, isEmpty);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.enterText(find.byType(TextField).last, 'again');
    await tester.pump();
    await tester.tap(find.byKey(piQueueFollowUpKey));
    await tester.pump();
    expect(actions, ['steer/once/null', 'followUp/again/null']);
  });

  testWidgets('text typed while the request is in flight survives', (
    tester,
  ) async {
    final gate = Completer<bool>();
    final transcript = ValueNotifier(_snapshot());
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(transcript, onAction: (action, value, id) => gate.future),
    );
    await tester.enterText(find.byType(TextField).last, 'first');
    await tester.pump();
    await tester.tap(find.byKey(piQueueSteerKey));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'second');
    await tester.pump();
    gate.complete(true);
    await tester.pump();
    expect(_composer(tester).controller!.text, 'second');
  });

  testWidgets('the status strip only shows non-empty values', (tester) async {
    final transcript = ValueNotifier(_snapshot(busy: false));
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(transcript, onAction: (action, value, id) => true),
    );
    expect(find.byIcon(Icons.hourglass_empty), findsNothing);
    expect(find.textContaining('pending steers'), findsNothing);

    transcript.value = _snapshot(
      busy: false,
      pendingSteers: 2,
      pendingFollowUps: 1,
      piPhase: 'retry',
    );
    await tester.pump();
    expect(
      find.text('2 pending steers · 1 follow-ups queued · Retrying'),
      findsOneWidget,
    );

    transcript.value = _snapshot(busy: false, piPhase: 'compacting');
    await tester.pump();
    expect(find.text('Compacting context'), findsOneWidget);

    transcript.value = _snapshot(busy: false, piPhase: 'thinking');
    await tester.pump();
    expect(find.text('thinking'), findsOneWidget);

    transcript.value = _snapshot(busy: false, piPhase: '  ');
    await tester.pump();
    expect(find.byIcon(Icons.hourglass_empty), findsNothing);

    // Another family never shows the Pi strip.
    transcript.value = _snapshot(family: 'claude', pendingSteers: 3);
    await tester.pump();
    expect(find.byIcon(Icons.hourglass_empty), findsNothing);
  });

  testWidgets('a phone-sized pane keeps both actions on screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final transcript = ValueNotifier(
      _snapshot(pendingSteers: 2, pendingFollowUps: 3, piPhase: 'compacting'),
    );
    addTearDown(transcript.dispose);
    await tester.pumpWidget(
      _host(transcript, onAction: (action, value, id) => true),
    );
    await tester.enterText(find.byType(TextField).last, 'a narrow draft');
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(piQueueSteerKey), findsOneWidget);
    expect(find.byKey(piQueueFollowUpKey), findsOneWidget);
    expect(find.byIcon(Icons.stop_circle_outlined), findsOneWidget);
    // The buttons are not clipped off the right edge.
    for (final key in const [piQueueSteerKey, piQueueFollowUpKey]) {
      final rect = tester.getRect(find.byKey(key));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    expect(tester.takeException(), isNull);
  });
}
