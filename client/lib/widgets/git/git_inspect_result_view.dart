// Readable rendering of a parsed read-only AI code review.
//
// Sections render as titled groups; bullets, numbered findings, paragraphs and
// fenced code blocks stay visually distinct. Text is selectable so the user can
// grab a snippet without using the copy button.

import 'package:flutter/material.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/git/git_inspect_review.dart';

/// Structured view of a [GitInspectReview]. Pure presentation.
class GitInspectResultView extends StatelessWidget {
  const GitInspectResultView({super.key, required this.review});

  final GitInspectReview review;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ts = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    if (review.isEmpty) {
      return Text(
        l10n.scmInspectNoFindings,
        style: ts.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      );
    }
    final children = <Widget>[];
    for (var i = 0; i < review.sections.length; i++) {
      final section = review.sections[i];
      if (i > 0) children.add(const SizedBox(height: 14));
      final title = section.title;
      if (title != null && title.isNotEmpty) {
        children.add(
          Text(
            title,
            style: ts.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        );
        if (section.blocks.isNotEmpty) children.add(const SizedBox(height: 6));
      }
      for (var j = 0; j < section.blocks.length; j++) {
        final block = section.blocks[j];
        if (j > 0) children.add(const SizedBox(height: 6));
        children.add(_block(context, block));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _block(BuildContext context, GitInspectBlock block) {
    final ts = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final style = ts.bodySmall?.copyWith(height: 1.4);
    switch (block.kind) {
      case GitInspectBlockKind.bullet:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1, right: 6),
              child: Text(
                '•',
                style: style?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            Expanded(child: SelectableText(block.text, style: style)),
          ],
        );
      case GitInspectBlockKind.numbered:
        return Padding(
          padding: const EdgeInsets.only(left: 2),
          child: SelectableText(block.text, style: style),
        );
      case GitInspectBlockKind.code:
        return Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SelectableText(
              block.text,
              style: ts.bodySmall?.copyWith(
                fontFamily: 'monospace',
                height: 1.35,
              ),
            ),
          ),
        );
      case GitInspectBlockKind.paragraph:
        return SelectableText(block.text, style: style);
    }
  }
}
