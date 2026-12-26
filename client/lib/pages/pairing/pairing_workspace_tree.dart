part of 'pairing_session_list_page.dart';

/// Build only visible tiles. A workspace belongs to one bucket, even when a
/// saved favorite still carries its original desktop group ID.
class _WorkspaceTree extends StatefulWidget {
  const _WorkspaceTree({
    required this.workspaces,
    required this.groups,
    required this.pinned,
    required this.search,
    required this.tile,
  });

  final List<PairingWorkspaceNode> workspaces;
  final List<PairingGroup> groups;
  final Set<String> pinned;
  final bool search;
  final Widget Function(PairingWorkspaceNode, bool) tile;

  @override
  State<_WorkspaceTree> createState() => _WorkspaceTreeState();
}

class _WorkspaceTreeState extends State<_WorkspaceTree> {
  // The pinned section has a null ID and the ungrouped section an empty ID.
  final _collapsed = <String?>{};

  @override
  Widget build(BuildContext context) {
    final groups = [...widget.groups]
      ..sort((a, b) => a.order.compareTo(b.order));
    final names = <String?, String?>{
      null: context.l10n.mobilePinned,
      for (final group in groups)
        if (group.id.isNotEmpty) group.id: group.name,
      '': null,
    };
    final buckets = <String?, List<PairingWorkspaceNode>>{};
    for (final ws in widget.workspaces) {
      final id = widget.pinned.contains(ws.workspaceId)
          ? null
          : names.containsKey(ws.groupId)
          ? ws.groupId
          : '';
      (buckets[id] ??= []).add(ws);
    }

    final rows = <({String? group, PairingWorkspaceNode? workspace})>[];
    final indices = <String, int>{};
    for (final id in names.keys) {
      final members = buckets[id];
      if (members == null) continue;
      if (groups.isNotEmpty || buckets.containsKey(null)) {
        rows.add((group: id, workspace: null));
        if (!widget.search && _collapsed.contains(id)) continue;
      }
      for (final ws in members) {
        indices[ws.workspaceId] = rows.length;
        rows.add((group: id, workspace: ws));
      }
    }
    return SliverList.builder(
      itemCount: rows.length,
      findChildIndexCallback: (key) =>
          key is ValueKey<String> ? indices[key.value] : null,
      itemBuilder: (context, index) {
        final row = rows[index];
        final ws = row.workspace;
        final id = row.group;
        if (ws != null) return widget.tile(ws, id == null);
        final count = buckets[id]!.length;
        if (widget.search) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              '${names[id] ?? context.l10n.workspaceNavUngrouped}  $count',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          );
        }
        return _GroupSection(
          key: ValueKey<String?>(id),
          title: names[id],
          count: count,
          expanded: !_collapsed.contains(id),
          onTap: () => setState(() {
            if (!_collapsed.remove(id)) _collapsed.add(id);
          }),
        );
      },
    );
  }
}
