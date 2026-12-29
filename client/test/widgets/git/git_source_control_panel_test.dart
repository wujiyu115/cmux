import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/git_cubit.dart';
import 'package:teampilot/cubits/layout_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/git_status.dart';
import 'package:teampilot/services/git/git_repo_store.dart';
import 'package:teampilot/services/git/git_service.dart';
import 'package:teampilot/services/storage/app_storage.dart';
import 'package:teampilot/theme/app_theme.dart';
import 'package:teampilot/widgets/git/git_source_control_panel.dart';
import 'package:teampilot/widgets/git/git_combined_review_dialog.dart';

import '../../support/post_frame_test_harness.dart';

class _Repo extends GitService {
  @override
  Future<bool> get isAvailable async => true;
  @override
  Future<GitRepoStatus> status(String dir) async => const GitRepoStatus(
    isRepository: true,
    branch: 'feature/mobile-source-control',
    upstream: 'origin/feature/mobile-source-control',
    ahead: 2,
    staged: [
      GitFileChange(
        path: 'lib/main.dart',
        kind: GitChangeKind.modified,
        staged: true,
      ),
    ],
    unstaged: [
      GitFileChange(
        path: 'lib/main.dart',
        kind: GitChangeKind.modified,
        staged: false,
      ),
      GitFileChange(
        path: 'test/main_test.dart',
        kind: GitChangeKind.untracked,
        staged: false,
      ),
    ],
  );
  @override
  Future<String> diff(
    String dir,
    GitFileChange change, {
    bool ignoreWhitespace = false,
    bool fullContext = false,
  }) async =>
      '--- a/lib/main.dart\n+++ b/lib/main.dart\n@@ -1 +1 @@\n-before\n+after\n';
}

void main() {
  setUp(setUpTestAppStorage);
  tearDown(tearDownTestAppStorage);
  for (final locale in ['en', 'zh']) {
    testWidgets(
      'narrow $locale desktop sidebar opens review and preserves the draft',
      (tester) async {
        final layout = LayoutCubit();
        addTearDown(layout.close);
        final repo = GitRepoStore(
          cubitFactory: (path, _) =>
              GitCubit(service: _Repo())..setRepoRoot(path),
        );
        addTearDown(repo.dispose);
        final context = AppStorage.context;
        final theme = buildDarkTheme();
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: theme,
            home: Scaffold(
              body: TpTheme(
                data: TpThemeData.fromColorScheme(theme.colorScheme, scale: 1),
                child: RepositoryProvider.value(
                  value: repo,
                  child: BlocProvider.value(
                    value: layout,
                    child: SizedBox(
                      width: 248,
                      height: 480,
                      child: GitSourceControlPanel(
                        roots: [context.cwd],
                        workContext: context,
                        workspaceId: 'test',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final field = find.descendant(
          of: find.byKey(const Key('scm-commit-message')),
          matching: find.byType(EditableText),
        );
        expect(find.byKey(const Key('scm-suggest-message')), findsOneWidget);
        await tester.enterText(field, 'review draft');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('scm-review-changes')));
        await tester.pumpAndSettle();
        expect(find.byType(GitCombinedReviewDialog), findsOneWidget);
        expect(find.byIcon(Icons.playlist_add_check), findsNWidgets(2));
        await tester.tap(find.byIcon(Icons.close_rounded).first);
        await tester.pumpAndSettle();
        expect(find.text('review draft'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
