import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/pairing_client_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/pairing/pairing_client.dart';

/// The session picker stays scoped to the mirrored workspace. A subscription
/// change is explicit, independent of the chat/terminal button next to Back.
class MirrorChatHeader extends StatelessWidget {
  const MirrorChatHeader({
    super.key,
    required this.title,
    required this.branch,
    required this.switchView,
    required this.workbench,
    required this.more,
    required this.offline,
  });
  final String title, branch;
  final VoidCallback? switchView;
  final VoidCallback workbench;
  final Widget more;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final client = context.read<PairingClientCubit>();
    final workspace = context.select<PairingClientCubit, PairingWorkspaceNode?>(
      (c) => c.state.workspaces
          .where(
            (w) => w.panes.any((p) => p.catalogId == c.state.activeCatalogId),
          )
          .firstOrNull,
    );
    final panes =
        workspace?.panes.where((p) => p.catalogId != null).toList() ??
        const <PairingSessionNode>[];
    final subtitle = branch.isNotEmpty ? branch : workspace?.title ?? '';
    final l = context.l10n;
    final fg = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      height: 60,
      child: Row(
        children: [
          IconButton(
            onPressed: client.leaveMirror,
            tooltip: l.back,
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
          ),
          if (switchView != null)
            IconButton(
              onPressed: offline ? null : switchView,
              tooltip: l.mobileToTerminal,
              icon: const Icon(Icons.terminal, size: 22),
            ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle.isNotEmpty && subtitle != title)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg.withValues(alpha: .62),
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
          more,
          IconButton(
            tooltip: l.mobileChatSessions,
            icon: Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border.all(color: fg, width: 1.7),
                borderRadius: BorderRadius.circular(6),
              ),
              child: FittedBox(
                child: Text(
                  '${panes.isEmpty ? 1 : panes.length}',
                  style: TextStyle(
                    color: fg,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            onPressed: offline
                ? null
                : () async {
                    final current = client.state.activeCatalogId;
                    final selection = await showModalBottomSheet<String>(
                      context: context,
                      showDragHandle: true,
                      useSafeArea: true,
                      builder: (context) => SafeArea(
                        top: false,
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            ListTile(
                              leading: const Icon(
                                Icons.dashboard_customize_outlined,
                              ),
                              title: Text(l.mobileWorkbench),
                              onTap: () => Navigator.pop(context, ''),
                            ),
                            const Divider(),
                            for (final pane in panes)
                              ListTile(
                                leading: Icon(
                                  pane.isChat
                                      ? Icons.forum_outlined
                                      : Icons.terminal,
                                ),
                                title: Text(
                                  pane.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                selected: pane.catalogId == current,
                                trailing: pane.catalogId == current
                                    ? const Icon(Icons.check)
                                    : null,
                                onTap: () =>
                                    Navigator.pop(context, pane.catalogId),
                              ),
                          ],
                        ),
                      ),
                    );
                    if (!context.mounted ||
                        client.state.activeCatalogId != current ||
                        client.state.reconnecting ||
                        selection == null ||
                        selection == current) {
                      return;
                    }
                    if (selection.isEmpty) {
                      workbench();
                    } else {
                      await client.openSession(selection);
                    }
                  },
          ),
        ],
      ),
    );
  }
}
