part of 'git_source_control_panel.dart';

/// Git repo body plus any svn working copies nested below [root] (the
/// svn-in-git layout). Pure-git roots render exactly as before.
class _SvnAwareBody extends StatefulWidget {
  const _SvnAwareBody({
    required this.root,
    required this.store,
    required this.workContext,
    required this.workspaceId,
    super.key,
  });

  final String root;
  final GitRepoStore store;
  final RuntimeContext workContext;
  final String workspaceId;

  @override
  State<_SvnAwareBody> createState() => _SvnAwareBodyState();
}

class _SvnAwareBodyState extends State<_SvnAwareBody> {
  VcsProbeResult? _probe;

  /// Which VCS plane the panel shows. Auto-falls back to git when there are
  /// no svn areas (pure-git roots see no pill at all, exactly as before).
  bool _svnTab = false;

  @override
  void initState() {
    super.initState();
    unawaited(_probeAreas());
  }

  @override
  void didUpdateWidget(_SvnAwareBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.root != widget.root) {
      _probe = null;
      _svnTab = false;
      unawaited(_probeAreas());
    }
  }

  Future<void> _probeAreas() async {
    final detector = VcsDetector();
    final fs = widget.workContext.filesystem;
    final result = await detector.probe(widget.root, fs);
    if (mounted) setState(() => _probe = result);
  }

  @override
  Widget build(BuildContext context) {
    final probe = _probe;
    final svnAreas =
        probe?.areas
            .where((a) => a.kind == VcsKind.svn)
            .toList(growable: false) ??
        const <VcsArea>[];
    // Git is always present for this body (the cubit refresh decides the
    // not-a-repo hint); svn only when the probe found working copies.
    final showTabs = svnAreas.isNotEmpty;
    final gitVisible = !showTabs || !_svnTab;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTabs) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: _VcsTabPill(
              svn: _svnTab,
              onChanged: (svn) => setState(() => _svnTab = svn),
            ),
          ),
        ],
        Expanded(
          child: gitVisible
              ? _GitRepoBody(
                  key: ValueKey((widget.workContext.target.id, widget.root)),
                  cubit: widget.store.cubitFor(
                    widget.root,
                    workContext: widget.workContext,
                  ),
                  workContext: widget.workContext,
                  workspaceId: widget.workspaceId,
                )
              : _SvnTabBody(
                  areas: svnAreas,
                  store: widget.store,
                  workContext: widget.workContext,
                  workspaceId: widget.workspaceId,
                ),
        ),
      ],
    );
  }
}

/// All svn sections stacked and scrollable, for the SVN tab.
class _SvnTabBody extends StatelessWidget {
  const _SvnTabBody({
    required this.areas,
    required this.store,
    required this.workContext,
    required this.workspaceId,
  });

  final List<VcsArea> areas;
  final GitRepoStore store;
  final RuntimeContext workContext;
  final String workspaceId;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 10),
      children: [
        for (final area in areas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SvnRepoSection(
              key: ValueKey('svn-repo:${area.root}'),
              cubit: store.svnCubitFor(area.root, workContext: workContext),
              workspaceId: workspaceId,
              fs: workContext.filesystem,
            ),
          ),
      ],
    );
  }
}

/// Git | SVN segmented pill in the same chrome as [GitViewModePill].
class _VcsTabPill extends StatelessWidget {
  const _VcsTabPill({required this.svn, required this.onChanged});

  final bool svn;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = cs.onSurface;
    return Container(
      height: 28,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _VcsTabSegment(
            icon: Icons.account_tree_outlined,
            tooltip: context.l10n.scmGitTabTooltip,
            selected: !svn,
            color: color,
            onTap: () => onChanged(false),
          ),
          Container(width: 1, height: 14, color: cs.outlineVariant),
          _VcsTabSegment(
            icon: Icons.layers_outlined,
            tooltip: context.l10n.scmSvnTabTooltip,
            selected: svn,
            color: color,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }
}

class _VcsTabSegment extends StatelessWidget {
  const _VcsTabSegment({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected
            ? cs.onSurface.withValues(alpha: 0.12)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          hoverColor: color.withValues(alpha: 0.12),
          splashColor: color.withValues(alpha: 0.2),
          child: SizedBox(
            width: 34,
            height: 28,
            child: Center(
              child: Icon(icon, size: context.tpIconSizes.sm, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

class _RepoSelector extends StatelessWidget {
  const _RepoSelector({
    required this.cubitFor,
    required this.roots,
    required this.selected,
    required this.onSelect,
  });

  final GitCubit Function(String root) cubitFor;
  final List<String> roots;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final root in roots)
            _RepoChip(
              cubit: cubitFor(root),
              root: root,
              selected: root == selected,
              onTap: () => onSelect(root),
            ),
        ],
      ),
    );
  }
}

class _RepoChip extends StatelessWidget {
  const _RepoChip({
    required this.cubit,
    required this.root,
    required this.selected,
    required this.onTap,
  });

  final GitCubit cubit;
  final String root;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = p.basename(root).isEmpty ? root : p.basename(root);
    return BlocProvider.value(
      value: cubit,
      child: BlocSelector<GitCubit, GitState, int>(
        selector: (state) => state.status.isRepository
            ? state.status.staged.length + state.status.unstaged.length
            : 0,
        builder: (context, count) => ChoiceChip(
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: TpTextStyles.of(context).sm,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 6),
                _DirtyBadge(count: count, selected: selected),
              ],
            ],
          ),
          selected: selected,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => onTap(),
          tooltip: root,
          labelStyle: TpTextStyles.of(
            context,
          ).smColored(selected ? cs.onSecondaryContainer : cs.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _DirtyBadge extends StatelessWidget {
  const _DirtyBadge({required this.count, required this.selected});

  final int count;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: selected
            ? cs.onSecondaryContainer.withValues(alpha: 0.18)
            : cs.primaryContainer,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        '$count',
        style: TpTextStyles.of(context).xsSemiboldColored(
          selected ? cs.onSecondaryContainer : cs.onPrimaryContainer,
        ),
      ),
    );
  }
}
