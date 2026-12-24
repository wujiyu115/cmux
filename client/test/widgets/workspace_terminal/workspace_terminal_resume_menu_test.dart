import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_adapter.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_session_service.dart';
import 'package:teampilot/services/cli/sessions/agent_cli_sessions.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/services/storage/runtime_context.dart';
import 'package:teampilot/widgets/workspace_terminal/workspace_terminal_resume_menu.dart';

import '../../support/in_memory_filesystem.dart';

class _HistoryAdapter implements AgentCliSessionAdapter {
  _HistoryAdapter(this.records);
  final List<AgentCliSessionRecord> records;
  @override
  AgentCliFamily get family => AgentCliFamily.claude;
  @override
  Future<List<AgentCliSessionRecord>> listSessions(
    AgentCliSessionQuery query,
  ) async => records.where((r) => r.filePath == query.directory).toList();
}

void main() {
  Future<List<TpActionMenuSpec>> buildFamilySpecs(
    WidgetTester tester,
    List<AgentCliSessionRecord> sessions,
  ) async {
    List<TpActionMenuSpec>? specs;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) {
            specs = agentCliFamilyMenuSpecs(context, sessions);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();
    return specs!;
  }

  Future<List<TpActionMenuSpec>> buildSessionSpecs(
    WidgetTester tester,
    AgentCliFamily family,
    List<AgentCliSessionRecord> sessions,
  ) async {
    List<TpActionMenuSpec>? specs;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (context) {
            specs = agentCliSessionMenuSpecs(context, family, sessions);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();
    return specs!;
  }

  testWidgets(
    'chat history searches across families and returns the chosen record',
    (tester) async {
      const records = [
        AgentCliSessionRecord(
          family: AgentCliFamily.claude,
          sessionId: 's1',
          title: 'One',
          filePath: '/one',
        ),
        AgentCliSessionRecord(
          family: AgentCliFamily.codex,
          sessionId: 's2',
          title: 'Two',
          filePath: '/two',
        ),
      ];
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: Scaffold(),
        ),
      );
      final fs = InMemoryFilesystem();
      await fs.writeBytes(
        '/two',
        utf8.encode(
          '{"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Found needle in second workspace"}]}}\n',
        ),
      );
      final selected = pickChatHistory(
        tester.element(find.byType(Scaffold)),
        folders: const [
          (directory: '/one', workspaces: ['Alpha']),
          (directory: '/two', workspaces: ['Beta']),
        ],
        target: RuntimeTarget.local(),
        service: AgentCliSessionService(
          adapters: [_HistoryAdapter(records)],
          resolveContext: (target) async => RuntimeContext(
            target: target,
            filesystem: fs,
            home: '/home',
            cwd: '/one',
            appDataRoot: '/app',
            paths: AppPaths('/app'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('One'), findsOneWidget);
      expect(find.text('Two'), findsNothing);
      await tester.tap(find.text('All workspaces'));
      await tester.pumpAndSettle();
      expect(find.text('Two'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'beta');
      await tester.pump();
      expect(find.text('One'), findsNothing);
      expect(find.text('Two'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'codex');
      await tester.pump();
      expect(find.text('One'), findsNothing);
      expect(find.text('Two'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'needle');
      await tester.pump();
      expect(find.text('Two'), findsNothing);
      await tester.tap(find.text('Search recent message text'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Found needle'), findsOneWidget);
      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();
      final choice = await selected;
      expect(choice?.record, records.last);
      expect(choice?.folder.directory, '/two');
    },
  );

  testWidgets(
    'Enter queues text search while listing and stop cancels only that request',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: Scaffold(),
        ),
      );
      final gate = Completer<void>();
      final fs = InMemoryFilesystem();
      await fs.writeBytes(
        '/one',
        utf8.encode(
          '{"type":"user","message":{"role":"user","content":"queued needle"}}\n',
        ),
      );
      final selected = pickChatHistory(
        tester.element(find.byType(Scaffold)),
        folders: const [
          (directory: '/one', workspaces: ['Alpha']),
        ],
        target: RuntimeTarget.local(),
        service: AgentCliSessionService(
          adapters: [
            _HistoryAdapter(const [
              AgentCliSessionRecord(
                family: AgentCliFamily.claude,
                sessionId: 's1',
                title: 'One',
                filePath: '/one',
              ),
            ]),
          ],
          resolveContext: (target) async {
            await gate.future;
            return RuntimeContext(
              target: target,
              filesystem: fs,
              home: '/home',
              cwd: '/one',
              appDataRoot: '/app',
              paths: AppPaths('/app'),
            );
          },
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(EditableText), 'needle');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text('Stop search'), findsOneWidget);
      await tester.tap(find.text('Stop search'));
      await tester.pump();
      expect(find.text('Search recent message text'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'queued');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('queued needle'), findsOneWidget);
      await tester.tap(find.text('One'));
      await tester.pumpAndSettle();
      expect((await selected)?.folder.directory, '/one');
    },
  );

  group('agentCliFamilyMenuSpecs (first level)', () {
    testWidgets('empty sessions yield one disabled item', (tester) async {
      final specs = await buildFamilySpecs(tester, const []);
      expect(specs, hasLength(1));
      expect(specs.single.isDivider, isFalse);
      expect(specs.single.enabled, isFalse);
      expect(specs.single.value, isNull);
    });

    testWidgets('one row per family with sessions, newest time as subtitle', (
      tester,
    ) async {
      final claude = AgentCliSessionRecord(
        family: AgentCliFamily.claude,
        sessionId: 'claude-1',
        title: 'Claude title',
        updatedAt: DateTime.now().subtract(const Duration(minutes: 2)),
      );
      final codex = const AgentCliSessionRecord(
        family: AgentCliFamily.codex,
        sessionId: 'codex-1',
      );
      final specs = await buildFamilySpecs(tester, [claude, codex]);

      expect(specs, hasLength(2));
      expect(specs[0].value, AgentCliFamily.claude);
      expect(specs[0].label, 'Claude Code');
      expect(specs[0].subtitle, isNotNull);
      expect(specs[0].trailing, isNotNull);
      expect(specs[1].value, AgentCliFamily.codex);
      expect(specs[1].label, 'Codex');
      // Codex record has no updatedAt → no subtitle.
      expect(specs[1].subtitle, isNull);
    });

    testWidgets('families without sessions are omitted', (tester) async {
      final record = const AgentCliSessionRecord(
        family: AgentCliFamily.ohMyPi,
        sessionId: 'omp-1',
        title: '会话标题',
      );
      final specs = await buildFamilySpecs(tester, [record]);
      expect(specs, hasLength(1));
      expect(specs.single.value, AgentCliFamily.ohMyPi);
      expect(specs.single.label, 'Oh My Pi');
    });
  });

  group('agentCliSessionMenuSpecs (second level)', () {
    testWidgets('back row first, then the family sessions newest first', (
      tester,
    ) async {
      final claudeOld = const AgentCliSessionRecord(
        family: AgentCliFamily.claude,
        sessionId: 'claude-old',
      );
      final claudeNew = AgentCliSessionRecord(
        family: AgentCliFamily.claude,
        sessionId: 'claude-new',
        title: 'Claude title',
        updatedAt: DateTime.now().subtract(const Duration(minutes: 2)),
      );
      final codex = const AgentCliSessionRecord(
        family: AgentCliFamily.codex,
        sessionId: 'codex-1',
      );
      final specs = await buildSessionSpecs(tester, AgentCliFamily.claude, [
        claudeNew,
        codex,
        claudeOld,
      ]);

      // Back row + the two claude sessions only.
      expect(specs, hasLength(3));
      expect(specs[0].label, 'All agents');
      expect(specs[0].icon, Icons.arrow_back);
      expect(specs[1].value, claudeNew);
      expect(specs[1].label, 'Claude title');
      expect(specs[1].subtitle, isNotNull);
      expect(specs[2].value, claudeOld);
      expect(specs[2].label, 'claude-old');
      expect(specs[2].subtitle, isNull);
    });

    testWidgets('long session ids are shortened when untitled', (tester) async {
      final record = const AgentCliSessionRecord(
        family: AgentCliFamily.opencode,
        sessionId: 'ses_3497c111effe0k6mWGLkH7qGx2',
      );
      final specs = await buildSessionSpecs(tester, AgentCliFamily.opencode, [
        record,
      ]);
      final label = specs.last.label;
      expect(label, isNotNull);
      expect(label!.startsWith('ses_3497'), isTrue);
      expect(label.endsWith('…'), isTrue);
    });
  });
}
