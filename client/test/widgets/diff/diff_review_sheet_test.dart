import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/chat/chat_review.dart';
import 'package:teampilot/widgets/diff/diff_review_sheet.dart';

import '../../support/post_frame_test_harness.dart';

const _diffV1 = '''diff --git a/lib/a.dart b/lib/a.dart
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -1,4 +1,5 @@
 line1
 line2
-oldLine3
+newLine3
 line4
''';

const _diffV2 = '''diff --git a/lib/a.dart b/lib/a.dart
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -1,4 +1,5 @@
 line1
 line2
-oldLine3
+rewrittenLine3
 line4
''';

void main() {
  setUpAll(setUpTestAppStorage);
  tearDownAll(tearDownTestAppStorage);

  setUp(() {
    ChatReviewStores.reset();
    ChatReviewDrafts.instance.unregister('pane-a');
    ChatReviewDrafts.instance.unregister('pane-b');
  });

  Future<void> pump(
    WidgetTester tester,
    Future<String?> Function() loadDiff,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: DiffReviewSheet(
            workspaceId: 'ws-1',
            path: 'lib/a.dart',
            loadDiff: loadDiff,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('single-line note merges into the editable draft', (
    tester,
  ) async {
    final inbox = <String>[];
    ChatReviewDrafts.instance.register(
      ChatReviewTarget(
        workspaceId: 'ws-1',
        paneId: 'pane-a',
        label: 'Chat A',
        applyDraft: inbox.add,
      ),
    );
    await pump(tester, () async => _diffV1);

    await tester.tap(find.text('newLine3'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'rename please');
    await tester.pump();
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();

    final draft = tester
        .widgetList<TextField>(find.byType(TextField))
        .last
        .controller!
        .text;
    expect(draft, contains('### lib/a.dart'));
    expect(draft, contains('right:3-3'));
    expect(draft, contains('comment: rename please'));

    await tester.tap(find.text('Send to chat'));
    await tester.pumpAndSettle();
    expect(inbox, hasLength(1));
    expect(inbox.single, contains('right:3-3'));
  });

  testWidgets('picks the matching desktop target, not another workspace', (
    tester,
  ) async {
    final inbox = <String>[];
    ChatReviewDrafts.instance.register(
      ChatReviewTarget(
        workspaceId: 'ws-1',
        paneId: 'pane-a',
        label: 'Chat A',
        applyDraft: inbox.add,
      ),
    );
    ChatReviewDrafts.instance.register(
      ChatReviewTarget(
        workspaceId: 'ws-2',
        paneId: 'pane-b',
        label: 'Chat B',
        applyDraft: (_) => fail('other workspace target must not be used'),
      ),
    );
    await pump(tester, () async => _diffV1);
    expect(find.text('Chat B'), findsNothing);
    expect(find.text('Chat A'), findsOneWidget);
  });

  testWidgets('reload rejects a note whose line changed', (tester) async {
    var current = _diffV1;
    await pump(tester, () async => current);

    await tester.tap(find.text('newLine3'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'rename please');
    await tester.pump();
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();

    current = _diffV2;
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();

    expect(find.textContaining('Anchor lines changed'), findsOneWidget);
    final draft = tester
        .widgetList<TextField>(find.byType(TextField))
        .last
        .controller!
        .text;
    expect(draft, isEmpty);
  });
}
