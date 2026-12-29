import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';

/// Search field for the grouped git changes list (matches file name or path).
class GitChangeSearchField extends StatelessWidget {
  const GitChangeSearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
    super.key,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: TpInput(
            key: const ValueKey('git-change-search'),
            controller: controller,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.scmListSearchHint,
              prefixIcon: const Icon(Icons.search, size: 16),
            ),
          ),
        ),
        if (controller.text.isNotEmpty)
          TpIconButton(
            key: const ValueKey('git-change-search-clear'),
            icon: Icons.close,
            compact: true,
            size: TpIconButton.kCompactSize,
            tooltip: l10n.scmListSearchClear,
            onTap: onClear,
          ),
      ],
    );
  }
}

/// Batch action bar shown while one or more change rows are selected.
class GitChangeSelectionBar extends StatelessWidget {
  const GitChangeSelectionBar({
    required this.selectedCount,
    required this.onStageSelected,
    required this.onUnstageSelected,
    required this.onDiscardSelected,
    required this.onClearSelection,
    this.busy = false,
    super.key,
  });

  final int selectedCount;
  final bool busy;

  /// Null disables the action (nothing selected needs it).
  final VoidCallback? onStageSelected;
  final VoidCallback? onUnstageSelected;
  final VoidCallback? onDiscardSelected;
  final VoidCallback onClearSelection;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('git-change-selection-bar'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${l10n.scmListSelectedCount} $selectedCount',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TpTextStyles.of(context).xsBoldColored(cs.primary),
            ),
          ),
          TpIconButton(
            key: const ValueKey('git-change-stage-selected'),
            icon: Icons.add,
            compact: true,
            size: TpIconButton.kCompactSize,
            tooltip: l10n.scmListStageSelected,
            enabled: !busy && onStageSelected != null,
            onTap: onStageSelected ?? () {},
          ),
          TpIconButton(
            key: const ValueKey('git-change-unstage-selected'),
            icon: Icons.remove,
            compact: true,
            size: TpIconButton.kCompactSize,
            tooltip: l10n.scmListUnstageSelected,
            enabled: !busy && onUnstageSelected != null,
            onTap: onUnstageSelected ?? () {},
          ),
          TpIconButton(
            key: const ValueKey('git-change-discard-selected'),
            icon: Icons.undo,
            compact: true,
            size: TpIconButton.kCompactSize,
            tooltip: l10n.scmListDiscardSelected,
            enabled: !busy && onDiscardSelected != null,
            onTap: onDiscardSelected ?? () {},
          ),
          TpIconButton(
            key: const ValueKey('git-change-clear-selection'),
            icon: Icons.close,
            compact: true,
            size: TpIconButton.kCompactSize,
            tooltip: l10n.scmListClearSelection,
            onTap: onClearSelection,
          ),
        ],
      ),
    );
  }
}
