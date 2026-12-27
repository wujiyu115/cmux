import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../cubits/mobile_toolbar_cubit.dart';
import '../../../l10n/l10n_extensions.dart';
import '../../../models/toolbar_key.dart';
import '../../../theme/app_fonts.dart';
import '../../../utils/ui/app_keys.dart';
import '../mobile_layout.dart';
import '../pairing_nav_bar.dart';
import 'mobile_toolbar_labels.dart';

/// Lets the user decide which key groups the toolbar shows and in what order.
///
/// A phone bar only fits a handful of groups, so ordering *is* the feature: drag
/// the groups you use to the top and raise the visible count until the bar is as
/// busy as you like.
class MobileToolbarCustomizePage extends StatelessWidget {
  const MobileToolbarCustomizePage({super.key});

  /// Route helper so callers cannot forget to re-provide the cubit across the
  /// route boundary.
  static Route<void> route(MobileToolbarCubit cubit) => MaterialPageRoute(
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: const MobileToolbarCustomizePage(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    final cubit = context.read<MobileToolbarCubit>();
    return Scaffold(
      key: AppKeys.mobileToolbarCustomizePage,
      body: SafeArea(
        bottom: false,
        child: BlocBuilder<MobileToolbarCubit, MobileToolbarState>(
          builder: (context, state) {
            final groupCount = state.groupOrder.length;
            return Column(
              children: [
                PairingNavBar.large(
                  title: l10n.mobileToolbarCustomize,
                  onBack: () => Navigator.of(context).maybePop(),
                  trailing: PairingNavAction(
                    key: AppKeys.mobileToolbarResetButton,
                    icon: Icons.restart_alt,
                    tooltip: l10n.mobileToolbarReset,
                    onTap: cubit.resetLayout,
                  ),
                ),
                Padding(
                  padding: MobileLayout.pagePadding,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.mobileToolbarVisibleGroups(
                            state.visibleGroupCount,
                          ),
                          style: styles.mdMedium,
                        ),
                      ),
                      // Tooltips preview the resulting count, so they must clamp the
                      // same way the cubit does or the buttons promise "0" and "17".
                      TpIconButton(
                        icon: Icons.remove,
                        tooltip: l10n.mobileToolbarVisibleGroups(
                          (state.visibleGroupCount - 1).clamp(1, groupCount),
                        ),
                        onTap: () => cubit.setVisibleGroupCount(
                          state.visibleGroupCount - 1,
                        ),
                      ),
                      SizedBox(width: MobileLayout.gap),
                      TpIconButton(
                        icon: Icons.add,
                        tooltip: l10n.mobileToolbarVisibleGroups(
                          (state.visibleGroupCount + 1).clamp(1, groupCount),
                        ),
                        onTap: () => cubit.setVisibleGroupCount(
                          state.visibleGroupCount + 1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (state.mostUsedKeys.isNotEmpty)
                  _MostUsed(keys: state.mostUsedKeys.take(8).toList()),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MobileLayout.gutter,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.mobileToolbarReorderHint,
                      style: styles.sm,
                    ),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.symmetric(
                      vertical: MobileLayout.gap,
                    ),
                    itemCount: state.groupOrder.length,
                    onReorder: (oldIndex, newIndex) => cubit.reorderGroups(
                      oldIndex,
                      // ReorderableListView reports the insertion index, which sits
                      // one too high for a downward drag; the cubit wants a
                      // post-removal index.
                      newIndex > oldIndex ? newIndex - 1 : newIndex,
                    ),
                    itemBuilder: (context, index) {
                      final id = state.groupOrder[index];
                      final group = toolbarGroupById(id);
                      final visible = index < state.visibleGroupCount;
                      final cs = Theme.of(context).colorScheme;
                      final preview = group?.keys
                          .map((k) => k.label)
                          .join('  ');
                      return Padding(
                        key: AppKeys.mobileToolbarGroupTile(id),
                        padding: const EdgeInsets.symmetric(
                          horizontal: MobileLayout.gutter,
                          vertical: MobileLayout.gap,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: MobileLayout.row - MobileLayout.gap * 2,
                          ),
                          child: Row(
                            children: [
                              // Display-only: visibility is driven by the count
                              // stepper (index < visibleGroupCount), not a per-row
                              // toggle. The amber-vs-grey eye mirrors that state.
                              Icon(
                                visible
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                                size: context.tpIconSizes.lg,
                                color: visible
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                              const SizedBox(width: MobileLayout.gap),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      toolbarGroupLabel(id, l10n),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (preview != null &&
                                        preview.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        preview,
                                        // Prototype `.keyrow .kpreview`: mono 15.
                                        style: appMonoTextStyle(
                                          context,
                                          fontSize: 15,
                                          color: cs.onSurfaceVariant,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: MobileLayout.smallGap),
                              ReorderableDragStartListener(
                                index: index,
                                child: Icon(
                                  Icons.drag_handle,
                                  size: 22,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The keys this user actually presses, so reordering is informed by data rather
/// than by guessing.
class _MostUsed extends StatelessWidget {
  const _MostUsed({required this.keys});

  final List<ToolbarKey> keys;

  @override
  Widget build(BuildContext context) {
    final styles = TpTextStyles.of(context);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        MobileLayout.gutter,
        0,
        MobileLayout.gutter,
        MobileLayout.sectionGap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.mobileToolbarMostUsed, style: styles.mdMedium),
          const SizedBox(height: MobileLayout.smallGap),
          Wrap(
            spacing: MobileLayout.smallGap,
            runSpacing: MobileLayout.smallGap,
            children: [
              for (final key in keys)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(MobileLayout.smallGap),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: MobileLayout.smallGap,
                      vertical: 4,
                    ),
                    child: Text(key.label, style: styles.smMedium),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
