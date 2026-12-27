import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/cubits/pairing_client_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/mobile_workbench.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';

class _Desktop extends Fake implements PairingClient {
  @override
  Future<PairingPaneDefaults> paneDefaults() async =>
      PairingPaneDefaults.fromWire({
        'agentCli': true,
        'agentModes': {'pi': 'chat', 'codex': 'terminal'},
      });
}

class _Mobile extends PairingClientCubit {
  @override
  final PairingClient client = _Desktop();

  _Mobile() : super(settings: InMemoryPairingSettingsRepository()) {
    emit(
      const PairingClientState(
        phase: PairingClientPhase.mirroring,
        activeCatalogId: 'ws:1',
        workspaces: [
          PairingWorkspaceNode(
            workspaceId: 'w',
            title: 'Demo',
            panes: [
              PairingSessionNode(
                workspaceId: 'w',
                title: 'Shell',
                subtitle: '/repo',
                live: true,
                catalogId: 'ws:1',
              ),
            ],
          ),
        ],
      ),
    );
  }
  final calls = <String>[];
  bool rejectSave = false;
  @override
  Future<Map<String, Object?>> workbench(
    String catalogId,
    String action, [
    Map<String, Object?> args = const {},
  ]) async {
    expect(catalogId, 'ws:1');
    calls.add(action);
    return switch (action) {
      'files' =>
        (args['parts'] as List).isEmpty
            ? {
                'items': [
                  {'name': 'file.dart', 'directory': false},
                ],
              }
            : {'text': 'sample text', 'version': 1},
      'save' => {'saved': !rejectSave},
      'board' => {
        'items': [
          {
            'id': '1',
            'title': 'Agent A',
            'family': 'codex',
            'ready': true,
            'reply': 'agent reply',
          },
        ],
      },
      'dispatch' => {
        'sent': ['1'],
      },
      'git' => {
        'repo': true,
        'branch': 'main',
        'items': [
          {'path': 'a.txt', 'badge': 'M', 'staged': false},
        ],
      },
      'history' => {
        'items': [
          {'title': 'Previous task', 'id': 'id', 'family': 'codex'},
        ],
      },
      _ => {},
    };
  }
}

void main() {
  testWidgets(
    'narrow phone loads panels on demand, previews files and confirms staging',
    (tester) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Mobile();
      addTearDown(client.close);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MobileWorkbench(
            cubit: client,
            catalogId: 'ws:1',
            chat: false,
            supported: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        await tester.tap(find.text(label).first);
        await tester.pumpAndSettle();
      }

      expect(client.calls, isEmpty);
      expect(find.text('Demo'), findsOneWidget);
      await tap('New tab');
      expect(find.text('Use desktop'), findsNothing);
      // The desktop advertises different Pi and Codex defaults.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('mobile-new-tab-agent-codex')),
          matching: find.text('Chat'),
        ),
        findsOneWidget,
      );
      expect(find.text('Plain terminal'), findsOneWidget);
      for (final name in [
        'Codex',
        'Claude Code',
        'Pi',
        'OpenCode',
        'Oh My Pi',
      ]) {
        expect(find.text(name), findsOneWidget);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap('Files');
      await tap('file.dart');
      expect(find.text('sample text'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit file'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'new text');
      client.rejectSave = true;
      await tap('Save');
      expect(find.textContaining('Save failed'), findsOneWidget);
      expect(find.text('new text'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard your unsaved edits?'), findsOneWidget);
      await tap('Cancel');
      expect(find.text('new text'), findsOneWidget);
      client.rejectSave = false;
      await tap('Save');
      expect(client.calls.where((c) => c == 'save'), hasLength(2));
      await tap('History');
      expect(find.text('Previous task'), findsOneWidget);
      await tap('Git');
      expect(find.text('a.txt'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add_circle_outline));
      await tester.pumpAndSettle();
      expect(client.calls, isNot(contains('stage')));
      await tap('Confirm');
      expect(client.calls, contains('stage'));
      await tap('Agents');
      expect(find.text('agent reply'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'test');
      await tester.pump();
      await tester.ensureVisible(find.text('Run in selected chats'));
      await tap('Run in selected chats');
      expect(client.calls, contains('dispatch'));
      expect(tester.takeException(), isNull);
    },
  );
}
