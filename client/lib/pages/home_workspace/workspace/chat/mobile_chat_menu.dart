import 'package:flutter/material.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../pairing/mobile_layout.dart';

/// Local actions use the same suggestion list as agent-supplied commands.
typedef ChatShortcut = ({String label, VoidCallback run});
typedef MobileChatOption = ({
  IconData icon,
  String title,
  String? detail,
  VoidCallback run,
});

Future<void> showMobileChatMenu(
  BuildContext context,
  String title,
  List<List<MobileChatOption>> groups, {
  String? fileHint,
  String? usage,
}) async {
  final selected = await showModalBottomSheet<MobileChatOption>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    constraints: const BoxConstraints(maxWidth: 540),
    builder: (context) {
      final theme = Theme.of(context);
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .72,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              MobileLayout.inset,
              0,
              MobileLayout.inset,
              MobileLayout.inset,
            ),
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (fileHint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    fileHint,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              for (final group in groups)
                if (group.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Material(
                    borderRadius: BorderRadius.circular(MobileLayout.radius),
                    clipBehavior: Clip.antiAlias,
                    color: theme.colorScheme.onSurface.withValues(alpha: .065),
                    child: Column(
                      children: [
                        for (final (i, item) in group.indexed) ...[
                          if (i > 0) const Divider(indent: 52, height: 1),
                          ListTile(
                            leading: Icon(item.icon, size: 22),
                            title: Text(item.title),
                            trailing: item.detail == null
                                ? null
                                : Text(
                                    item.detail!,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                            onTap: () => Navigator.pop(context, item),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              if (usage != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    usage,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
  if (context.mounted && TickerMode.valuesOf(context).enabled) selected?.run();
}

Future<String?> pickMobileChatValue(
  BuildContext context,
  String title,
  List<String> choices,
  String? current, {
  String Function(String)? display,
}) {
  var query = '';
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 540),
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final items = choices
            .where(
              (v) =>
                  v.toLowerCase().contains(query) ||
                  display?.call(v).toLowerCase().contains(query) == true,
            )
            .toList();
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: (MediaQuery.sizeOf(context).height - keyboard) * .7,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  if (choices.length > 7)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: TextField(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: context.l10n.chatPaneSearch,
                        ),
                        onChanged: (v) =>
                            update(() => query = v.trim().toLowerCase()),
                      ),
                    ),
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(context.l10n.chatPaneNoResults),
                    ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: items.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(display?.call(items[i]) ?? items[i]),
                        selected: items[i] == current,
                        trailing: items[i] == current
                            ? const Icon(Icons.check)
                            : null,
                        onTap: () => Navigator.pop(context, items[i]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class MobileChatSuggestions extends StatelessWidget {
  const MobileChatSuggestions({
    super.key,
    required this.candidates,
    required this.commands,
    required this.shortcuts,
    required this.family,
    required this.foreground,
    required this.onPick,
  });
  final List<String> candidates;
  final bool commands;
  final Map<String, ChatShortcut> shortcuts;
  final String? family;
  final Color foreground;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final muted = foreground.withValues(alpha: .67);
    return Padding(
      padding: const EdgeInsets.only(bottom: MobileLayout.gap),
      child: Material(
        color: Color.alphaBlend(
          foreground.withValues(alpha: .08),
          Theme.of(context).colorScheme.surface,
        ),
        borderRadius: BorderRadius.circular(MobileLayout.radius),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                commands ? l.mobileChatCommands : l.mobileChatWorkspaceFiles,
                style: TextStyle(
                  fontSize: 13,
                  color: muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                primary: false,
                padding: const EdgeInsets.only(bottom: 6),
                itemCount: candidates.length,
                itemBuilder: (context, i) {
                  final value = candidates[i];
                  final skill = value.startsWith('/skill:');
                  return InkWell(
                    onTap: () => onPick(value),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: MobileLayout.touch,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: MobileLayout.inset,
                        vertical: 10,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            !commands
                                ? Icons.insert_drive_file_outlined
                                : skill
                                ? Icons.view_in_ar_outlined
                                : Icons.terminal,
                            size: 20,
                            color: muted,
                          ),
                          const SizedBox(width: MobileLayout.gap),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  value,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: foreground,
                                    fontSize: 15,
                                    fontFamily: commands ? 'monospace' : null,
                                  ),
                                ),
                                if (commands)
                                  Text(
                                    shortcuts.containsKey(value)
                                        ? '${l.mobileAgentLocalSource} · ${shortcuts[value]!.label}'
                                        : family == 'codex' &&
                                              (value == '/review' ||
                                                  value == '/compact')
                                        ? l.mobileAgentAdapterSource
                                        : skill
                                        ? l.mobileChatSkills
                                        : l.mobileAgentCommandSource,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: muted,
                                    ),
                                  ),
                              ],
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
        ),
      ),
    );
  }
}
