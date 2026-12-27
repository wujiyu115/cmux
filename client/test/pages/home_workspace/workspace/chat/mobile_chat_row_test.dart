import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_markdown.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/mobile_chat_row.dart';
import 'package:teampilot/services/chat/chat_transcript_row.dart';

const _fg = Color(0xFFE6E6E6);
const _surface = Color(0xFF101012);

Widget _host(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    theme: ThemeData(useMaterial3: true),
    home: Scaffold(
      backgroundColor: _surface,
      body: Padding(padding: const EdgeInsets.all(12), child: child),
    ),
  );
}

ChatTranscriptRow _row(
  ChatTranscriptRowKind kind, {
  String id = 'r1',
  String text = '',
  String toolName = '',
  String detail = '',
  bool running = false,
  bool failed = false,
  int? durationMs,
}) => ChatTranscriptRow(
  id: id,
  kind: kind,
  text: text,
  toolName: toolName,
  detail: detail,
  running: running,
  failed: failed,
  durationMs: durationMs,
);

Widget _rowHost(
  ChatTranscriptRow row, {
  bool expanded = false,
  VoidCallback? onToggle,
  VoidCallback? onReuse,
  VoidCallback? onReplay,
  Widget? gallery,
}) => _host(
  SizedBox(
    width: 300,
    child: MobileChatRow(
      row: row,
      foreground: _fg,
      expanded: expanded,
      onToggle: onToggle ?? () {},
      onReuse: onReuse,
      onReplay: onReplay,
      gallery: gallery,
    ),
  ),
);

void main() {
  testWidgets('user row: right aligned 85% bubble, 20 radius, 8% fill', (
    tester,
  ) async {
    const message = 'a fairly long user prompt that would like to wrap wide';
    await tester.pumpWidget(
      _rowHost(_row(ChatTranscriptRowKind.user, text: message)),
    );
    await tester.pump();

    final bubble = find.byKey(const ValueKey('mobileChatRow.user.r1'));
    expect(bubble, findsOneWidget);

    final ink = tester.widget<Ink>(
      find.ancestor(of: bubble, matching: find.byType(Ink)).first,
    );
    final decoration = ink.decoration! as BoxDecoration;
    expect(decoration.color, _fg.withValues(alpha: 0.08));
    expect(decoration.borderRadius, BorderRadius.circular(20));
    expect(decoration.border, isNull);

    final size = tester.getSize(bubble);
    expect(size.width, lessThanOrEqualTo(300 * 0.85 + 0.01));
    // Right edge sits on the content edge, not the left.
    final rect = tester.getRect(bubble);
    expect(
      rect.right,
      closeTo(tester.getRect(find.byType(MobileChatRow)).right, 0.01),
    );
    expect(rect.left, greaterThan(0));

    final text = tester.widget<Text>(find.text(message));
    expect(text.style?.fontSize, 16);
    expect(text.style?.height, 1.5);
    expect(text.style?.color, _fg);
  });

  testWidgets('user row keeps short messages hugging content', (tester) async {
    await tester.pumpWidget(
      _rowHost(_row(ChatTranscriptRowKind.user, text: 'hi')),
    );
    await tester.pump();
    final rect = tester.getRect(
      find.byKey(const ValueKey('mobileChatRow.user.r1')),
    );
    expect(rect.width, lessThan(300 * 0.85));
  });

  testWidgets('user row shows gallery above the bubble', (tester) async {
    await tester.pumpWidget(
      _rowHost(
        _row(ChatTranscriptRowKind.user, text: 'look'),
        gallery: const SizedBox(
          key: ValueKey('gallery'),
          height: 40,
          width: 60,
        ),
      ),
    );
    await tester.pump();
    final gallery = tester.getRect(find.byKey(const ValueKey('gallery')));
    final bubble = tester.getRect(
      find.byKey(const ValueKey('mobileChatRow.user.r1')),
    );
    expect(gallery.bottom, lessThanOrEqualTo(bubble.top));
    expect(gallery.right, closeTo(bubble.right, 0.01));
  });

  testWidgets('assistant row is unboxed full-width markdown', (tester) async {
    const message = '**Answer** with some *markdown*';
    await tester.pumpWidget(
      _rowHost(_row(ChatTranscriptRowKind.assistant, text: message)),
    );
    await tester.pump();

    final markdown = find.byType(ChatMarkdown);
    expect(markdown, findsOneWidget);
    final size = tester.getSize(markdown);
    expect(size.width, 300);

    final style = tester.widget<ChatMarkdown>(markdown).style;
    expect(style.fontSize, 16);
    expect(style.height, 1.5);

    // No bubble fill behind assistant prose.
    expect(find.byType(Ink), findsNothing);
  });

  testWidgets('user long press sheet: copy, edit, resend', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    var reused = 0;
    var replayed = 0;
    await tester.pumpWidget(
      _rowHost(
        _row(ChatTranscriptRowKind.user, text: 'reuse me'),
        onReuse: () => reused++,
        onReplay: () => replayed++,
      ),
    );
    await tester.pump();

    await tester.longPress(find.byKey(const ValueKey('mobileChatRow.user.r1')));
    await tester.pumpAndSettle();

    expect(find.text('Copy'), findsOneWidget);
    expect(
      find.text('Edit as a new message (Ctrl/⌘ + ↑ for the last message)'),
      findsOneWidget,
    );
    expect(find.text('Resend text without attachments'), findsOneWidget);
    expect(find.text('Quote in a new message'), findsNothing);

    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied, 'reuse me');
    expect(find.text('Copy'), findsNothing);

    await tester.longPress(find.byKey(const ValueKey('mobileChatRow.user.r1')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Edit as a new message (Ctrl/⌘ + ↑ for the last message)'),
    );
    await tester.pumpAndSettle();
    expect(reused, 1);

    await tester.longPress(find.byKey(const ValueKey('mobileChatRow.user.r1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resend text without attachments'));
    await tester.pumpAndSettle();
    expect(replayed, 1);
  });

  testWidgets('assistant long press sheet: copy, quote', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    var reused = 0;
    await tester.pumpWidget(
      _rowHost(
        _row(ChatTranscriptRowKind.assistant, text: 'quoted answer'),
        onReuse: () => reused++,
      ),
    );
    await tester.pump();

    await tester.longPress(
      find.byKey(const ValueKey('mobileChatRow.assistant.r1')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Quote in a new message'), findsOneWidget);
    expect(find.text('Resend text without attachments'), findsNothing);

    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied, 'quoted answer');

    await tester.longPress(
      find.byKey(const ValueKey('mobileChatRow.assistant.r1')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quote in a new message'));
    await tester.pumpAndSettle();
    expect(reused, 1);
  });

  testWidgets('collapsed tool row: wrench, name, preview, chevron', (
    tester,
  ) async {
    var toggles = 0;
    await tester.pumpWidget(
      _rowHost(
        _row(
          ChatTranscriptRowKind.tool,
          toolName: 'Bash',
          detail: 'npm test',
          text: 'line one\nline two',
        ),
        onToggle: () => toggles++,
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.build_outlined), findsOneWidget);
    expect(find.byIcon(Icons.expand_more), findsOneWidget);

    final head = find.byWidgetPredicate(
      (w) => w is Text && (w.textSpan?.toPlainText().contains('Bash') ?? false),
    );
    expect(head, findsOneWidget);
    final plain = tester.widget<Text>(head).textSpan!.toPlainText();
    expect(plain, contains('npm test'));
    // Detail body stays hidden until expanded.
    expect(find.text('line one\nline two'), findsNothing);

    // One line, ellipsized.
    final rich = tester.widget<Text>(head);
    expect(rich.maxLines, 1);
    expect(rich.overflow, TextOverflow.ellipsis);

    await tester.tap(find.byKey(const ValueKey('mobileChatRow.tool.r1')));
    await tester.pump();
    expect(toggles, 1);
  });

  testWidgets('expanded tool row shows detail body', (tester) async {
    await tester.pumpWidget(
      _rowHost(
        _row(
          ChatTranscriptRowKind.tool,
          toolName: 'Bash',
          detail: 'npm test',
          text: 'line one\nline two',
        ),
        expanded: true,
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.expand_less), findsOneWidget);
    expect(find.text('line one\nline two'), findsOneWidget);
  });

  testWidgets('failed tool row keeps the error marker and shows duration', (
    tester,
  ) async {
    await tester.pumpWidget(
      _rowHost(
        _row(
          ChatTranscriptRowKind.tool,
          toolName: 'Bash',
          detail: 'npm test',
          failed: true,
          durationMs: 65000,
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('1m 5s'), findsOneWidget);
    final rich = find.byWidgetPredicate(
      (w) =>
          w is Text && (w.textSpan?.toPlainText().contains('Failed') ?? false),
    );
    expect(rich, findsOneWidget);
  });

  testWidgets('running tool row pulses its icon without a chevron', (
    tester,
  ) async {
    await tester.pumpWidget(
      _rowHost(
        _row(
          ChatTranscriptRowKind.tool,
          toolName: 'Bash',
          detail: 'npm test',
          running: true,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.build_outlined), findsOneWidget);
    expect(find.byIcon(Icons.expand_more), findsNothing);
  });

  testWidgets('thought row collapses and expands via onToggle', (tester) async {
    var toggles = 0;
    await tester.pumpWidget(
      _rowHost(
        _row(ChatTranscriptRowKind.thought, text: 'hidden reasoning'),
        onToggle: () => toggles++,
      ),
    );
    await tester.pump();

    expect(find.text('Thinking'), findsOneWidget);
    expect(find.text('hidden reasoning'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('mobileChatRow.thought.r1')));
    await tester.pump();
    expect(toggles, 1);

    await tester.pumpWidget(
      _rowHost(
        _row(ChatTranscriptRowKind.thought, text: 'hidden reasoning'),
        expanded: true,
      ),
    );
    await tester.pump();
    expect(find.text('Thinking'), findsOneWidget);
    expect(find.text('hidden reasoning'), findsOneWidget);
  });

  testWidgets('notice row is a centered muted compacted label', (tester) async {
    await tester.pumpWidget(
      _rowHost(_row(ChatTranscriptRowKind.notice, text: 'ignored body')),
    );
    await tester.pump();
    expect(find.text('Context compacted'), findsOneWidget);
    expect(find.text('ignored body'), findsNothing);
    expect(
      find.ancestor(
        of: find.text('Context compacted'),
        matching: find.byType(Center),
      ),
      findsOneWidget,
    );
  });
}
