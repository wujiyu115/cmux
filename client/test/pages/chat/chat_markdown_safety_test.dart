import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_markdown.dart';
import 'package:teampilot/pages/home_workspace/workspace/chat/chat_markdown_safety.dart';
import 'package:teampilot/theme/app_typography_scale.dart';

Widget _wrap(String source) {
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
      child: Scaffold(
        body: ChatMarkdown(
          source: source,
          style: const TextStyle(fontSize: 14),
        ),
      ),
    ),
  );
}

void main() {
  for (final kind in ['NOTE', 'TIP', 'IMPORTANT', 'WARNING', 'CAUTION']) {
    testWidgets('chat alert $kind text survives', (tester) async {
      await tester.pumpWidget(
        _wrap('> [!$kind]\n> 提醒正文\n\nTrailing paragraph.'),
      );
      expect(tester.takeException(), isNull);
      final text = tester
          .widgetList<RichText>(find.byType(RichText))
          .map((w) => w.text.toPlainText())
          .join(' ');
      expect(text, contains('提醒正文'));
      expect(text, contains('Trailing paragraph.'));
    });
  }
  testWidgets('Chinese chat keeps minimum strut', (tester) async {
    await tester.pumpWidget(_wrap('**中文正文**\n下一行'));
    final paragraphs = tester
        .widgetList<RichText>(find.byType(RichText))
        .where((w) => w.text.toPlainText().contains('中文正文'));
    expect(paragraphs, isNotEmpty);
    for (final p in paragraphs) {
      expect(p.strutStyle?.forceStrutHeight, isNot(true));
    }
  });
  testWidgets('nested inline image still renders alt', (tester) async {
    await tester.pumpWidget(
      _wrap('before **![嵌套图片](https://example.invalid/a.png)** after'),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('嵌套图片'), findsOneWidget);
  });

  group('ChatMarkdownSafety.sanitize', () {
    test('leaves normal markdown untouched', () {
      const source =
          '# Title\n\nSee [docs](https://example.com) and ![shot](data:image/png;base64,AAA).\n\n'
          '```dart\nfinal x = 1;\n```\n\n- item *one*\n- item _two_';
      expect(ChatMarkdownSafety.sanitize(source), same(source));
    });

    test('wraps very long single lines', () {
      final source = 'a' * 20000;
      final sanitized = ChatMarkdownSafety.sanitize(source);
      expect(sanitized.length, greaterThan(source.length));
      final lines = sanitized.split('\n');
      expect(lines.length, greaterThan(10));
      for (final line in lines) {
        expect(line.length, lessThanOrEqualTo(1200));
      }
      expect(sanitized.replaceAll('\n', ''), source);
    });

    test('escapes unclosed bracket runs without changing visible text', () {
      final source = 'start ${'[' * 5000} end';
      final sanitized = ChatMarkdownSafety.sanitize(source);
      expect(sanitized, isNot(contains('[[[[')));
      expect(sanitized, contains(r'\['));
      expect(sanitized.replaceAll(r'\', '').replaceAll('\n', ''), source);
    });

    test('escapes excessive emphasis and backticks', () {
      final emphasis = '*a*${'*' * 300}';
      final sanitizedEmphasis = ChatMarkdownSafety.sanitize(emphasis);
      expect(sanitizedEmphasis, contains(r'\*'));
      expect(sanitizedEmphasis.replaceAll(r'\', ''), emphasis);

      final ticks = '`${'x' * 10}${'`' * 300}';
      final sanitizedTicks = ChatMarkdownSafety.sanitize(ticks);
      expect(sanitizedTicks, contains(r'\`'));
      expect(sanitizedTicks.replaceAll(r'\', ''), ticks);
    });

    test('keeps fenced code blocks byte-identical', () {
      final longCode = 'x' * 20000;
      final source = '```text\n$longCode\n```';
      expect(ChatMarkdownSafety.sanitize(source), same(source));
    });
  });

  group('ChatMarkdown', () {
    testWidgets('renders links, inline data image and code block normally', (
      tester,
    ) async {
      const source =
          'See [docs](https://example.com) inline.\n\n'
          '![shot](data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==)\n\n'
          '```dart\nfinal x = 1;\n```';
      await tester.pumpWidget(_wrap(source));
      await tester.pump();
      expect(find.byType(MarkdownBody), findsOneWidget);
      expect(find.textContaining('docs', findRichText: true), findsOneWidget);
      expect(find.byTooltip('Copy code'), findsOneWidget);
    });

    testWidgets('renders pathological long line and unclosed brackets', (
      tester,
    ) async {
      final longLine = 'w' * 150000;
      final unclosed = '${'[' * 15000} ${'(' * 15000}';
      await tester.pumpWidget(_wrap('$longLine\n\n$unclosed'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(SelectionArea), findsWidgets);
    });
  });
}
