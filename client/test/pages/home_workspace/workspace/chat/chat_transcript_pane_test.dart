import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/theme/app_typography_scale.dart';
import 'package:teampilot/widgets/session_pane_view.dart';

Widget _host(
  ValueListenable<ChatTranscriptSnapshot> transcript, {
  ValueChanged<String>? onSend,
  bool canSend = true,
  bool agentStarting = false,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: ChatTranscriptPane(
      transcript: transcript,
      canSend: canSend,
      agentStarting: agentStarting,
      onSend: onSend ?? (_) {},
    ),
  ),
);

Widget _hostWithType(
  ValueListenable<ChatTranscriptSnapshot> transcript, {
  required double monoFontSize,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  theme: ThemeData(
    extensions: [
      AppTypographyTheme.fromScale(
        AppTypographyScale.fromPx(uiFontSize: 14, monoFontSize: monoFontSize),
      ),
      const TpFontTheme(
        monoFontFamily: 'JetBrainsMono-Regular',
        monoFontFamilyFallback: ['monospace'],
      ),
    ],
  ),
  home: Scaffold(
    body: ChatTranscriptPane(
      transcript: transcript,
      canSend: true,
      onSend: (_) {},
    ),
  ),
);

ChatTranscriptSnapshot _snapshot(List<ChatTranscriptRow> rows) =>
    ChatTranscriptSnapshot(rows: rows, family: 'claude', sessionId: 's1');

void main() {
  testWidgets('a round trip preserves the composer only for the same pane', (
    tester,
  ) async {
    final transcript = ValueNotifier(_snapshot(const []));
    final sent = <String>[];
    Future<void> show(String pane, bool chat) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: SessionPaneView(
              key: ValueKey(pane),
              chat: chat,
              child: chat
                  ? ChatTranscriptPane(
                      transcript: transcript,
                      canSend: true,
                      onSend: sent.add,
                    )
                  : const TextField(autofocus: true, key: Key('shell')),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await show('one', true);
    final field = find.byType(TextField).last;
    await tester.enterText(field, 'keep this draft');
    await show('one', false);
    await tester.enterText(find.byKey(const Key('shell')), 'terminal input');
    transcript.value = _snapshot(const [
      ChatTranscriptRow(
        id: 'reply',
        kind: ChatTranscriptRowKind.assistant,
        text: 'finished',
      ),
    ]);
    await tester.pump();
    await show('one', true);
    expect(tester.widget<TextField>(field).controller!.text, 'keep this draft');
    expect(find.text('finished', findRichText: true), findsOneWidget);
    await show('one', false);
    await show('two', true);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(sent, isEmpty);
  });

  testWidgets('reuse text, preserve a draft and quote without sending', (
    tester,
  ) async {
    final transcript = ValueNotifier(
      _snapshot(const [
        ChatTranscriptRow(
          id: 'a',
          kind: ChatTranscriptRowKind.user,
          text: 'original',
        ),
        ChatTranscriptRow(
          id: 'b',
          kind: ChatTranscriptRowKind.assistant,
          text: 'first\nsecond',
        ),
      ]),
    );
    final sent = <String>[];
    await tester.pumpWidget(_host(transcript, onSend: sent.add));
    final field = find.byType(TextField).last;
    String draft() => tester.widget<TextField>(field).controller!.text;
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pump();
    expect(draft(), 'original');
    await tester.enterText(field, 'draft');
    await tester.tap(find.byIcon(Icons.replay));
    expect(sent, isEmpty);
    expect(draft(), 'draft');
    await tester.enterText(field, '');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(draft(), 'original');
    await tester.enterText(field, '');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.format_quote));
    expect(draft(), '> first\n> second\n\n');
    await tester.enterText(field, '');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.replay));
    expect(sent, ['original']);
    await tester.pumpWidget(const SizedBox());
    transcript.dispose();
  });
  testWidgets(
    'native controls send an explicit decision and an abort to the active agent',
    (tester) async {
      final actions = <String>[];
      final transcript = ValueNotifier(
        const ChatTranscriptSnapshot(
          busy: true,
          controls: ChatControls(
            ready: true,
            dialog: {'id': 'r1', 'method': 'confirm', 'title': 'Continue?'},
          ),
        ),
      );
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
              onSend: (_) => fail('RPC must never write to the shell'),
              onAction: (action, value, id) {
                actions.add('$action/$value/$id');
                return true;
              },
            ),
          ),
        ),
      );
      expect(find.text('Continue?'), findsOneWidget);
      await tester.tap(find.text('Decline'));
      await tester.pump();
      expect(actions, ['answer/false/r1']);
      transcript.value = const ChatTranscriptSnapshot(
        busy: true,
        controls: ChatControls(ready: true),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'next draft');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(actions, ['answer/false/r1']);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'next draft',
      );
      await tester.tap(find.byIcon(Icons.stop_circle_outlined));
      await tester.pump();
      expect(actions.last, 'stop//null');
      transcript.value = const ChatTranscriptSnapshot(
        controls: ChatControls(
          ready: true,
          models: ['provider/a'],
          commands: ['/review'],
        ),
      );
      await tester.pump();
      expect(find.text('Slash commands'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'hello');
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pump(const Duration(seconds: 6));
      expect(actions.last, 'send/hello/null');
      expect(find.textContaining('The prompt did not arrive'), findsNothing);
    },
  );

  testWidgets('Codex renders single-use approvals and custom option replies', (
    tester,
  ) async {
    final actions = <String>[];
    final transcript = ValueNotifier(
      const ChatTranscriptSnapshot(
        family: 'codex',
        busy: true,
        controls: ChatControls(
          ready: true,
          dialog: {
            'id': 'c1',
            'method': 'confirm',
            'approval': 'command',
            'title': 'echo hello',
          },
        ),
      ),
    );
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
            onAction: (action, value, id) {
              actions.add('$action/$value/$id');
              return true;
            },
          ),
        ),
      ),
    );
    expect(find.text('Allow this command once?'), findsOneWidget);
    expect(find.text('echo hello'), findsOneWidget);
    await tester.tap(find.text('Decline'));
    await tester.pump();
    transcript.value = const ChatTranscriptSnapshot(
      family: 'codex',
      busy: true,
      controls: ChatControls(
        ready: true,
        dialog: {
          'id': 'q1',
          'method': 'select',
          'allowOther': true,
          'message': 'Which color?',
          'options': ['red', 'blue'],
        },
      ),
    );
    await tester.pump();
    expect(find.text('red'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'green');
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(actions, ['answer/false/c1', 'answer/green/q1']);
  });

  testWidgets(
    'Markdown fences can be copied without decoration on a narrow screen',
    (tester) async {
      final transcript = ValueNotifier(
        _snapshot([
          const ChatTranscriptRow(
            id: 'm',
            kind: ChatTranscriptRowKind.assistant,
            text: '**Snippet**\n\n```dart\nfinal value = 42;\n```',
          ),
        ]),
      );
      addTearDown(transcript.dispose);
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.binding.setSurfaceSize(const Size(320, 500));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_host(transcript));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.copy_outlined).first);
      await tester.pump();
      expect(copied?.trim(), 'final value = 42;');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('renders prompt, answer, and tool rows', (tester) async {
    final transcript = ValueNotifier(
      _snapshot([
        const ChatTranscriptRow(
          id: 'u1#text',
          kind: ChatTranscriptRowKind.user,
          text: 'run the tests',
        ),
        const ChatTranscriptRow(
          id: 'm1#text',
          kind: ChatTranscriptRowKind.assistant,
          text: 'Running them now.',
        ),
        const ChatTranscriptRow(
          id: 'm1#tool:t1',
          kind: ChatTranscriptRowKind.tool,
          toolName: 'Bash',
          detail: 'flutter test',
        ),
      ]),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_host(transcript));

    expect(find.text('run the tests'), findsOneWidget);
    expect(find.text('Running them now.'), findsOneWidget);
    expect(find.text('Bash  flutter test'), findsOneWidget);
  });

  testWidgets('a tool row expands to its output', (tester) async {
    final transcript = ValueNotifier(
      _snapshot([
        const ChatTranscriptRow(
          id: 'm1#tool:t1',
          kind: ChatTranscriptRowKind.tool,
          toolName: 'Bash',
          detail: 'flutter test',
          text: 'All tests passed!',
        ),
      ]),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_host(transcript));
    expect(find.text('All tests passed!'), findsNothing);

    await tester.tap(find.text('Bash  flutter test'));
    await tester.pump();

    expect(find.text('All tests passed!'), findsOneWidget);
  });

  testWidgets('the composer sends the prompt and clears itself', (
    tester,
  ) async {
    final sent = <String>[];
    final transcript = ValueNotifier(_snapshot(const []));
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_host(transcript, onSend: sent.add));

    await tester.enterText(find.byType(TextField), '  hello agent  ');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();

    expect(sent, ['hello agent']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      '',
    );
  });

  testWidgets('a hardware Enter sends, Shift+Enter keeps the newline', (
    tester,
  ) async {
    // The field is multiline, so its own key handling turns Enter into a line
    // break. On a desktop keyboard or through adb there is no soft-keyboard
    // send action to fall back on, so Enter has to submit.
    final sent = <String>[];
    final transcript = ValueNotifier(_snapshot(const []));
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_host(transcript, onSend: sent.add));
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'line one');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(sent, ['line one']);

    await tester.enterText(find.byType(TextField), 'line two');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();

    expect(sent, ['line one']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      contains('line two'),
    );
  });

  testWidgets('a disabled composer drops the prompt instead of sending', (
    tester,
  ) async {
    final sent = <String>[];
    final transcript = ValueNotifier(_snapshot(const []));
    addTearDown(transcript.dispose);

    await tester.pumpWidget(
      _host(transcript, onSend: sent.add, canSend: false),
    );
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();

    expect(sent, isEmpty);
  });

  testWidgets('each unavailable state explains itself', (tester) async {
    final cases = {
      ChatTranscriptUnavailable.noDirectory:
          'Open a terminal in a folder first.',
      ChatTranscriptUnavailable.noSessionFile:
          'No agent session recorded for this folder yet. Start one in the '
          'terminal.',
      ChatTranscriptUnavailable.readFailed:
          'Could not read the session '
          'transcript.',
    };
    for (final entry in cases.entries) {
      final transcript = ValueNotifier(
        ChatTranscriptSnapshot(unavailable: entry.key),
      );
      await tester.pumpWidget(_host(transcript));
      expect(find.text(entry.value), findsOneWidget);
      transcript.dispose();
    }
  });

  testWidgets('no agent session disables the composer and says why', (
    tester,
  ) async {
    final sent = <String>[];
    final transcript = ValueNotifier(
      const ChatTranscriptSnapshot(
        unavailable: ChatTranscriptUnavailable.noSessionFile,
      ),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_host(transcript, onSend: sent.add));

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.enabled, isFalse);
    expect(
      find.text('Start the agent in the terminal first, then message it here.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    expect(sent, isEmpty, reason: 'a prompt with nowhere to land is dropped');
  });

  testWidgets('the conversation reads at the terminal font size', (
    tester,
  ) async {
    // 等宽字号 (LayoutPreferences.monoFontSize) resizes the grid; a chat pane
    // replaces that grid in the same box, so it has to follow.
    final transcript = ValueNotifier(
      _snapshot([
        const ChatTranscriptRow(
          id: 'u1#text',
          kind: ChatTranscriptRowKind.user,
          text: 'run the tests',
        ),
        const ChatTranscriptRow(
          id: 'm1#tool:t1',
          kind: ChatTranscriptRowKind.tool,
          toolName: 'Bash',
          detail: 'flutter test',
          text: 'All tests passed!',
        ),
      ]),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_hostWithType(transcript, monoFontSize: 10));

    final prompt = tester.widget<Text>(find.text('run the tests'));
    expect(prompt.style?.fontSize, 10);
    final header = tester.widget<Text>(find.text('Bash  flutter test'));
    expect(header.style?.fontSize, closeTo(8.6, 0.01));
    // The configured mono face, not a 'monospace' generic (unresolvable on iOS).
    expect(header.style?.fontFamily, 'JetBrainsMono-Regular');
  });

  testWidgets('a bigger mono setting means bigger conversation text', (
    tester,
  ) async {
    final transcript = ValueNotifier(
      _snapshot([
        const ChatTranscriptRow(
          id: 'u1#text',
          kind: ChatTranscriptRowKind.user,
          text: 'run the tests',
        ),
      ]),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_hostWithType(transcript, monoFontSize: 18));

    expect(tester.widget<Text>(find.text('run the tests')).style?.fontSize, 18);
  });

  testWidgets('a pane that started its own agent can message it right away', (
    tester,
  ) async {
    // The agent is up but has not written a session file yet: the prompt still
    // has somewhere to land, so the composer must not sit there disabled.
    final sent = <String>[];
    final transcript = ValueNotifier(
      const ChatTranscriptSnapshot(
        unavailable: ChatTranscriptUnavailable.noSessionFile,
      ),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(
      _host(transcript, onSend: sent.add, agentStarting: true),
    );

    expect(
      find.text('The agent is starting. Its first message will appear here.'),
      findsOneWidget,
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.enabled, isTrue);

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    expect(sent, ['hello']);
  });

  testWidgets('a session this pane did not start says so', (tester) async {
    final transcript = ValueNotifier(
      ChatTranscriptSnapshot(
        rows: const [
          ChatTranscriptRow(
            id: 'u1#text',
            kind: ChatTranscriptRowKind.user,
            text: 'someone else',
          ),
        ],
        borrowed: true,
      ),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_host(transcript));

    expect(
      find.textContaining('did not start in this pane'),
      findsOneWidget,
      reason: 'the guess cannot tell a resumed session from another window',
    );

    transcript.value = ChatTranscriptSnapshot(
      rows: transcript.value.rows,
      borrowed: false,
    );
    await tester.pump();
    expect(find.textContaining('did not start in this pane'), findsNothing);
  });

  testWidgets('a prompt the store never shows is reported and handed back', (
    tester,
  ) async {
    final sent = <String>[];
    final transcript = ValueNotifier(
      _snapshot([
        const ChatTranscriptRow(
          id: 'u1#text',
          kind: ChatTranscriptRowKind.user,
          text: 'first',
        ),
      ]),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_host(transcript, onSend: sent.add));
    await tester.enterText(find.byType(TextField), 'never lands');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();

    expect(sent, ['never lands']);
    expect(find.byType(TextField), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
    await tester.pump();

    expect(
      find.textContaining('The prompt did not arrive'),
      findsOneWidget,
      reason:
          'the CLI writes the user record on receipt; silence means it '
          'never got there',
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, 'never lands');
  });

  testWidgets('a prompt that shows up in the store stays quiet', (
    tester,
  ) async {
    final transcript = ValueNotifier(
      _snapshot([
        const ChatTranscriptRow(
          id: 'u1#text',
          kind: ChatTranscriptRowKind.user,
          text: 'first',
        ),
      ]),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(
      _host(
        transcript,
        onSend: (_) => transcript.value = ChatTranscriptSnapshot(
          rows: [
            ...transcript.value.rows,
            const ChatTranscriptRow(
              id: 'u2#text',
              kind: ChatTranscriptRowKind.user,
              text: 'landed',
            ),
          ],
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'landed');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();

    expect(find.textContaining('The prompt did not arrive'), findsNothing);
  });

  testWidgets(
    'a different prompt cannot confirm delivery and a late match clears the warning',
    (tester) async {
      final transcript = ValueNotifier(_snapshot(const []));
      addTearDown(transcript.dispose);
      await tester.pumpWidget(_host(transcript));
      await tester.enterText(find.byType(TextField), 'my prompt');
      await tester.tap(find.byIcon(Icons.arrow_upward));
      transcript.value = _snapshot(const [
        ChatTranscriptRow(
          id: 'other',
          kind: ChatTranscriptRowKind.user,
          text: 'other prompt',
        ),
      ]);
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(find.textContaining('The prompt did not arrive'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'new draft');
      transcript.value = _snapshot(const [
        ChatTranscriptRow(
          id: 'mine',
          kind: ChatTranscriptRowKind.user,
          text: 'my prompt',
        ),
      ]);
      await tester.pump();
      expect(find.textContaining('The prompt did not arrive'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'new draft',
      );
    },
  );

  testWidgets('a shorter, rebound session can confirm the same prompt', (
    tester,
  ) async {
    const row = ChatTranscriptRow(
      id: 'first',
      kind: ChatTranscriptRowKind.user,
      text: 'hi',
    );
    final transcript = ValueNotifier(_snapshot([row]));
    addTearDown(transcript.dispose);
    await tester.pumpWidget(_host(transcript));
    await tester.enterText(find.byType(TextField), 'hi');
    await tester.tap(find.byIcon(Icons.arrow_upward));
    transcript.value = const ChatTranscriptSnapshot(
      sessionId: 's2',
      rows: [row],
    );
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    expect(find.textContaining('The prompt did not arrive'), findsNothing);
  });

  testWidgets('large replies stay visible when already at the bottom', (
    tester,
  ) async {
    final transcript = ValueNotifier(_snapshot(const []));
    addTearDown(transcript.dispose);
    await tester.pumpWidget(_host(transcript));
    transcript.value = _snapshot([
      ChatTranscriptRow(
        id: 'long',
        kind: ChatTranscriptRowKind.assistant,
        text: 'line\n' * 100,
      ),
    ]);
    await tester.pumpAndSettle();
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    expect(scroll.position.extentAfter, 0);
    transcript.value = _snapshot([
      ...transcript.value.rows,
      ChatTranscriptRow(
        id: 'next',
        kind: ChatTranscriptRowKind.assistant,
        text: 'more\n' * 100,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(scroll.position.extentAfter, 0);
  });

  testWidgets('new rows follow the reader only at the bottom', (tester) async {
    final rows = [
      for (var i = 0; i < 40; i++)
        ChatTranscriptRow(
          id: 'm$i#text',
          kind: ChatTranscriptRowKind.assistant,
          text: 'answer $i',
        ),
    ];
    final transcript = ValueNotifier(_snapshot(rows));
    addTearDown(transcript.dispose);

    await tester.pumpWidget(_host(transcript));
    await tester.pump();

    // Scrolled away from the bottom: a new row must not yank the view.
    await tester.drag(find.byType(ListView), const Offset(0, 400));
    await tester.pumpAndSettle();
    final offsetBefore = tester
        .widget<ListView>(find.byType(ListView))
        .controller!
        .offset;

    transcript.value = _snapshot([
      ...rows,
      const ChatTranscriptRow(
        id: 'm99#text',
        kind: ChatTranscriptRowKind.assistant,
        text: 'answer 99',
      ),
    ]);
    await tester.pumpAndSettle();

    final offsetAfter = tester
        .widget<ListView>(find.byType(ListView))
        .controller!
        .offset;
    expect(offsetAfter, offsetBefore);
  });
}
