@Tags(['integration', 'cross-platform'])
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/pairing_client_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/mobile_workbench.dart';
import 'package:teampilot/repositories/pairing_settings_repository.dart';
import 'package:teampilot/services/chat/agent_workspace_inspector.dart';
import 'package:teampilot/services/chat/agent_worktree_creator.dart';
import 'package:teampilot/services/pairing/pairing_client.dart';
import 'package:teampilot/services/pairing/pairing_graph.dart';

class _Mobile extends PairingClientCubit {
  _Mobile(this.graph) : super(settings: InMemoryPairingSettingsRepository()) {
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

  final Map<String, Object?> graph;
  final graphCalls = <Map<String, Object?>>[];

  @override
  Future<Map<String, Object?>> workbench(
    String catalogId,
    String action, [
    Map<String, Object?> args = const {},
  ]) async {
    if (action == 'graph') {
      graphCalls.add(Map<String, Object?>.of(args));
    }
    return graph;
  }
}

Future<void> _git(String dir, String root, List<String> args) async {
  final result = await Process.run('git', [
    '-c',
    'core.hooksPath=$root/no-hooks',
    '-c',
    'commit.gpgSign=false',
    '-c',
    'user.name=Probe',
    '-c',
    'user.email=probe@example.invalid',
    ...args,
  ], workingDirectory: dir);
  expect(result.exitCode, 0, reason: '${result.stderr}');
}

void main() {
  testWidgets(
    'a real conflicting worktree report stays read-only and redacted on phone',
    (tester) async {
      String rootPath = '';
      Map<String, Object?>? preview;
      await tester.runAsync(() async {
        final raw = await Directory.systemTemp.createTemp('tp mobile tree ');
        final root = Directory(await raw.resolveSymbolicLinks());
        rootPath = root.path;
        try {
          final repo = Directory('${root.path}/source repo');
          final parent = Directory('${root.path}/work trees');
          await repo.create(recursive: true);
          await parent.create(recursive: true);
          await _git(repo.path, root.path, ['init', '-q', '-b', 'main']);
          await File('${repo.path}/config.dart').writeAsString('base\n');
          await _git(repo.path, root.path, ['add', 'config.dart']);
          await _git(repo.path, root.path, ['commit', '-qm', 'base']);
          final tree = await AgentWorktreeCreator().create(
            repo.path,
            parent.path,
          );
          await File('${tree.directory}/config.dart').writeAsString('task\n');
          await File('${tree.directory}/test.dart').writeAsString('test\n');
          await _git(tree.directory, root.path, ['add', '.']);
          await _git(tree.directory, root.path, ['commit', '-qm', 'task']);
          await File('${repo.path}/config.dart').writeAsString('source\n');
          await _git(repo.path, root.path, ['commit', '-am', 'source']);
          await File('${tree.directory}/README.md').writeAsString('pending\n');
          await File('${tree.directory}/.env').writeAsString('fixture\n');
          final report = await AgentWorkspaceInspector().inspect(tree);
          expect(report.merge.name, 'conflict');
          expect(report.conflicts, ['config.dart']);
          expect(report.pending, containsAll(['README.md', '.env']));
          final view = pairingWorkspacePreview(tree, report);
          expect(view['branch'], tree.branch);
          expect(view['targetBranch'], 'main');
          expect(view['merge'], 'conflict');
          expect(view['pending'], ['README.md']);
          expect(view['conflicts'], ['config.dart']);
          expect(view['pendingCount'], 2);
          expect(view.toString(), isNot(contains(root.path)));
          expect(view.toString(), isNot(contains('.env')));
          preview = view;
        } finally {
          await root.delete(recursive: true);
        }
      });
      expect(rootPath, isNotEmpty);
      expect(preview, isNotNull);

      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Mobile({
        'ok': true,
        'concurrency': 2,
        'paused': true,
        'running': 0,
        'more': false,
        'workers': [
          {'id': 'p1', 'label': 'Agent A'},
        ],
        'tasks': [
          {
            'id': 't1',
            'title': 'Review changes',
            'prompt': 'probe',
            'dependsOn': const <String>[],
            'workerId': 'p1',
            'status': 'completed',
            'workspace': preview,
            'attempts': const <Map<String, Object?>>[],
          },
        ],
      });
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
      await tester.tap(find.text('Task graph').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Merge conflicts'), findsOneWidget);
      await tester.tap(find.widgetWithText(ExpansionTile, 'Review changes'));
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('mobileWorkspace-t1'));
      expect(card, findsOneWidget);
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining('cached on this computer'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining('Merge conflicts'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.textContaining('Pending: 2')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card,
          matching: find.textContaining('Conflicts: 1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('README.md')),
        findsOneWidget,
      );
      // Listed once under committed changes and once under conflicts.
      expect(
        find.descendant(of: card, matching: find.text('config.dart')),
        findsNWidgets(2),
      );
      expect(find.textContaining('.env'), findsNothing);
      expect(find.textContaining(rootPath), findsNothing);
      expect(
        find.descendant(of: card, matching: find.byType(TpButton)),
        findsNothing,
      );
      expect(client.graphCalls, isNotEmpty);
      expect(client.graphCalls.every((call) => call['op'] == 'state'), isTrue);
    },
  );
}
