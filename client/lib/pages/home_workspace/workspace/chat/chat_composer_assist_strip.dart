import 'package:flutter/material.dart';

/// Stable keys for widget tests, shared with the composer assist entry point.
const Key chatComposerAssistTemplatesToggleKey = ValueKey(
  'chat-composer-assist-templates-toggle',
);
const Key chatComposerAssistTemplatesPanelKey = ValueKey(
  'chat-composer-assist-templates-panel',
);
const Key chatComposerAssistNewTemplateKey = ValueKey(
  'chat-composer-assist-template-new',
);

Key chatComposerAssistCandidateKey(String value) =>
    ValueKey('chat-composer-assist-candidate-$value');

Key chatComposerAssistTemplateRowKey(String idOrTitle) =>
    ValueKey('chat-composer-assist-template-$idOrTitle');

/// Height of the compact strip rendered above the composer input.
const double chatComposerAssistStripHeight = 32;

/// Horizontal chip list of `@` / `/` candidates.
///
/// Purely a tap surface: it never takes keyboard focus and never intercepts
/// key events, so typing continues into the composer while it is visible.
class ChatComposerAssistStrip extends StatelessWidget {
  const ChatComposerAssistStrip({
    super.key,
    required this.candidates,
    required this.onPick,
    required this.foreground,
    this.leading,
    this.trailing,
  });

  final List<String> candidates;
  final ValueChanged<String> onPick;
  final Color foreground;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: chatComposerAssistStripHeight,
      child: Row(
        children: [
          if (leading != null) leading!,
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const ClampingScrollPhysics(),
              child: Row(
                children: [
                  for (final candidate in candidates)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChatComposerAssistChip(
                        key: chatComposerAssistCandidateKey(candidate),
                        label: candidate,
                        foreground: foreground,
                        onTap: () => onPick(candidate),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// Small tappable label used for both candidates and the template entry.
class ChatComposerAssistChip extends StatelessWidget {
  const ChatComposerAssistChip({
    super.key,
    required this.label,
    required this.foreground,
    required this.onTap,
    this.icon,
    this.tooltip,
  });

  final String label;
  final Color foreground;
  final VoidCallback onTap;
  final IconData? icon;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground.withValues(alpha: 0.75)),
            const SizedBox(width: 4),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.2,
                color: foreground.withValues(alpha: 0.88),
              ),
            ),
          ),
        ],
      ),
    );
    final chip = Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        canRequestFocus: false,
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: foreground.withValues(alpha: 0.18)),
            color: foreground.withValues(alpha: 0.05),
          ),
          child: content,
        ),
      ),
    );
    if (tooltip == null) return chip;
    return Tooltip(message: tooltip!, child: chip);
  }
}
