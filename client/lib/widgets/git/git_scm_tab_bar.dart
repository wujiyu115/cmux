import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';

/// Pages of the Source Control panel body.
enum ScmPanelTab { local, compare, history }

/// Segmented three-page switcher: Local changes / Branch compare / History.
///
/// Equal-width segments with ellipsizing labels so it stays usable down to a
/// 320dp-wide rail.
class ScmTabBar extends StatelessWidget {
  const ScmTabBar({required this.tab, required this.onChanged, super.key});

  final ScmPanelTab tab;
  final ValueChanged<ScmPanelTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 30,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: _ScmTabSegment(
              key: const Key('scm-tab-local'),
              label: l10n.scmDesktopTabLocal,
              icon: Icons.edit_note_outlined,
              selected: tab == ScmPanelTab.local,
              onTap: () => onChanged(ScmPanelTab.local),
            ),
          ),
          Container(width: 1, height: 14, color: cs.outlineVariant),
          Expanded(
            child: _ScmTabSegment(
              key: const Key('scm-tab-compare'),
              label: l10n.scmDesktopTabCompare,
              icon: Icons.difference_outlined,
              selected: tab == ScmPanelTab.compare,
              onTap: () => onChanged(ScmPanelTab.compare),
            ),
          ),
          Container(width: 1, height: 14, color: cs.outlineVariant),
          Expanded(
            child: _ScmTabSegment(
              key: const Key('scm-tab-history'),
              label: l10n.scmDesktopTabHistory,
              icon: Icons.history,
              selected: tab == ScmPanelTab.history,
              onTap: () => onChanged(ScmPanelTab.history),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScmTabSegment extends StatelessWidget {
  const _ScmTabSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = selected ? cs.onSurface : cs.onSurfaceVariant;
    return Material(
      color: selected
          ? cs.onSurface.withValues(alpha: 0.10)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: cs.onSurface.withValues(alpha: 0.08),
        splashColor: cs.onSurface.withValues(alpha: 0.16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: context.tpIconSizes.sm, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TpTextStyles.of(context).xsSemiboldColored(fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
