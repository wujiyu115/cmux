import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';

/// Result of the branch picker: switch to [checkout] or create [createName].
class GitBranchAction {
  const GitBranchAction.checkout(this.checkout) : createName = null;
  const GitBranchAction.create(this.createName) : checkout = null;

  final String? checkout;
  final String? createName;
}

/// Bottom-sheet branch picker: lists local branches and offers "new branch".
class GitBranchSheet extends StatefulWidget {
  const GitBranchSheet({
    required this.branches,
    required this.current,
    super.key,
  });

  final List<String> branches;
  final String? current;

  static Future<GitBranchAction?> show(
    BuildContext context, {
    required List<String> branches,
    required String? current,
  }) {
    return showModalBottomSheet<GitBranchAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => GitBranchSheet(branches: branches, current: current),
    );
  }

  @override
  State<GitBranchSheet> createState() => _GitBranchSheetState();
}

class _GitBranchSheetState extends State<GitBranchSheet> {
  final _newBranchController = TextEditingController();
  var _creating = false;
  String _query = '';

  @override
  void dispose() {
    _newBranchController.dispose();
    super.dispose();
  }

  void _submitCreate() {
    final name = _newBranchController.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(GitBranchAction.create(name));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final branches = widget.branches
        .where((name) => name.toLowerCase().contains(_query))
        .toList();

    return SafeArea(
      child: Padding(
        // Keep the sheet clear of the software keyboard on narrow phones.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480, maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  l10n.gitSwitchBranch,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TpTextStyles.of(context).mdSemibold,
                ),
              ),
              if (!_creating && widget.branches.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TpInput(
                    decoration: InputDecoration(
                      hintText: l10n.searchQueryPlaceholder,
                      prefixIcon: const Icon(Icons.search, size: 16),
                    ),
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                  ),
                ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: branches.length,
                  itemBuilder: (context, index) {
                    final branch = branches[index];
                    return ListTile(
                      leading: Icon(
                        branch == widget.current
                            ? Icons.check
                            : Icons.commit_outlined,
                        size: 18,
                        color: branch == widget.current
                            ? cs.primary
                            : cs.onSurfaceVariant,
                      ),
                      title: Text(
                        branch,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: branch == widget.current
                          ? null
                          : () =>
                                Navigator.of(context)
                                    .pop(GitBranchAction.checkout(branch)),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              if (_creating)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _newBranchController,
                          autofocus: true,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: l10n.gitNewBranchHint,
                          ),
                          onSubmitted: (_) => _submitCreate(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _submitCreate,
                        child: Text(l10n.gitCreateBranch),
                      ),
                    ],
                  ),
                )
              else
                ListTile(
                  leading: Icon(Icons.add, size: 18),
                  title: Text(l10n.gitCreateBranch),
                  onTap: () => setState(() => _creating = true),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
