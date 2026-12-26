import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_transcript_pane.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

void main() {
  const controls = ChatControls(
    ready: true,
    files: true,
    images: true,
    models: ['local/one', 'local/two'],
    model: 'local/one',
    effort: 'low',
    efforts: ['low', 'high'],
    commands: ['/review', '/skill:verify'],
  );
  const initial = ChatTranscriptSnapshot(
    family: 'pi',
    sessionId: 'one',
    controls: controls,
    rows: [
      ChatTranscriptRow(
        id: '1',
        kind: ChatTranscriptRowKind.user,
        text: 'hello',
      ),
    ],
  );
  late ValueNotifier<ChatTranscriptSnapshot> transcript;
  late List<String> actions;
  setUp(() {
    transcript = ValueNotifier(initial);
    actions = [];
  });
  Future<void> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ChatTranscriptPane(
            mobile: true,
            transcript: transcript,
            canSend: true,
            loadAgentOptions: () async => {
              'launch': ['pi', 'claude'],
              'open': [
                {
                  'catalogId': 'codex-2',
                  'family': 'codex',
                  'title': 'Existing',
                },
              ],
            },
            switchAgent: (choice) async {
              actions.add(
                '${choice.launch ? 'launch' : 'open'} ${choice.value}',
              );
              return true;
            },
            mobileVoice: (_, _, _) =>
                const SizedBox.square(dimension: 40, child: Icon(Icons.mic)),
            onAction: (action, value, _) {
              actions.add('$action $value');
              return true;
            },
            searchFiles: (q) async => ['lib/main.dart'],
            fork: () async {
              actions.add('fork');
              return true;
            },
            listTemplates: () async => [
              {'id': '1', 'title': 'sample', 'body': 'hello-template'},
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String draft(WidgetTester t) =>
      t.widget<TextField>(find.byType(TextField).first).controller!.text;
  testWidgets('agent commands replace local collisions and update while open', (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), '/mod');
    await tester.pumpAndSettle();
    transcript.value = const ChatTranscriptSnapshot(
      family: 'pi',
      sessionId: 'one',
      controls: ChatControls(
        ready: true,
        commands: ['model', '/model', '/moderate'],
        models: ['one', 'two'],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('/model'), findsOneWidget);
    expect(find.text('/moderate'), findsOneWidget);
    await tester.tap(find.text('/model'));
    await tester.pumpAndSettle();
    expect(draft(tester), '/model ');
    expect(actions, isEmpty);
  });
  testWidgets(
    'settings follow host model, busy and effort while sheet stays open',
    (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'draft');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mobile-agent-settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('local/one'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('local/two'));
      await tester.pumpAndSettle();
      expect(actions, ['model local/two']);
      expect(find.text('local/one'), findsOneWidget);
      transcript.value = const ChatTranscriptSnapshot(
        family: 'pi',
        sessionId: 'one',
        busy: true,
        controls: ChatControls(
          ready: true,
          model: 'local/two',
          models: ['local/one', 'local/two'],
          efforts: ['high'],
          effort: 'high',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('local/two'), findsOneWidget);
      expect(find.text('high'), findsOneWidget);
      await tester.tap(find.text('local/two'));
      await tester.pumpAndSettle();
      expect(find.text('local/one'), findsNothing);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(draft(tester), 'draft');
    },
  );
  testWidgets(
    'agent picker distinguishes opening a session from launching one',
    (tester) async {
      await pump(tester);
      for (final agent in ['Codex', 'Claude Code']) {
        await tester.enterText(find.byType(TextField), 'draft');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('mobile-agent-settings')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Agent'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(agent));
        await tester.pumpAndSettle();
      }
      expect(actions, ['open codex-2', 'launch claude']);
    },
  );
  testWidgets(
    'slash menu uses live capabilities and changes model without sending',
    (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      expect(find.text('/fork'), findsOneWidget);
      expect(find.text('/clear'), findsNothing);
      await tester.tap(find.text('/model'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('local/two'));
      await tester.pumpAndSettle();
      expect(actions, ['model local/two']);
      expect(draft(tester), '');
      await tester.enterText(find.byType(TextField), '/rev');
      await tester.pumpAndSettle();
      await tester.tap(find.text('/review'));
      await tester.pumpAndSettle();
      expect(draft(tester), '/review ');
      expect(actions, hasLength(1));
    },
  );
  testWidgets(
    'add menu reflects files, skills and search and leaves an editable mention',
    (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'check');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.text('Photos'), findsOneWidget);
      expect(find.text('Skills'), findsOneWidget);
      await tester.tap(find.text('Workspace files'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('lib/main.dart'));
      await tester.pumpAndSettle();
      expect(draft(tester), 'check @lib/main.dart ');
      expect(actions, isEmpty);
    },
  );
  testWidgets('busy stop, keyboard, draft and a narrow screen', (tester) async {
    await pump(tester);
    await tester.binding.setSurfaceSize(const Size(320, 570));
    tester.view.viewInsets = FakeViewPadding(
      bottom: 250 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.enterText(find.byType(TextField), 'draft');
    transcript.value = const ChatTranscriptSnapshot(
      sessionId: 'one',
      family: 'pi',
      busy: true,
      controls: controls,
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pump();
    expect(actions, ['stop ']);
    expect(draft(tester), 'draft');
    expect(tester.takeException(), isNull);
  });
}
