import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/runtime_target.dart';
import 'package:teampilot/models/workspace_terminal_session_spec.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_transcript_session.dart';
import 'package:teampilot/services/chat/rpc_chat.dart';
import 'package:teampilot/services/terminal/terminal_session.dart';
import 'package:teampilot/services/terminal/workspace_terminal_registry.dart';
import 'package:teampilot/widgets/workspace_terminal/agent_board.dart';

class _Agent extends Mock implements RpcChat {}

void main() {
  testWidgets(
    'board searches current sessions and previews only the selected answer',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final registry = WorkspaceTerminalRegistry();
      final group = registry.groupFor('work');
      addTearDown(registry.disposeAll);
      final agent = _Agent();
      final transcript = ValueNotifier(
        const ChatTranscriptSnapshot(
          family: 'claude',
          controls: ChatControls(ready: true),
          rows: [
            ChatTranscriptRow(
              id: 'user',
              kind: ChatTranscriptRowKind.user,
              text: 'request',
            ),
            ChatTranscriptRow(
              id: 'reply',
              kind: ChatTranscriptRowKind.assistant,
              text: '**Response**',
            ),
          ],
        ),
      );
      when(() => agent.transcript).thenReturn(transcript);
      when(() => agent.directory).thenReturn('/work');
      final entry = group.addEntry(
        cwd: '/work',
        spec: const WorkspaceTerminalLocalSpec('/bin/bash'),
        session: TerminalSession(
          executable: '/bin/bash',
          validateLaunch: false,
          parseExecutable: false,
        ),
        select: true,
      );
      registry.chatTranscripts.register(
        entry.id,
        ChatTranscriptSession(
          paneId: entry.id,
          resolveContext: (_) async => throw StateError('unused'),
          target: () => RuntimeTarget.local(),
          directory: () => '/work',
          startedAt: DateTime.now(),
          rpc: agent,
        ),
      );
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
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: SingleChildScrollView(
              child: AgentBoard(
                group: group,
                registry: registry.chatTranscripts,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('**Response**'), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, 'missing');
      await tester.pumpAndSettle();
      expect(find.text('**Response**'), findsNothing);
      await tester.enterText(find.byType(EditableText).first, 'request');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.article_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy for sharing'));
      await tester.pumpAndSettle();
      expect(copied, '**Response**');
      expect(tester.takeException(), isNull);
    },
  );
}
