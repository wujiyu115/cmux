import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_ai_service.dart';
import 'package:teampilot/services/git/git_command_runner.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/theme/app_typography_scale.dart';
import 'package:teampilot/widgets/git/git_inspect_dialog.dart';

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

const _unstagedDiff =
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final value = 2;\n'
    '+final value = 9;\n';

const _sensitiveStagedDiff =
    'diff --git a/.env b/.env\n'
    '--- a/.env\n'
    '+++ b/.env\n'
    '@@ -1,1 +1,1 @@\n'
    '-OLD=1\n'
    '+NEW=2\n'
    'diff --git a/lib/a.dart b/lib/a.dart\n'
    '--- a/lib/a.dart\n'
    '+++ b/lib/a.dart\n'
    '@@ -1,1 +1,1 @@\n'
    '-final token = 1;\n'
    '+final token = AKIAABCDEFGHIJKLMNOP;\n';

const _reviewReply =
    '## Summary\n'
    '- Extracts the value change.\n'
    '\n'
    '## Issues\n'
    '- High: lib/a.dart keeps a hardcoded value.\n';

class _FakeGitRunner implements GitCommandRunner {
  final List<List<String>> calls = [];
  GitCommandResult result = const GitCommandResult(
    exitCode: 0,
    stdout: _unstagedDiff,
    stderr: '',
  );

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitCommandResult> runInDirectory(String dir, List<String> args) async {
    calls.add(List<String>.of(args));
    return result;
  }
}

/// Never spawns git and never writes.
class _FakeGitService extends GitService {
  _FakeGitService({super.runner});

  String staged = _stagedDiff;
  int writes = 0;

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
  Future<String> stagedDiff(String dir, {int maxChars = 12000}) async => staged;

  @override
  Future<void> stage(String dir, List<String> paths) async => writes += 1;

  @override
  Future<void> commit(String dir, String message) async => writes += 1;
}

class _PiCall {
  _PiCall({
    required this.executable,
    required this.arguments,
    required this.stdinText,
  });

  final String executable;
  final List<String> arguments;
  final String stdinText;
}

/// Never spawns a real Pi process.
class _FakePiRunner implements GitAiProcessRunner {
  Future<GitAiProcessOutcome> Function(_PiCall call, GitAiCancelToken token)?
  outcomeBuilder;

  final List<_PiCall> calls = [];

  @override
  Future<GitAiProcessOutcome> run({
    required String executable,
    required List<String> arguments,
    required String stdinText,
    required Duration timeout,
    required GitAiCancelToken cancelToken,
  }) async {
    final call = _PiCall(
      executable: executable,
      arguments: List<String>.of(arguments),
      stdinText: stdinText,
    );
    calls.add(call);
    final builder = outcomeBuilder;
    if (builder != null) return builder(call, cancelToken);
    return const GitAiProcessOutcome(exitCode: 0, stdout: _reviewReply);
  }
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
              onPressed: () => showGitInspectDialog(context, cubit),
              child: const Text('open-inspect'),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _openDialog(WidgetTester tester, GitCubit cubit) async {
  await tester.pumpWidget(_host(cubit));
  await tester.tap(find.text('open-inspect'));
  await tester.pumpAndSettle();
}

List<String> _selectableTexts(WidgetTester tester) => tester
    .widgetList<SelectableText>(find.byType(SelectableText))
    .map((widget) => widget.data ?? '')
    .toList();

TpButton _button(WidgetTester tester, String label) => tester.widget<TpButton>(
  find.ancestor(of: find.text(label), matching: find.byType(TpButton)),
);

void main() {
  late _FakeGitRunner gitRunner;
  late _FakeGitService git;
  late _FakePiRunner piRunner;
  late GitCubit cubit;
  late List<MethodCall> clipboardCalls;

  setUpAll(setUpTestAppStorage);
  tearDownAll(tearDownTestAppStorage);

  setUp(() async {
    gitRunner = _FakeGitRunner();
    git = _FakeGitService(runner: gitRunner);
    piRunner = _FakePiRunner();
    GitAiService.debugOverrideFactory = (gitService) => GitAiService(
      gitService: gitService,
      runner: piRunner,
      piLocator: () async => '/usr/local/bin/pi',
      timeout: const Duration(seconds: 5),
    );
    cubit = GitCubit(service: git);
    await cubit.setRepoRoot('/repo');
    clipboardCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') clipboardCalls.add(call);
          return null;
        });
  });

  tearDown(() async {
    GitAiService.debugOverrideFactory = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    await cubit.close();
  });

  testWidgets('shows pending text and sends nothing before consent', (
    tester,
  ) async {
    await _openDialog(tester, cubit);

    expect(find.text('AI code review'), findsOneWidget);
    expect(find.text('Text to be sent'), findsOneWidget);
    final blocks = _selectableTexts(tester);
    expect(blocks.first, contains('You review code changes'));
    expect(blocks.last, contains('Review the changes below'));
    expect(blocks.last, contains('Changed files:'));
    expect(blocks.last, contains('+final value = 2;'));
    expect(piRunner.calls, isEmpty);

    expect(_button(tester, 'Start review').onPressed, isNull);
    await tester.tap(find.text('Start review'));
    await tester.pumpAndSettle();
    expect(piRunner.calls, isEmpty);
  });

  testWidgets('consent sends once, result is structured, copy and again', (
    tester,
  ) async {
    await _openDialog(tester, cubit);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(_button(tester, 'Start review').onPressed, isNotNull);

    await tester.tap(find.text('Start review'));
    await tester.pumpAndSettle();

    expect(piRunner.calls, hasLength(1));
    final call = piRunner.calls.single;
    expect(call.arguments, contains('--no-tools'));
    expect(call.arguments.join(' '), isNot(contains('diff --git')));
    expect(call.stdinText, contains('+final value = 2;'));
    expect(git.writes, 0);

    expect(find.text('Review result'), findsOneWidget);
    expect(find.text('Summary'), findsOneWidget);
    expect(find.text('Issues'), findsOneWidget);
    expect(_selectableTexts(tester), contains('Extracts the value change.'));
    expect(
      _selectableTexts(tester),
      contains('High: lib/a.dart keeps a hardcoded value.'),
    );
    expect(find.textContaining('Read-only review'), findsOneWidget);

    await tester.tap(find.text('Copy review'));
    await tester.pumpAndSettle();
    expect(clipboardCalls, hasLength(1));
    expect(
      (clipboardCalls.single.arguments as Map)['text'],
      contains('## Issues'),
    );
    expect(find.text('Review copied.'), findsOneWidget);

    await tester.tap(find.text('Review again'));
    await tester.pumpAndSettle();
    expect(find.text('Text to be sent'), findsOneWidget);
    expect(piRunner.calls, hasLength(1));
    expect(_button(tester, 'Start review').onPressed, isNull);
  });

  testWidgets('stale changes block sending until the preview is refreshed', (
    tester,
  ) async {
    await _openDialog(tester, cubit);
    git.staged = _otherStagedDiff;
    await tester.pump();

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Start review'));
    await tester.pumpAndSettle();

    expect(piRunner.calls, isEmpty);
    expect(
      find.text(
        'The local changes changed. Refresh the preview before sending.',
      ),
      findsOneWidget,
    );
    expect(_button(tester, 'Start review').onPressed, isNull);
    expect(find.text('Refresh preview'), findsOneWidget);

    await tester.tap(find.text('Refresh preview'));
    await tester.pumpAndSettle();
    expect(_selectableTexts(tester).last, contains('+final value = 3;'));
    expect(_button(tester, 'Start review').onPressed, isNull);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Start review'));
    await tester.pumpAndSettle();
    expect(piRunner.calls, hasLength(1));
    expect(piRunner.calls.single.stdinText, contains('+final value = 3;'));
  });

  testWidgets('switches to the unstaged tracked diff and sends it', (
    tester,
  ) async {
    await _openDialog(tester, cubit);

    await tester.tap(find.text('Unstaged changes'));
    await tester.pumpAndSettle();

    expect(gitRunner.calls, hasLength(1));
    expect(gitRunner.calls.single, isNot(contains('--cached')));
    expect(gitRunner.calls.single.first, 'diff');
    expect(_selectableTexts(tester).last, contains('+final value = 9;'));

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Start review'));
    await tester.pumpAndSettle();

    expect(piRunner.calls, hasLength(1));
    expect(piRunner.calls.single.stdinText, contains('+final value = 9;'));
  });

  testWidgets('preview warns about filtered sensitive files and redaction', (
    tester,
  ) async {
    git.staged = _sensitiveStagedDiff;
    await _openDialog(tester, cubit);

    expect(
      find.textContaining('Skipped sensitive files: .env'),
      findsOneWidget,
    );
    expect(
      find.text('Secret-looking lines were redacted before sending.'),
      findsOneWidget,
    );
    final body = _selectableTexts(tester).last;
    expect(body, isNot(contains('+NEW=2')));
    expect(body, isNot(contains('AKIAABCDEFGHIJKLMNOP')));
  });

  testWidgets('cancels a running review and returns to the preview', (
    tester,
  ) async {
    piRunner.outcomeBuilder = (call, token) async {
      final completer = Completer<GitAiProcessOutcome>();
      token.addListener(() {
        if (!completer.isCompleted) {
          completer.complete(const GitAiProcessOutcome(cancelled: true));
        }
      });
      return completer.future;
    };
    await _openDialog(tester, cubit);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Start review'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Reviewing with Pi…'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Text to be sent'), findsOneWidget);
    expect(find.text('Review result'), findsNothing);
    expect(_button(tester, 'Start review').onPressed, isNull);
    expect(piRunner.calls, hasLength(1));
  });

  testWidgets('shows a localized error when Pi must not be started', (
    tester,
  ) async {
    GitAiService.debugOverrideFactory = (gitService) => GitAiService(
      gitService: gitService,
      runner: piRunner,
      piLocator: () async => null,
      timeout: const Duration(seconds: 5),
    );
    await _openDialog(tester, cubit);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Start review'));
    await tester.pumpAndSettle();

    expect(piRunner.calls, isEmpty);
    expect(
      find.text('Pi CLI was not found. Install Pi or add it to PATH.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
  });
}
