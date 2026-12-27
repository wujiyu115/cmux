import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/mobile_chat_tool_run.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

const _fg = Color(0xFFE6E6E6);

Widget _host(Widget child, {bool tickerMode = true}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  theme: ThemeData(useMaterial3: true),
  home: Scaffold(
    body: TickerMode(
      enabled: tickerMode,
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    ),
  ),
);

ChatTranscriptRow _tool(
  String id, {
  String toolName = 'Bash',
  bool running = false,
  bool failed = false,
  DateTime? at,
}) => ChatTranscriptRow(
  id: id,
  kind: ChatTranscriptRowKind.tool,
  toolName: toolName,
  running: running,
  failed: failed,
  at: at,
);

Widget _run({
  required List<ChatTranscriptRow> rows,
  bool expanded = false,
  VoidCallback? onToggle,
  DateTime Function()? now,
  bool tickerMode = true,
}) => _host(
  SizedBox(
    width: 340,
    child: MobileChatToolRun(
      rows: rows,
      expanded: expanded,
      onToggle: onToggle ?? () {},
      foreground: _fg,
      now: now,
      rowBuilder: (context, row, index) =>
          SizedBox(height: 20, child: Text('child ${row.id}')),
    ),
  ),
  tickerMode: tickerMode,
);

Finder _header(String id) => find.byKey(ValueKey('mobileToolRun.$id'));

Text _headerText(WidgetTester tester, String id) => tester.widget<Text>(
  find.descendant(of: _header(id), matching: find.byType(Text)),
);

String _plain(WidgetTester tester, String id) =>
    _headerText(tester, id).textSpan!.toPlainText();

void main() {
  testWidgets('collapsed hides children and header toggles', (tester) async {
    var toggles = 0;
    final rows = [_tool('t1'), _tool('t2')];
    await tester.pumpWidget(_run(rows: rows, onToggle: () => toggles++));

    expect(_header('t1'), findsOneWidget);
    expect(find.text('child t1'), findsNothing);
    expect(find.text('child t2'), findsNothing);
    expect(
      find.descendant(
        of: _header('t1'),
        matching: find.byIcon(Icons.expand_more),
      ),
      findsOneWidget,
    );

    await tester.tap(_header('t1'));
    expect(toggles, 1);
  });

  testWidgets('expanded builds rows with stable keys', (tester) async {
    final rows = [_tool('t1'), _tool('t2', toolName: 'Edit')];
    await tester.pumpWidget(_run(rows: rows, expanded: true));

    expect(find.text('child t1'), findsOneWidget);
    expect(find.text('child t2'), findsOneWidget);
    expect(find.byKey(const ValueKey('mobileToolRunRow.t1')), findsOneWidget);
    expect(find.byKey(const ValueKey('mobileToolRunRow.t2')), findsOneWidget);
    expect(
      find.descendant(
        of: _header('t1'),
        matching: find.byIcon(Icons.expand_less),
      ),
      findsOneWidget,
    );
  });

  testWidgets('live run shows latest tool name and ticking elapsed', (
    tester,
  ) async {
    final start = DateTime(2024, 1, 1, 12);
    var now = start.add(const Duration(seconds: 2));
    final rows = [
      _tool('t1', running: true, at: start),
      _tool('t2', toolName: 'Bash', running: true, at: start),
    ];
    await tester.pumpWidget(_run(rows: rows, now: () => now, expanded: true));

    expect(_plain(tester, 't1'), 'Running Bash · 2s');
    expect(find.byIcon(Icons.terminal), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    now = start.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(_plain(tester, 't1'), 'Running Bash · 3s');

    // Unmount so the periodic timer is cancelled before the test ends.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('running tool without name falls back to generic label', (
    tester,
  ) async {
    final start = DateTime(2024, 1, 1, 12);
    final rows = [_tool('t1', toolName: '  ', running: true, at: start)];
    await tester.pumpWidget(_run(rows: rows, now: () => start));

    expect(_plain(tester, 't1'), 'Running tool');
    // Under a second: elapsed stays hidden.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TickerMode disabled keeps the elapsed frozen with no timer', (
    tester,
  ) async {
    final start = DateTime(2024, 1, 1, 12);
    var now = start.add(const Duration(seconds: 5));
    final rows = [_tool('t1', running: true, at: start)];
    await tester.pumpWidget(
      _run(rows: rows, now: () => now, tickerMode: false),
    );
    expect(_plain(tester, 't1'), 'Running Bash · 5s');

    now = start.add(const Duration(seconds: 9));
    await tester.pump(const Duration(seconds: 2));
    expect(_plain(tester, 't1'), 'Running Bash · 5s');
  });

  testWidgets('settled command run uses command count', (tester) async {
    final rows = [
      _tool('t1', toolName: 'Bash'),
      _tool('t2', toolName: 'Shell'),
    ];
    await tester.pumpWidget(_run(rows: rows));

    expect(_plain(tester, 't1'), 'Ran 2 commands');
    expect(find.byIcon(Icons.build_outlined), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsNothing);
  });

  testWidgets('settled mixed run uses tool count', (tester) async {
    final rows = [_tool('t1', toolName: 'Bash'), _tool('t2', toolName: 'Edit')];
    await tester.pumpWidget(_run(rows: rows));

    expect(_plain(tester, 't1'), 'Ran 2 tools');
  });

  testWidgets('failures show red label and error icon', (tester) async {
    final rows = [
      _tool('t1', toolName: 'Bash'),
      _tool('t2', toolName: 'Exec', failed: true),
    ];
    await tester.pumpWidget(_run(rows: rows));

    expect(_plain(tester, 't1'), 'Ran 2 commands · 1 failed');
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.byIcon(Icons.build_outlined), findsNothing);

    final errorColor = Theme.of(
      tester.element(_header('t1')),
    ).colorScheme.error;
    final spans = (_headerText(tester, 't1').textSpan! as TextSpan).children!
        .cast<TextSpan>();
    final failedSpan = spans.firstWhere((s) => s.text == '1 failed');
    expect(failedSpan.style?.color, errorColor);
  });
}
