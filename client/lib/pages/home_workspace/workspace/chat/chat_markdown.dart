import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import 'chat_inline_image.dart';
import 'chat_markdown_safety.dart';

class ChatMarkdown extends StatelessWidget {
  const ChatMarkdown({super.key, required this.source, required this.style});
  final String source;
  final TextStyle style;
  static final _markup = RegExp(
    r'[`*~\[|_]|^\s*(?:#{1,6} |>|- |\d+\. )',
    multiLine: true,
  );
  @override
  Widget build(BuildContext context) {
    final text = ChatMarkdownSafety.sanitize(source);
    if (!_markup.hasMatch(text)) return SelectableText(text, style: style);
    final code = style.copyWith(
      fontFamily: context.tpFonts.monoFontFamily,
      fontFamilyFallback: context.tpFonts.monoFontFamilyFallback,
    );
    return SelectionArea(
      child: MarkdownBody(
        data: text,
        softLineBreak: true,
        styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
          p: style,
          code: code,
          listBullet: style,
          blockquote: style,
          h1: style.copyWith(
            fontSize: (style.fontSize ?? 14) * 1.45,
            fontWeight: FontWeight.bold,
          ),
          h2: style.copyWith(
            fontSize: (style.fontSize ?? 14) * 1.25,
            fontWeight: FontWeight.bold,
          ),
          h3: style.copyWith(fontWeight: FontWeight.bold),
        ),
        // Agent-generated markup must not fetch URLs or read local files.
        imageBuilder: (uri, title, alt) {
          if (uri.scheme == 'data') {
            return ChatInlineImage(
              data: uri.toString(),
              label: alt ?? title ?? '',
            );
          }
          return Text(alt ?? title ?? uri.toString(), style: style);
        },
        builders: {'pre': _CodeBlock(code)},
      ),
    );
  }
}

class _CodeBlock extends MarkdownElementBuilder {
  _CodeBlock(this.style);
  final TextStyle style;
  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    dynamic element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final text = element.textContent as String;
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(10),
              child: Text.rich(
                highlightChatCode(
                  text,
                  style.copyWith(color: colors.onSurface),
                  colors,
                ),
              ),
            ),
          ),
          TpIconButton(
            icon: Icons.copy_outlined,
            tooltip: context.l10n.chatCopyCode,
            onTap: () => Clipboard.setData(ClipboardData(text: text)),
          ),
        ],
      ),
    );
  }
}

final _tokens = RegExp(
  r'''(//[^\n]*|#[^\n]*)|("(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')|\b(\d+(?:\.\d+)?|true|false|null|None)\b|\b(class|const|final|var|let|function|def|import|from|as|if|else|switch|case|for|while|return|async|await|void|int|String|bool|new|throw|try|catch|fn|pub|export|static|public|private)\b''',
);
TextSpan highlightChatCode(String source, TextStyle style, ColorScheme colors) {
  if (source.length > 32000) return TextSpan(text: source, style: style);
  final spans = <TextSpan>[];
  var offset = 0;
  for (final m in _tokens.allMatches(source)) {
    if (m.start > offset) {
      spans.add(TextSpan(text: source.substring(offset, m.start)));
    }
    spans.add(
      TextSpan(
        text: m[0],
        style: TextStyle(
          color: m[1] != null
              ? colors.outline
              : m[2] != null
              ? colors.tertiary
              : m[3] != null
              ? colors.secondary
              : colors.primary,
          fontWeight: m[4] != null ? FontWeight.bold : null,
        ),
      ),
    );
    offset = m.end;
  }
  spans.add(TextSpan(text: source.substring(offset)));
  return TextSpan(style: style, children: spans);
}
