import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_composer_assist.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_composer_assist_strip.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_composer_assist_templates.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_composer_assist_trigger.dart';

Widget _host({
  required TextEditingController controller,
  required FocusNode focus,
  List<String> commands = const [],
  Future<List<String>> Function(String query)? searchFiles,
  Future<List<Map<String, String>>> Function()? listTemplates,
  Future<bool> Function(Map<String, String> template)? saveTemplate,
  Future<void> Function(String scope, String id)? onTemplateUsed,
  double width = 720,
}) {
  final theme = ThemeData(useMaterial3: true);
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    theme: theme,
    home: TpTheme(
      data: TpThemeData.fromColorScheme(
        theme.colorScheme,
        scale: 1.0,
        controlScale: 1.0,
      ),
      child: Scaffold(
        body: SizedBox(
          width: width,
          child: Column(
            children: [
              ChatComposerAssist(
                controller: controller,
                focus: focus,
                commands: commands,
                foreground: theme.colorScheme.onSurface,
                searchFiles: searchFiles,
                listTemplates: listTemplates,
                saveTemplate: saveTemplate,
                onTemplateUsed: onTemplateUsed,
                debounceDuration: const Duration(milliseconds: 10),
              ),
              TextField(controller: controller, focusNode: focus),
            ],
          ),
        ),
      ),
    ),
  );
}

String _text(TextEditingController controller) => controller.text;

void main() {
  group('chatComposerTriggerAt', () {
    test('detects mention and command tokens at the caret', () {
      final mention = chatComposerTriggerAt('look at @lib', 12)!;
      expect(mention.kind, ChatComposerTriggerKind.mention);
      expect(mention.start, 8);
      expect(mention.query, 'lib');

      final command = chatComposerTriggerAt('/sk', 3)!;
      expect(command.kind, ChatComposerTriggerKind.command);
      expect(command.start, 0);
      expect(command.query, 'sk');

      final empty = chatComposerTriggerAt('@', 1)!;
      expect(empty.query, '');
    });

    test('ignores tokens glued to a word or closed by whitespace', () {
      expect(chatComposerTriggerAt('name@example.com', 16), isNull);
      expect(chatComposerTriggerAt('https://x', 9), isNull);
      expect(chatComposerTriggerAt('@lib ', 5), isNull);
      expect(chatComposerTriggerAt('plain text', 5), isNull);
      expect(chatComposerTriggerAt('@lib', 99), isNull);
    });
  });

  group('chatComposerFilterCandidates', () {
    test('ranks prefix matches before basename and substring matches', () {
      final result = chatComposerFilterCandidates([
        'docs/lib.md',
        'lib/a.dart',
        'src/my_lib.dart',
        'other.md',
      ], 'lib');
      expect(result, ['lib/a.dart', 'docs/lib.md', 'src/my_lib.dart']);
    });

    test('caps results at the candidate limit', () {
      final items = [for (var i = 0; i < 40; i++) 'file_$i.dart'];
      final result = chatComposerFilterCandidates(items, '');
      expect(result.length, chatComposerAssistMaxCandidates);
    });

    test('command queries also match names carrying a leading slash', () {
      final result = chatComposerFilterCandidates(
        ['/skill-review', 'help', '/quit'],
        'skill',
        commands: true,
      );
      expect(result, ['/skill-review']);
      expect(chatComposerCommandText('skill-review'), '/skill-review');
      expect(chatComposerCommandText('/quit'), '/quit');
    });
  });

  group('composer edit helpers', () {
    test('replaces the selection and tracks the caret', () {
      final edit = chatComposerApplyInsertion(
        text: 'hello wrld',
        selection: const TextSelection(baseOffset: 6, extentOffset: 10),
        replacement: 'world',
      );
      expect(edit.text, 'hello world');
      expect(edit.offset, 11);
    });

    test('renders template variables from the selection', () {
      expect(
        chatComposerRenderTemplate(
          'Review {{ input }} please',
          input: 'a.dart',
        ),
        'Review a.dart please',
      );
      expect(chatComposerRenderTemplate('Keep {{todo}}'), 'Keep {{todo}}');
      expect(chatComposerTemplateUsesInput('Review {{ input }}'), isTrue);
      expect(chatComposerTemplateUsesInput('Keep {{todo}}'), isFalse);
    });

    test('sorts workspace templates first', () {
      final sorted = chatComposerSortTemplates([
        {'id': '1', 'title': 'Zeta', 'body': 'g', 'scope': 'global'},
        {'id': '2', 'title': 'Beta', 'body': 'w', 'scope': 'workspace'},
        {'id': '3', 'title': 'Alpha', 'body': 'g', 'scope': 'global'},
      ]);
      expect(sorted.map((t) => t['title']), ['Beta', 'Alpha', 'Zeta']);
    });

    test('orders recently used templates first and keeps unused order', () {
      final ordered = chatComposerOrderTemplates([
        {'id': '1', 'title': 'Zeta', 'body': 'g', 'scope': 'global'},
        {'id': '2', 'title': 'Beta', 'body': 'w', 'scope': 'workspace'},
        {
          'id': '3',
          'title': 'Alpha',
          'body': 'g',
          'scope': 'global',
          'lastUsed': '1',
        },
        {
          'id': '4',
          'title': 'Delta',
          'body': 'w',
          'scope': 'workspace',
          'lastUsed': '0',
        },
        {
          'id': '5',
          'title': 'Echo',
          'body': 'w',
          'scope': 'workspace',
          'lastUsed': 'bad',
        },
      ]);
      expect(ordered.map((t) => t['title']), [
        'Delta',
        'Alpha',
        'Beta',
        'Echo',
        'Zeta',
      ]);
    });
  });

  group('ChatComposerAssist widget', () {
    testWidgets('shows only the compact template entry when idle', (
      tester,
    ) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);

      await tester.pumpWidget(
        _host(
          controller: controller,
          focus: focus,
          commands: const ['/help'],
          searchFiles: (_) async => const [],
          listTemplates: () async => const [],
          saveTemplate: (_) async => true,
        ),
      );
      expect(find.byKey(chatComposerAssistTemplatesToggleKey), findsOneWidget);
      expect(find.byType(ChatComposerAssistStrip), findsNothing);
    });

    testWidgets('filters slash commands and inserts the picked command', (
      tester,
    ) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);

      await tester.pumpWidget(
        _host(
          controller: controller,
          focus: focus,
          commands: const ['/skill-review', '/help'],
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/sk');
      await tester.pump();

      expect(
        find.byKey(chatComposerAssistCandidateKey('/skill-review')),
        findsOneWidget,
      );
      expect(find.byKey(chatComposerAssistCandidateKey('/help')), findsNothing);

      await tester.tap(
        find.byKey(chatComposerAssistCandidateKey('/skill-review')),
      );
      await tester.pump();
      expect(_text(controller), '/skill-review ');
      expect(find.byType(ChatComposerAssistStrip), findsNothing);
    });

    testWidgets('debounces file search and drops stale results', (
      tester,
    ) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);

      final pending = <String, Completer<List<String>>>{};
      final queries = <String>[];

      await tester.pumpWidget(
        _host(
          controller: controller,
          focus: focus,
          searchFiles: (query) {
            queries.add(query);
            final completer = Completer<List<String>>();
            pending[query] = completer;
            return completer.future;
          },
        ),
      );
      focus.requestFocus();
      await tester.pump();

      await tester.enterText(find.byType(TextField), '@l');
      await tester.pump(const Duration(milliseconds: 5));
      await tester.enterText(find.byType(TextField), '@li');
      await tester.pump(const Duration(milliseconds: 5));
      await tester.enterText(find.byType(TextField), '@lib');
      await tester.pump(const Duration(milliseconds: 20));

      expect(queries, ['lib'], reason: 'debounce collapses earlier keystrokes');

      pending['lib']!.complete(const ['lib/a.dart', 'docs/lib.md']);
      await tester.pump();
      expect(
        find.byKey(chatComposerAssistCandidateKey('lib/a.dart')),
        findsOneWidget,
      );
      expect(
        find.byKey(chatComposerAssistCandidateKey('docs/lib.md')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(chatComposerAssistCandidateKey('lib/a.dart')),
      );
      await tester.pump();
      expect(_text(controller), '@lib/a.dart ');
    });

    testWidgets('late replies for an abandoned query are ignored', (
      tester,
    ) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);

      final pending = <String, Completer<List<String>>>{};
      await tester.pumpWidget(
        _host(
          controller: controller,
          focus: focus,
          searchFiles: (query) {
            final completer = Completer<List<String>>();
            pending[query] = completer;
            return completer.future;
          },
        ),
      );
      focus.requestFocus();
      await tester.pump();

      await tester.enterText(find.byType(TextField), '@a');
      await tester.pump(const Duration(milliseconds: 20));
      await tester.enterText(find.byType(TextField), '@ab');
      await tester.pump(const Duration(milliseconds: 20));

      pending['a']!.complete(const ['stale/a.dart']);
      await tester.pump();
      expect(
        find.byKey(chatComposerAssistCandidateKey('stale/a.dart')),
        findsNothing,
      );

      pending['ab']!.complete(const ['fresh/ab.dart']);
      await tester.pump();
      expect(
        find.byKey(chatComposerAssistCandidateKey('fresh/ab.dart')),
        findsOneWidget,
      );
    });

    testWidgets('lists, inserts and deletes prompt templates', (tester) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);

      final saved = <Map<String, String>>[];
      var templates = <Map<String, String>>[
        {
          'id': 'tpl-1',
          'title': 'Review diff',
          'body': 'Review {{input}} for regressions',
          'scope': 'workspace',
        },
      ];

      await tester.pumpWidget(
        _host(
          controller: controller,
          focus: focus,
          listTemplates: () async => templates,
          saveTemplate: (template) async {
            saved.add(template);
            if ((template['body'] ?? '').isEmpty) {
              templates = [
                for (final item in templates)
                  if (item['id'] != template['id']) item,
              ];
            }
            return true;
          },
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'src/main.dart');
      await tester.pump();

      await tester.tap(find.byKey(chatComposerAssistTemplatesToggleKey));
      await tester.pumpAndSettle();
      expect(find.byType(ChatComposerTemplatePanel), findsOneWidget);

      await tester.tap(find.byKey(chatComposerAssistTemplateRowKey('tpl-1')));
      await tester.pumpAndSettle();
      expect(_text(controller), 'Review src/main.dart for regressions');
      expect(find.byKey(chatComposerAssistTemplatesPanelKey), findsNothing);

      await tester.tap(find.byKey(chatComposerAssistTemplatesToggleKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete template'));
      await tester.pumpAndSettle();
      expect(saved.single['id'], 'tpl-1');
      expect(saved.single['body'], isEmpty);
      expect(
        find.byKey(chatComposerAssistTemplateRowKey('tpl-1')),
        findsNothing,
      );
    });

    testWidgets('creates a new template through the editor dialog', (
      tester,
    ) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);

      final saved = <Map<String, String>>[];
      await tester.pumpWidget(
        _host(
          controller: controller,
          focus: focus,
          listTemplates: () async => const [],
          saveTemplate: (template) async {
            saved.add(template);
            return true;
          },
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.tap(find.byKey(chatComposerAssistTemplatesToggleKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(chatComposerAssistNewTemplateKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('chat-composer-assist-template-title-field')),
        'Explain code',
      );
      await tester.enterText(
        find.byKey(const ValueKey('chat-composer-assist-template-body-field')),
        'Explain {{input}} simply',
      );
      await tester.tap(
        find.byKey(const ValueKey('chat-composer-assist-template-save')),
      );
      await tester.pumpAndSettle();

      expect(saved.single['id'], isEmpty);
      expect(saved.single['title'], 'Explain code');
      expect(saved.single['body'], 'Explain {{input}} simply');
      expect(saved.single['scope'], 'workspace');
    });

    testWidgets(
      'reports template usage asynchronously without blocking draft',
      (tester) async {
        final controller = TextEditingController();
        final focus = FocusNode();
        addTearDown(controller.dispose);
        addTearDown(focus.dispose);

        final pending = Completer<void>();
        final calls = <(String, String)>[];
        final templates = <Map<String, String>>[
          {
            'id': 'tpl-1',
            'title': 'Review diff',
            'body': 'Review {{input}}',
            'scope': 'workspace',
          },
          {
            'id': 'tpl-g',
            'title': 'Global',
            'body': 'Global body',
            'scope': 'global',
          },
          {
            'id': '',
            'title': 'NoId',
            'body': 'No id body',
            'scope': 'workspace',
          },
        ];

        await tester.pumpWidget(
          _host(
            controller: controller,
            focus: focus,
            listTemplates: () async => templates,
            saveTemplate: (_) async => true,
            onTemplateUsed: (scope, id) {
              calls.add((scope, id));
              return pending.future;
            },
          ),
        );
        focus.requestFocus();
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'a.dart');
        await tester.pump();

        await tester.tap(find.byKey(chatComposerAssistTemplatesToggleKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(chatComposerAssistTemplateRowKey('tpl-1')));
        await tester.pump();

        expect(_text(controller), 'Review a.dart');
        expect(find.byKey(chatComposerAssistTemplatesPanelKey), findsNothing);
        expect(calls, [('workspace', 'tpl-1')]);
        expect(pending.isCompleted, isFalse);

        pending.complete();
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('template usage callback failures and empty ids are harmless', (
      tester,
    ) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);

      final calls = <(String, String)>[];
      final templates = <Map<String, String>>[
        {'id': 'boom', 'title': 'Boom', 'body': 'Boom body', 'scope': 'global'},
        {'id': '', 'title': 'NoId', 'body': 'No id body', 'scope': 'workspace'},
      ];

      await tester.pumpWidget(
        _host(
          controller: controller,
          focus: focus,
          listTemplates: () async => templates,
          onTemplateUsed: (scope, id) async {
            calls.add((scope, id));
            throw StateError('boom');
          },
        ),
      );
      focus.requestFocus();
      await tester.pump();

      await tester.tap(find.byKey(chatComposerAssistTemplatesToggleKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(chatComposerAssistTemplateRowKey('NoId')));
      await tester.pump();
      expect(calls, isEmpty);
      expect(_text(controller), 'No id body');

      controller.clear();
      await tester.pump();
      await tester.tap(find.byKey(chatComposerAssistTemplatesToggleKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(chatComposerAssistTemplateRowKey('boom')));
      await tester.pump();
      await tester.pump();
      expect(calls, [('global', 'boom')]);
      expect(tester.takeException(), isNull);
      expect(_text(controller), 'Boom body');
    });

    testWidgets('stays inside a narrow composer without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = TextEditingController();
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);

      await tester.pumpWidget(
        _host(
          controller: controller,
          focus: focus,
          width: 300,
          commands: const ['/skill-review', '/help', '/clear'],
          listTemplates: () async => const [],
          saveTemplate: (_) async => true,
        ),
      );
      focus.requestFocus();
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(ChatComposerAssistStrip), findsOneWidget);
    });
  });
}
