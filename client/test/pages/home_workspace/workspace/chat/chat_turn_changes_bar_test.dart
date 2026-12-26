import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_turn_changes_bar.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';
import 'package:teampilot/services/chat/chat_turn_changes.dart';
import 'package:teampilot/services/chat/chat_turn_changes_controller.dart';
import 'package:teampilot/theme/app_typography_scale.dart';

/// No git process: answers with a scripted porcelain body.
class _FakeLoader implements GitTurnChangesLoader {
  _FakeLoader(this.status);
  String status;
  int statusCalls = 0;

  @override
  Future<String?> repoRoot(String directory) async => '/repo';

  @override
  Future<String> statusPorcelain(String root) async {
    statusCalls++;
    return status;
  }
}

Widget _wrap(Widget child) {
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
        controlScale: AppTypographyScale.standard.multiplier,
      ),
      child: Scaffold(body: child),
    ),
  );
}

const _barWidth = SizedBox(width: 720, child: SizedBox.shrink());

ChatTurnChangeEntry _entry(
  String path, {
  GitChangeKind kind = GitChangeKind.modified,
  bool staged = false,
  bool unstaged = true,
  bool submodule = false,
}) => ChatTurnChangeEntry(
  path: path,
  kind: kind,
  staged: staged,
  unstaged: unstaged,
  submodule: submodule,
);

Widget _bar(
  ValueNotifier<ChatTurnChangesState> state, {
  ValueChanged<ChatTurnChangeEntry>? onOpenEntry,
  VoidCallback? onRefresh,
  VoidCallback? onOpen,
}) => _wrap(
  Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _barWidth,
      ChatTurnChangesBar(
        state: state,
        foreground: Colors.black,
        background: Colors.white,
        onOpenEntry: onOpenEntry,
        onRefresh: onRefresh,
        onOpenSourceControl: onOpen,
      ),
    ],
  ),
);

void main() {
  testWidgets('stays hidden before the first refresh', (tester) async {
    final state = ValueNotifier(const ChatTurnChangesState());
    await tester.pumpWidget(_bar(state));
    expect(find.textContaining('changed'), findsNothing);
    expect(find.text('No file changes'), findsNothing);
  });

  testWidgets('names the turn scope and expands the entry list', (
    tester,
  ) async {
    final state = ValueNotifier(
      const ChatTurnChangesState(
        phase: ChatTurnChangesPhase.ready,
        scope: ChatTurnChangesScope.turn,
        entries: [
          ChatTurnChangeEntry(
            path: 'lib/a.dart',
            kind: GitChangeKind.modified,
            staged: true,
            unstaged: true,
          ),
        ],
        total: 1,
        branch: 'main',
      ),
    );
    ChatTurnChangeEntry? opened;
    await tester.pumpWidget(_bar(state, onOpenEntry: (e) => opened = e));

    expect(find.text('1 changed in this turn'), findsOneWidget);
    expect(find.text('1 staged'), findsOneWidget);
    expect(find.text('1 unstaged'), findsOneWidget);

    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(find.text('lib/a.dart'), findsOneWidget);
    expect(find.text('Partially staged'), findsOneWidget);
    await tester.tap(find.text('lib/a.dart'));
    expect(opened?.path, 'lib/a.dart');

    await tester.tap(find.text('Hide'));
    await tester.pump();
    expect(find.text('lib/a.dart'), findsNothing);
  });

  testWidgets('work tree scope never claims this turn', (tester) async {
    final state = ValueNotifier(
      ChatTurnChangesState(
        phase: ChatTurnChangesPhase.ready,
        scope: ChatTurnChangesScope.worktree,
        entries: [
          _entry('lib/other.dart'),
          _entry('vendor/sub', submodule: true, staged: true, unstaged: false),
          _entry('notes', kind: GitChangeKind.untracked),
        ],
        total: 3,
        branch: 'main',
      ),
    );
    await tester.pumpWidget(_bar(state));

    expect(find.text('3 changed in the work tree'), findsOneWidget);
    expect(find.textContaining('this turn'), findsNothing);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);

    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(find.text('Submodule'), findsOneWidget);
    expect(find.text('Untracked'), findsOneWidget);
  });

  testWidgets('a slow host shows the last good entries plus a hint', (
    tester,
  ) async {
    final state = ValueNotifier(
      ChatTurnChangesState(
        phase: ChatTurnChangesPhase.ready,
        scope: ChatTurnChangesScope.turn,
        entries: [_entry('lib/a.dart')],
        total: 1,
        slow: true,
        branch: 'main',
      ),
    );
    await tester.pumpWidget(_bar(state));
    expect(find.text('1 changed in this turn'), findsOneWidget);
    expect(find.text('Still checking…'), findsOneWidget);
  });

  testWidgets('a failure offers a retry', (tester) async {
    var retried = 0;
    final state = ValueNotifier(
      const ChatTurnChangesState(
        phase: ChatTurnChangesPhase.failed,
        error: 'Connection closed',
      ),
    );
    await tester.pumpWidget(_bar(state, onRefresh: () => retried++));
    expect(find.text("Couldn't check changes"), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(retried, 1);
  });

  testWidgets('a clean work tree reports no changes', (tester) async {
    final state = ValueNotifier(
      const ChatTurnChangesState(
        phase: ChatTurnChangesPhase.ready,
        branch: 'main',
      ),
    );
    await tester.pumpWidget(_bar(state));
    expect(find.text('No file changes'), findsOneWidget);
  });

  testWidgets('truncated lists point at the remaining rows', (tester) async {
    final state = ValueNotifier(
      ChatTurnChangesState(
        phase: ChatTurnChangesPhase.ready,
        scope: ChatTurnChangesScope.turn,
        entries: [for (var i = 0; i < 3; i++) _entry('lib/f$i.dart')],
        total: 9,
        branch: 'main',
      ),
    );
    await tester.pumpWidget(_bar(state));
    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(find.text('+6 more'), findsOneWidget);
  });

  testWidgets('host follows turn boundaries without blocking the first frame', (
    tester,
  ) async {
    final loader = _FakeLoader('# branch.head main\n? lib/a.dart');
    final controller = ChatTurnChangesController(
      hub: ChatTurnChangesHub(),
      targetId: 'local',
      directory: '/repo',
      loader: loader,
    );
    addTearDown(controller.dispose);
    final transcript = ValueNotifier(
      const ChatTranscriptSnapshot(sessionId: 's1'),
    );
    addTearDown(transcript.dispose);

    await tester.pumpWidget(
      _wrap(
        ChatTurnChangesHost(
          controller: controller,
          transcript: transcript,
          foreground: Colors.black,
          background: Colors.white,
        ),
      ),
    );
    expect(loader.statusCalls, 0, reason: 'first frame never waits for git');

    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(loader.statusCalls, 1);
    expect(find.text('1 changed in the work tree'), findsOneWidget);

    transcript.value = const ChatTranscriptSnapshot(
      sessionId: 's1',
      busy: true,
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('changed in'), findsNothing);

    loader.status = '# branch.head main\n? lib/a.dart\n? lib/b.dart';
    transcript.value = const ChatTranscriptSnapshot(sessionId: 's1');
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(controller.state.value.scope, ChatTurnChangesScope.turn);
    expect(find.text('1 changed in this turn'), findsOneWidget);
  });
}
