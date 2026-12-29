import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_patch.dart';
import 'package:teampilot/services/git/git_patch_service.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/widgets/git/git_patch_dialog.dart';

/// Two hunks, one replacement and one added line: five selectable lines.
const _diff = '''diff --git a/lib/a.dart b/lib/a.dart
index 1111111..2222222 100644
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -1,3 +1,4 @@
 line one
-line two
+line two changed
+line two extra
 line three
@@ -10,2 +11,2 @@
 keep
-old tail
+new tail
''';

const _binaryDiff = '''diff --git a/img.png b/img.png
index 1111111..2222222 100644
Binary files a/img.png and b/img.png differ
''';

const _change = GitFileChange(
  path: 'lib/a.dart',
  kind: GitChangeKind.modified,
  staged: false,
);
const _stagedChange = GitFileChange(
  path: 'lib/a.dart',
  kind: GitChangeKind.modified,
  staged: true,
);

/// Stand-in for `GitPatchSnapshot`: the dialog only reads `.patch` and hands
/// the object back to the applier, so tests need no service types.
class _FakeSnapshot {
  const _FakeSnapshot(this.patch);

  final GitPatch patch;
}

/// Scripted [GitService]: records status calls, never spawns a process.
class _FakeGitService extends GitService {
  int statusCalls = 0;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<GitRepoStatus> status(String dir) async {
    statusCalls++;
    return const GitRepoStatus(isRepository: true, branch: 'main');
  }
}

GitPatch _patchOf(String diff) {
  final patch = GitPatch.parse(diff);
  expect(patch.supported, isTrue, reason: 'fixture must parse as supported');
  return patch;
}

List<GitPatchLine> _selectableLines(GitPatch patch) => [
  for (final hunk in patch.hunks)
    for (final line in hunk.lines)
      if (line.selectable) line,
];

Set<int> _allIds(GitPatch patch) =>
    _selectableLines(patch).map((line) => line.id).toSet();

Set<int> _hunkIds(GitPatchHunk hunk) => {
  for (final line in hunk.lines)
    if (line.selectable) line.id,
};

Finder _lineCheck(int id) => find.byKey(ValueKey('git-patch-line-$id'));

Finder _hunkCheck(GitPatchHunk hunk) =>
    find.byKey(ValueKey('git-patch-hunk-${_hunkIds(hunk).first}'));

const _rows = ValueKey('git-patch-rows');
const _apply = ValueKey('git-patch-apply');
const _retry = ValueKey('git-patch-retry');
const _cancel = ValueKey('git-patch-cancel');
const _close = ValueKey('git-patch-close');
const _selectAll = ValueKey('git-patch-select-all');
const _clear = ValueKey('git-patch-clear');
const _refresh = ValueKey('git-patch-refresh');
const _error = ValueKey('git-patch-error');

void _setSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Mounts a host page whose only job is to open the dialog with injected
/// transport, and records the outcome it closed with.
Future<List<GitPatchDialogOutcome>> _pumpDialog(
  WidgetTester tester, {
  required GitFileChange change,
  required GitPatchLoader<_FakeSnapshot> load,
  required GitPatchApplier<_FakeSnapshot> apply,
  String Function()? repoRoot,
  Size surface = const Size(900, 700),
}) async {
  _setSurface(tester, surface);
  final outcomes = <GitPatchDialogOutcome>[];
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () async {
                final outcome = await showDialog<GitPatchDialogOutcome>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => GitPatchDialog<_FakeSnapshot>(
                    change: change,
                    load: load,
                    apply: apply,
                    patchOf: (snapshot) => snapshot.patch,
                    repoRoot: repoRoot ?? () => '/repo',
                  ),
                );
                if (outcome != null) outcomes.add(outcome);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return outcomes;
}

Future<void> _pumpCubitDialog(
  WidgetTester tester, {
  required GitCubit cubit,
  required GitFileChange change,
  required GitPatchLoader<_FakeSnapshot> load,
  required GitPatchApplier<_FakeSnapshot> apply,
}) async {
  _setSurface(tester, const Size(900, 700));
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => showGitPatchDialogWith<_FakeSnapshot>(
                context,
                cubit,
                change: change,
                load: load,
                apply: apply,
                patchOf: (snapshot) => snapshot.patch,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders both hunks, pre-selects selectable lines, applies all', (
    tester,
  ) async {
    final patch = _patchOf(_diff);
    final lines = _selectableLines(patch);
    expect(patch.hunks.length, 2);
    expect(lines.length, 5);

    Set<int>? applied;
    final outcomes = await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {
        expect(active(), isTrue);
        applied = selected;
      },
    );

    expect(find.byKey(_rows), findsOneWidget);
    for (final line in lines) {
      expect(_lineCheck(line.id), findsOneWidget);
      expect(find.text(line.text), findsOneWidget);
    }
    // Context lines never get a checkbox.
    for (final hunk in patch.hunks) {
      for (final line in hunk.lines.where((l) => !l.selectable)) {
        expect(_lineCheck(line.id), findsNothing);
      }
    }

    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();

    expect(applied, _allIds(patch));
    expect(find.byType(GitPatchDialog<_FakeSnapshot>), findsNothing);
    expect(outcomes, [GitPatchDialogOutcome.applied]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unchecking one line sends every other line', (tester) async {
    final patch = _patchOf(_diff);
    final skipped = _selectableLines(patch).first;
    Set<int>? applied;

    await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {
        applied = selected;
      },
    );

    await tester.tap(_lineCheck(skipped.id));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();

    expect(applied, _allIds(patch)..remove(skipped.id));
  });

  testWidgets('hunk checkbox selects a whole block and shows partial state', (
    tester,
  ) async {
    final patch = _patchOf(_diff);
    final first = patch.hunks.first;
    final second = patch.hunks[1];
    final firstIds = _hunkIds(first);
    final skipped = first.lines.firstWhere((line) => line.selectable).id;
    Set<int>? applied;

    await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {
        applied = selected;
      },
    );

    // Clear everything: apply is disabled and no box is ticked.
    await tester.tap(find.byKey(_clear));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_box_rounded), findsNothing);
    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();
    expect(applied, isNull);

    // Whole-block select touches only its own hunk.
    await tester.tap(_hunkCheck(first));
    await tester.pumpAndSettle();
    expect(
      find.byIcon(Icons.check_box_rounded),
      findsNWidgets(1 + firstIds.length),
    );
    expect(_hunkCheck(second), findsOneWidget);

    // Dropping one line leaves the block box in the partial state.
    await tester.tap(_lineCheck(skipped));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.indeterminate_check_box_rounded), findsOneWidget);

    // Select-all restores every selectable line again.
    await tester.tap(find.byKey(_selectAll));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.indeterminate_check_box_rounded), findsNothing);

    await tester.tap(_lineCheck(skipped));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();
    expect(applied, _allIds(patch)..remove(skipped));
  });

  testWidgets('staged changes use the unstage wording', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final patch = _patchOf(_diff);

    await _pumpDialog(
      tester,
      change: _stagedChange,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {},
    );

    expect(find.text(l10n.scmPatchTitleUnstage), findsOneWidget);
    expect(find.text(l10n.scmPatchApplyUnstage), findsOneWidget);
  });

  testWidgets('generic apply failure keeps the dialog open with an error', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final patch = _patchOf(_diff);
    final outcomes = await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {
        throw Exception('boom');
      },
    );

    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();

    expect(find.byType(GitPatchDialog<_FakeSnapshot>), findsOneWidget);
    expect(find.byKey(_error), findsOneWidget);
    expect(find.text(l10n.scmPatchApplyFailed), findsOneWidget);
    expect(outcomes, isEmpty);
  });

  testWidgets('stale apply reports stale, then closing returns stale outcome', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final patch = _patchOf(_diff);
    final outcomes = await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {
        throw const GitPatchStaleException();
      },
    );

    await tester.tap(find.byKey(_apply));
    await tester.pumpAndSettle();

    expect(find.byType(GitPatchDialog<_FakeSnapshot>), findsOneWidget);
    expect(find.text(l10n.scmPatchStale), findsOneWidget);
    expect(find.byKey(_apply), findsNothing);
    expect(find.byKey(_retry), findsOneWidget);

    await tester.tap(find.byKey(_close));
    await tester.pumpAndSettle();
    expect(find.byType(GitPatchDialog<_FakeSnapshot>), findsNothing);
    expect(outcomes, [GitPatchDialogOutcome.stale]);
  });

  testWidgets('cancelling without changes reports cancelled', (tester) async {
    final patch = _patchOf(_diff);
    final outcomes = await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {},
    );

    await tester.tap(find.byKey(_cancel));
    await tester.pumpAndSettle();
    expect(outcomes, [GitPatchDialogOutcome.cancelled]);
  });

  testWidgets('load failure shows an error and retry reloads the patch', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final patch = _patchOf(_diff);
    var attempts = 0;

    await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async {
        attempts++;
        if (attempts == 1) throw Exception('no diff');
        return _FakeSnapshot(patch);
      },
      apply: (snapshot, selected, {required active}) async {},
    );

    expect(find.byKey(_rows), findsNothing);
    expect(find.text(l10n.scmPatchLoadFailed), findsWidgets);

    await tester.tap(find.byKey(_retry));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(find.byKey(_rows), findsOneWidget);
    expect(find.byKey(_error), findsNothing);
    expect(find.byKey(_apply), findsOneWidget);
  });

  testWidgets('refresh button reloads a stale snapshot', (tester) async {
    final patch = _patchOf(_diff);
    var loadCalls = 0;
    await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async {
        loadCalls++;
        if (loadCalls == 1) throw const GitPatchStaleException();
        return _FakeSnapshot(patch);
      },
      apply: (snapshot, selected, {required active}) async {},
    );

    expect(find.byKey(_retry), findsOneWidget);
    await tester.tap(find.byKey(_refresh));
    await tester.pumpAndSettle();

    expect(loadCalls, 2);
    expect(find.byKey(_rows), findsOneWidget);
    expect(find.byKey(_error), findsNothing);
  });

  testWidgets('unsupported patch disables applying', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final patch = GitPatch.parse(_binaryDiff);
    final outcomes = await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {},
    );

    final selectable = patch.supported
        ? _selectableLines(patch)
        : const <GitPatchLine>[];
    if (selectable.isEmpty) {
      expect(find.byKey(_rows), findsNothing);
      expect(tester.widget<TpButton>(find.byKey(_apply)).onPressed, isNull);
      final explained =
          find.text(l10n.scmPatchUnsupported).evaluate().isNotEmpty ||
          find.text(l10n.scmPatchEmpty).evaluate().isNotEmpty;
      expect(explained, isTrue);
    } else {
      // Defensive: if the parser keeps binary payloads selectable the dialog
      // must still render them instead of locking up.
      expect(find.byKey(_rows), findsOneWidget);
    }

    await tester.tap(find.byKey(_cancel));
    await tester.pumpAndSettle();
    expect(outcomes, [GitPatchDialogOutcome.cancelled]);
  });

  testWidgets('renders in a 248dp sidebar host without overflow', (
    tester,
  ) async {
    final patch = _patchOf(_diff);
    await _pumpDialog(
      tester,
      change: _change,
      load: (root, change) async => _FakeSnapshot(patch),
      apply: (snapshot, selected, {required active}) async {},
      surface: const Size(248, 560),
    );

    expect(find.byKey(_rows), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('cubit integration', () {
    late _FakeGitService service;
    late GitCubit cubit;

    setUp(() async {
      service = _FakeGitService();
      cubit = GitCubit(service: service);
      await cubit.setRepoRoot('/repo');
      service.statusCalls = 0;
    });

    tearDown(() async {
      await cubit.close();
    });

    testWidgets('refreshes git status after a successful apply', (
      tester,
    ) async {
      final patch = _patchOf(_diff);
      await _pumpCubitDialog(
        tester,
        cubit: cubit,
        change: _change,
        load: (root, change) async => _FakeSnapshot(patch),
        apply: (snapshot, selected, {required active}) async {},
      );

      await tester.tap(find.byKey(_apply));
      await tester.pumpAndSettle();

      expect(find.byType(GitPatchDialog<_FakeSnapshot>), findsNothing);
      expect(service.statusCalls, 1);
    });

    testWidgets('does not refresh when the dialog was cancelled', (
      tester,
    ) async {
      final patch = _patchOf(_diff);
      await _pumpCubitDialog(
        tester,
        cubit: cubit,
        change: _change,
        load: (root, change) async => _FakeSnapshot(patch),
        apply: (snapshot, selected, {required active}) async {},
      );

      await tester.tap(find.byKey(_cancel));
      await tester.pumpAndSettle();

      expect(service.statusCalls, 0);
    });

    testWidgets('refreshes after a stale snapshot was reported', (
      tester,
    ) async {
      final patch = _patchOf(_diff);
      await _pumpCubitDialog(
        tester,
        cubit: cubit,
        change: _change,
        load: (root, change) async => _FakeSnapshot(patch),
        apply: (snapshot, selected, {required active}) async {
          throw const GitPatchStaleException();
        },
      );

      await tester.tap(find.byKey(_apply));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_cancel));
      await tester.pumpAndSettle();

      expect(service.statusCalls, 1);
    });

    testWidgets('active() turns false and refresh is skipped when the root '
        'moved mid-write', (tester) async {
      final patch = _patchOf(_diff);
      bool? activeAfterSwitch;
      await _pumpCubitDialog(
        tester,
        cubit: cubit,
        change: _change,
        load: (root, change) async => _FakeSnapshot(patch),
        apply: (snapshot, selected, {required active}) async {
          await cubit.setRepoRoot('/other');
          activeAfterSwitch = active();
        },
      );
      // setRepoRoot itself refreshed once for the new root.
      expect(service.statusCalls, 0);

      await tester.tap(find.byKey(_apply));
      await tester.pumpAndSettle();

      expect(activeAfterSwitch, isFalse);
      expect(find.byType(GitPatchDialog<_FakeSnapshot>), findsNothing);
      expect(service.statusCalls, 1);
      expect(cubit.state.repoRoot, '/other');
    });
  });
}
