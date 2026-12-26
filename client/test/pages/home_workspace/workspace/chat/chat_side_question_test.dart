import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_side_question.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

const _openKey = ValueKey('open-side-question');

late AppLocalizations _en;

Widget _host({
  required void Function(String?) onResult,
  String initialText = '',
}) {
  final theme = ThemeData(useMaterial3: true);
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    theme: theme,
    builder: (context, child) => TpTheme(
      data: TpThemeData.fromColorScheme(
        theme.colorScheme,
        scale: 1.0,
        controlScale: 1,
      ),
      child: child!,
    ),
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            key: _openKey,
            onPressed: () async {
              onResult(
                await showChatSideQuestion(context, initialText: initialText),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

Future<List<String?>> _open(
  WidgetTester tester, {
  String initialText = '',
}) async {
  final results = <String?>[];
  await tester.pumpWidget(
    _host(onResult: results.add, initialText: initialText),
  );
  await tester.tap(find.byKey(_openKey));
  await tester.pumpAndSettle();
  return results;
}

Finder get _field => find.byKey(chatSideQuestionFieldKey);
Finder get _confirm => find.byKey(chatSideQuestionConfirmKey);
Finder get _cancel => find.byKey(chatSideQuestionCancelKey);

bool _confirmEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(_confirm).enabled;

TextField _innerField(WidgetTester tester) => tester.widget<TextField>(
  find.descendant(of: _field, matching: find.byType(TextField)),
);

void main() {
  setUpAll(() async {
    _en = await AppLocalizations.delegate.load(const Locale('en'));
  });

  testWidgets('shows the hint and returns the edited question as plain text', (
    tester,
  ) async {
    final results = await _open(tester, initialText: 'draft question');
    expect(find.text(_en.chatSideQuestion), findsOneWidget);
    expect(find.text(_en.chatSideQuestionHint), findsOneWidget);
    expect(_innerField(tester).controller!.text, 'draft question');

    await tester.enterText(_field, '  first line\nsecond line  ');
    await tester.pump();
    expect(_confirmEnabled(tester), isTrue);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(results, ['first line\nsecond line']);
    expect(_field, findsNothing);
  });

  testWidgets('cancelling returns null and sends nothing', (tester) async {
    final results = await _open(tester);
    await tester.enterText(_field, 'never mind');
    await tester.pump();
    await tester.tap(_cancel);
    await tester.pumpAndSettle();

    expect(results, [null]);
    expect(_field, findsNothing);
  });

  testWidgets('empty or whitespace-only input cannot be confirmed', (
    tester,
  ) async {
    final results = await _open(tester);
    expect(_confirmEnabled(tester), isFalse);

    await tester.enterText(_field, '   \n\t  ');
    await tester.pump();
    expect(_confirmEnabled(tester), isFalse);
    await tester.tap(_confirm, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(results, isEmpty);
    expect(_field, findsOneWidget);

    await tester.tap(_cancel);
    await tester.pumpAndSettle();
    expect(results, [null]);
  });

  testWidgets('questions longer than 8000 UTF-16 code units are rejected', (
    tester,
  ) async {
    final results = await _open(tester);

    await tester.enterText(_field, 'a' * (chatSideQuestionMaxLength + 1));
    await tester.pump();
    expect(_confirmEnabled(tester), isFalse);
    expect(find.text(_en.chatSideQuestionTooLong), findsOneWidget);
    // Surrogate pairs count as two UTF-16 code units each: 4001 emoji are
    // 8002 units and must be rejected, 4000 are exactly 8000 and allowed.
    await tester.enterText(_field, '😀' * 4001);
    await tester.pump();
    expect(_confirmEnabled(tester), isFalse);
    expect(find.text(_en.chatSideQuestionTooLong), findsOneWidget);

    await tester.enterText(_field, '😀' * 4000);
    await tester.pump();
    expect(_confirmEnabled(tester), isTrue);
    expect(find.text(_en.chatSideQuestionTooLong), findsNothing);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(results.single, '😀' * 4000);

    await tester.pumpWidget(
      _host(
        onResult: results.add,
        initialText: 'a' * chatSideQuestionMaxLength,
      ),
    );
    await tester.tap(find.byKey(_openKey));
    await tester.pumpAndSettle();
    expect(_confirmEnabled(tester), isTrue);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(results.last!.length, chatSideQuestionMaxLength);
  });

  testWidgets('CLI commands starting with / or ! are rejected', (tester) async {
    final results = await _open(tester);

    await tester.enterText(_field, '/help');
    await tester.pump();
    expect(_confirmEnabled(tester), isFalse);
    expect(find.text(_en.chatSideQuestionCommandNotAllowed), findsOneWidget);

    await tester.enterText(_field, '  !ls -la');
    await tester.pump();
    expect(_confirmEnabled(tester), isFalse);
    expect(find.text(_en.chatSideQuestionCommandNotAllowed), findsOneWidget);

    // Mentioning a slash later in the sentence is fine.
    await tester.enterText(_field, 'how does this / route work?');
    await tester.pump();
    expect(_confirmEnabled(tester), isTrue);
    expect(find.text(_en.chatSideQuestionCommandNotAllowed), findsNothing);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(results, ['how does this / route work?']);
  });

  testWidgets('a plain Enter adds a newline instead of submitting', (
    tester,
  ) async {
    final results = await _open(tester);
    final field = _innerField(tester);
    expect(field.maxLines, isNull);
    expect(field.keyboardType, TextInputType.multiline);

    await tester.enterText(_field, 'line one');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    await tester.pumpAndSettle();

    expect(results, isEmpty);
    expect(_field, findsOneWidget);
    expect(_confirmEnabled(tester), isTrue);

    await tester.enterText(_field, 'line one\nline two\nline three');
    await tester.pump();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(results, ['line one\nline two\nline three']);
  });

  testWidgets(
    'busy pane leaves the main draft alone and rejects a stale ticket',
    (tester) async {
      ChatTranscriptSnapshot busy(String ticket) => ChatTranscriptSnapshot(
        family: 'pi',
        sessionId: 's',
        busy: true,
        rows: const [],
        controls: ChatControls(
          ready: true,
          outboxSupported: true,
          sideTicket: ticket,
        ),
      );
      final transcript = ValueNotifier(busy('first'));
      addTearDown(transcript.dispose);
      final sent = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: ChatTranscriptPane(
              transcript: transcript,
              canSend: true,
              onAction: (_, _, _) =>
                  fail('main should not receive the question'),
              sideQuestion: (sid, ticket, question) async {
                sent.add('$sid/$ticket/$question');
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pump();
      Future<void> animate() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
      }

      await tester.enterText(find.byType(TextField), 'main draft');
      await tester.tap(find.text(_en.chatSideQuestion));
      await animate();
      await tester.enterText(_field, 'private draft');
      await tester.pump();
      transcript.value = busy('next');
      await tester.tap(_confirm);
      await animate();
      expect(sent, isEmpty);
      expect(find.text('main draft'), findsOneWidget);
      expect(find.text(_en.chatSideQuestionFailed), findsOneWidget);
      await tester.tap(find.text(_en.chatSideQuestion));
      await animate();
      expect(_innerField(tester).controller!.text, 'private draft');
      await tester.tap(_confirm);
      await animate();
      expect(sent, ['s/next/private draft']);
      expect(find.text('main draft'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '/btw why');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await animate();
      expect(_innerField(tester).controller!.text, 'why');
      await tester.tap(_confirm);
      await animate();
      expect(sent.last, 's/next/why');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets('fits a narrow phone with the soft keyboard up', (tester) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.reset);

    final results = await _open(tester);
    expect(tester.takeException(), isNull);
    expect(find.text(_en.chatSideQuestionHint), findsOneWidget);
    expect(_field, findsOneWidget);
    expect(_confirm, findsOneWidget);
    // TpDialog includes the full-screen overlay and keyboard insets.
    final dialog = tester.getRect(
      find
          .descendant(
            of: find.byType(TpDialog),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(dialog.width, lessThanOrEqualTo(320));
    expect(dialog.bottom, lessThanOrEqualTo(320));

    await tester.enterText(_field, 'narrow question');
    await tester.pump();
    await tester.ensureVisible(_confirm);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(results, ['narrow question']);
  });
}
