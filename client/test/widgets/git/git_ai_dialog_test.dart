import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_ai_service.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/theme/app_typography_scale.dart';
import 'package:teampilot/widgets/git/git_ai_dialog.dart';

import '../../support/post_frame_test_harness.dart';

const _stagedDiff =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 1;\n'
    '+final value = 2;\n';

const _otherStagedDiff =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 1;\n'
    '+final value = 3;\n';

/// Never spawns git and never commits.
class _FakeGitService extends GitService {
  String staged = _stagedDiff;
  final List<String> calls = [];
  int commitCalls = 0;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitRepoStatus> status(String dir) async => const GitRepoStatus(
    isRepository: true,
    branch: 'main',
    staged: [
      GitFileChange(
        path: 'lib/a.dart',
        kind: GitChangeKind.modified,
        staged: true,
      ),
    ],
  );

  @override
  Future<List<String>> branches(String dir) async => const ['main'];

  @override
  Future<String> stagedDiff(String dir, {int maxChars = 12000}) async {
    calls.add('stagedDiff');
    return staged;
  }

  @override
  Future<void> commit(String dir, String message) async {
    commitCalls += 1;
    calls.add('commit');
  }
}

class _Call {
  _Call({
    required this.executable,
    required this.arguments,
    required this.stdinText,
  });

  final String executable;
  final List<String> arguments;
  final String stdinText;
}

/// Never spawns a real Pi process.
class _FakeRunner implements GitAiProcessRunner {
  Future<GitAiProcessOutcome> Function(_Call call, GitAiCancelToken token)?
  outcomeBuilder;

  final List<_Call> calls = [];

  @override
  Future<GitAiProcessOutcome> run({
    required String executable,
    required List<String> arguments,
    required String stdinText,
    required Duration timeout,
    required GitAiCancelToken cancelToken,
  }) async {
    final call = _Call(
      executable: executable,
      arguments: arguments,
      stdinText: stdinText,
    );
    calls.add(call);
    final builder = outcomeBuilder;
    if (builder != null) return builder(call, cancelToken);
    return const GitAiProcessOutcome(
      exitCode: 0,
      stdout: 'feat: describe staged change\n',
    );
  }
}

void _installService(_FakeRunner runner) {
  GitAiService.debugOverrideFactory = (git) => GitAiService(
    gitService: git,
    runner: runner,
    piLocator: () async => '/usr/local/bin/pi',
    timeout: const Duration(seconds: 5),
  );
}

Widget _host(GitCubit cubit) {
  final theme = ThemeData.light();
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme,
    home: TpTheme(
      data: TpThemeData.fromColorScheme(
        theme.colorScheme,
        scale: 1.0,
        controlScale: AppTypographyScale.standard.multiplier,
      ),
      child: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showGitAiDialog(context, cubit),
              child: const Text('open-ai'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openDialog(WidgetTester tester, GitCubit cubit) async {
  await tester.pumpWidget(_host(cubit));
  await tester.tap(find.text('open-ai'));
  await tester.pumpAndSettle();
}

List<String?> _previewBlocks(WidgetTester tester) => tester
    .widgetList<SelectableText>(find.byType(SelectableText))
    .map((widget) => widget.data)
    .toList();

void main() {
  late _FakeGitService git;
  late _FakeRunner runner;
  late GitCubit cubit;

  setUpAll(setUpTestAppStorage);
  tearDownAll(tearDownTestAppStorage);

  setUp(() async {
    git = _FakeGitService();
    runner = _FakeRunner();
    _installService(runner);
    cubit = GitCubit(service: git);
    await cubit.setRepoRoot('/repo');
  });

  tearDown(() async {
    GitAiService.debugOverrideFactory = null;
    await cubit.close();
  });

  testWidgets('shows the exact prompt and sends nothing before Generate', (
    tester,
  ) async {
    await _openDialog(tester, cubit);

    expect(find.text('AI commit message'), findsOneWidget);
    expect(find.text('Text sent to the model'), findsOneWidget);
    final blocks = _previewBlocks(tester);
    expect(blocks.length, 2);
    expect(blocks.first, contains('You write git commit messages'));
    expect(blocks.last, contains('+final value = 2;'));
    expect(blocks.last, contains('Staged files:'));
    expect(blocks.last, contains('- lib/a.dart'));
    // The user has not confirmed yet: no process was started.
    expect(runner.calls, isEmpty);
    expect(find.text('Generate'), findsOneWidget);
  });

  testWidgets('edits the generated message and applies it to the draft', (
    tester,
  ) async {
    await _openDialog(tester, cubit);

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();

    expect(runner.calls, hasLength(1));
    expect(runner.calls.single.stdinText, contains('+final value = 2;'));
    expect(runner.calls.single.arguments, contains('--no-tools'));
    expect(
      runner.calls.single.arguments.join(' '),
      isNot(contains('diff --git')),
    );
    expect(find.text('Generated message (editable)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'fix: hand edited message');
    await tester.pump();

    await tester.tap(find.text('Apply to draft'));
    await tester.pumpAndSettle();

    expect(cubit.state.commitMessage, 'fix: hand edited message');
    expect(find.text('Applied to the commit draft.'), findsOneWidget);
    expect(git.commitCalls, 0);
  });

  testWidgets('never silently overwrites a draft edited while open', (
    tester,
  ) async {
    await _openDialog(tester, cubit);
    cubit.setCommitMessage('hand written draft');
    await tester.pump();

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply to draft'));
    await tester.pumpAndSettle();

    expect(find.text('Commit draft changed'), findsOneWidget);
    await tester.tap(find.text('Keep draft'));
    await tester.pumpAndSettle();
    expect(cubit.state.commitMessage, 'hand written draft');

    await tester.tap(find.text('Apply to draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace draft'));
    await tester.pumpAndSettle();
    expect(cubit.state.commitMessage, 'feat: describe staged change');
  });

  testWidgets('rechecks the index after confirming draft replacement', (
    tester,
  ) async {
    await _openDialog(tester, cubit);
    cubit.setCommitMessage('draft to keep');
    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply to draft'));
    await tester.pumpAndSettle();
    git.staged = _otherStagedDiff;
    await tester.tap(find.text('Replace draft'));
    await tester.pumpAndSettle();
    expect(cubit.state.commitMessage, 'draft to keep');
    expect(find.textContaining('Refresh the preview'), findsOneWidget);
  });

  testWidgets('blocks applying when staged content changed', (tester) async {
    runner.outcomeBuilder = (call, token) async {
      git.staged = _otherStagedDiff;
      return const GitAiProcessOutcome(stdout: 'feat: describe staged change');
    };
    await _openDialog(tester, cubit);

    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Staged changes changed. Refresh the preview and generate again.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Apply to draft'));
    await tester.pumpAndSettle();
    expect(cubit.state.commitMessage, isEmpty);
  });

  testWidgets('discards the dialog when the repository root changes', (
    tester,
  ) async {
    await _openDialog(tester, cubit);
    expect(find.text('Generate'), findsOneWidget);

    await cubit.setRepoRoot('/other-repo');
    await tester.pumpAndSettle();

    expect(
      find.text('The repository changed. This dialog is no longer valid.'),
      findsOneWidget,
    );
    expect(find.text('Generate'), findsNothing);
    expect(runner.calls, isEmpty);
  });

  testWidgets('cancelling generation returns to the preview', (tester) async {
    runner.outcomeBuilder = (call, token) {
      final completer = Completer<GitAiProcessOutcome>();
      token.addListener(
        () => completer.complete(const GitAiProcessOutcome(cancelled: true)),
      );
      return completer.future;
    };
    await _openDialog(tester, cubit);

    await tester.tap(find.text('Generate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(runner.calls, hasLength(1));
    expect(find.text('Generating a commit message with Pi…'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Text sent to the model'), findsOneWidget);
    expect(find.text('Generate'), findsOneWidget);
    expect(cubit.state.commitMessage, isEmpty);
  });
}
