part of 'mobile_workbench.dart';

/// Task graph of the subscribed workspace: same nodes the desktop board owns,
/// edited from the phone. Nothing here polls — every change returns a snapshot.
class _MobileGraphBoard extends StatefulWidget {
  const _MobileGraphBoard({super.key, required this.host});
  final _MobileWorkbenchState host;
  @override
  State<_MobileGraphBoard> createState() => _MobileGraphBoardState();
}

class _MobileGraphBoardState extends State<_MobileGraphBoard> {
  _MobileWorkbenchState get host => widget.host;
  _Data? _data;
  bool _unsupported = false;
  int _epoch = 0;
  final _title = TextEditingController();
  final _prompt = TextEditingController();
  final _concurrency = TextEditingController();
  final _deps = <String>{};
  String? _workerId;
  bool _includeSummaries = false;
  bool _requireApproval = false;

  @override
  void initState() {
    super.initState();
    unawaited(_send(const {'op': 'state'}));
  }

  @override
  void dispose() {
    _title.dispose();
    _prompt.dispose();
    _concurrency.dispose();
    super.dispose();
  }

  Future<bool> _send(_Data args, {bool mutation = false}) async {
    if (!host.current) return false;
    final ticket = ++_epoch;
    var ok = false;
    Future<void> run() async {
      try {
        final data = await host.call('graph', args);
        if (!mounted || ticket != _epoch) return;
        ok = data['ok'] != false;
        setState(() {
          _data = data;
          _unsupported = false;
          if (data['concurrency'] case final int value) {
            _concurrency.text = '$value';
          }
        });
        if (!ok) host.notify(context.l10n.agentGraphInvalid);
      } on Object {
        if (!mounted || ticket != _epoch) return;
        if (_data == null) {
          setState(() => _unsupported = true);
        } else {
          host.notify(context.l10n.mobileWorkbenchFailed);
        }
      }
    }

    if (mutation) {
      await host.perform(run);
    } else {
      await run();
    }
    return ok;
  }

  Future<void> _add() async {
    final l = context.l10n;
    final title = _title.text.trim();
    final prompt = _prompt.text.trim();
    if (title.isEmpty || prompt.isEmpty) {
      host.notify(l.agentGraphInvalid);
      return;
    }
    final ok = await _send({
      'op': 'add',
      'title': title,
      'prompt': prompt,
      'dependsOn': _deps.toList(),
      'workerId': _workerId,
      'includeSummaries': _includeSummaries,
      'requireApproval': _requireApproval,
    }, mutation: true);
    if (!ok || !mounted) return;
    setState(() {
      _title.clear();
      _prompt.clear();
      _deps.clear();
      _workerId = null;
      _includeSummaries = false;
      _requireApproval = false;
    });
  }

  void _concurrencySubmitted(String value) {
    final next = int.tryParse(value.trim());
    if (next == null || next < 1 || next > 8) {
      host.notify(context.l10n.agentGraphInvalid);
      return;
    }
    unawaited(_send({'op': 'concurrency', 'value': next}, mutation: true));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (_unsupported) {
      return RefreshIndicator(
        onRefresh: () => _send(const {'op': 'state'}),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text(l.mobileGraphUnsupported),
            const SizedBox(height: 12),
            TpButton(
              onPressed: () => _send(const {'op': 'state'}),
              child: Text(l.mobileReload),
            ),
          ],
        ),
      );
    }
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final tasks = (data['tasks'] as List? ?? const []).cast<_Data>();
    final workers = <_Data>[
      for (final (index, worker)
          in (data['workers'] as List? ?? const []).cast<_Data>().indexed)
        if ((worker['label'] as String?)?.trim().isNotEmpty == true)
          worker
        else
          {...worker, 'label': '${l.agentGraphWorker} ${index + 1}'},
    ];
    final paused = data['paused'] == true;
    final running = data['running'] as int? ?? 0;
    final more = data['more'] == true;
    final restored = data['restored'] == true;
    final persistent = data['persistent'] == true;
    final saveFailed = data['saveFailed'] == true;
    // Older desktops do not report persistence at all; stay quiet about it.
    final persistenceKnown = data.containsKey('persistenceAvailable');
    final persistenceAvailable = data['persistenceAvailable'] == true;
    return RefreshIndicator(
      onRefresh: () => _send(const {'op': 'state'}),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: MobileLayout.pagePadding,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 56,
            leading: Icon(
              paused ? Icons.pause_circle_outline : Icons.account_tree_outlined,
              size: 22,
            ),
            title: Text(l.mobileGraphSummary(running, tasks.length)),
            subtitle: Text(paused ? l.mobileGraphPaused : l.mobileGraphActive),
          ),
          if (tasks.isNotEmpty) MobileGraphTimeline(tasks: tasks),
          if (data['assignmentVersion'] == 1 && tasks.isNotEmpty)
            MobileGraphAssignment(
              key: ValueKey('assignment-${host.widget.catalogId}'),
              state: data,
              enabled: host.current && !host._acting,
              call: (args) => host.call('graphAssignment', args),
              refresh: () async {
                if (mounted) await _send(const {'op': 'state'});
              },
            ),
          if (data['templateVersion'] == 1 && data['templateTicket'] is String)
            MobileGraphTemplates(
              key: ValueKey(host.widget.catalogId),
              state: data,
              enabled: host.current && !host._acting,
              call: (args) => host.call('graphTemplates', args),
              refresh: () async {
                if (mounted) await _send(const {'op': 'state'});
              },
            ),
          if (restored)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.restore,
                    size: 20,
                    color: Theme.of(context).colorScheme.tertiary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(l.mobileGraphRestored)),
                ],
              ),
            ),
          if (persistenceKnown)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: MobileLayout.gap),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    !persistenceAvailable
                        ? l.mobileGraphPersistenceUnavailable
                        : persistent
                        ? l.mobileGraphPersistentOn
                        : l.mobileGraphPersistentOff,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (saveFailed)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        l.mobileGraphSaveFailed,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (paused)
                TpButton(
                  onPressed: tasks.isEmpty
                      ? null
                      : () => _send(const {'op': 'start'}, mutation: true),
                  child: Text(l.agentGraphStart),
                )
              else
                TpButton(
                  onPressed: () => _send(const {'op': 'pause'}, mutation: true),
                  child: Text(l.agentGraphPause),
                ),
              TpButton(
                variant: TpButtonVariant.outline,
                onPressed: () => _send(const {'op': 'state'}),
                child: Text(l.mobileReload),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TpInput(
            controller: _concurrency,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l.agentGraphConcurrency),
            onSubmitted: _concurrencySubmitted,
          ),
          const Divider(height: 24),
          Text(
            l.mobileGraphCreate,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          TpInput(
            key: const ValueKey('mobileGraphTitle'),
            controller: _title,
            decoration: InputDecoration(labelText: l.agentGraphTaskTitle),
          ),
          const SizedBox(height: MobileLayout.gap),
          TpTextarea(
            key: const ValueKey('mobileGraphPrompt'),
            controller: _prompt,
            minHeight: 70,
            maxHeight: 140,
            resizable: false,
            decoration: InputDecoration(hintText: l.agentGraphTaskPrompt),
          ),
          if (workers.isNotEmpty) ...[
            Text(
              l.agentGraphWorker,
              style: Theme.of(context).textTheme.labelMedium,
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final worker in workers)
                  ChoiceChip(
                    selected: _workerId == worker['id'],
                    label: Text(
                      worker['label'] as String? ?? worker['id'] as String,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onSelected: (selected) => setState(
                      () =>
                          _workerId = selected ? worker['id'] as String : null,
                    ),
                  ),
              ],
            ),
          ],
          if (tasks.isNotEmpty) ...[
            Text(
              l.agentGraphDependsOn,
              style: Theme.of(context).textTheme.labelMedium,
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                for (final task in tasks)
                  FilterChip(
                    selected: _deps.contains(task['id']),
                    label: Text(
                      task['title'] as String,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onSelected: (selected) => setState(() {
                      final id = task['id'] as String;
                      if (selected) {
                        _deps.add(id);
                      } else {
                        _deps.remove(id);
                      }
                    }),
                  ),
              ],
            ),
          ],
          if (_data?['approvalVersion'] == 1) ...[
            CheckboxListTile(
              key: const ValueKey('mobileGraphIncludeSummaries'),
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              value: _includeSummaries,
              title: Text(l.mobileGraphIncludeSummaries),
              onChanged: (v) => setState(() => _includeSummaries = v == true),
            ),
            CheckboxListTile(
              key: const ValueKey('mobileGraphRequireApproval'),
              contentPadding: EdgeInsets.zero,
              minTileHeight: 48,
              value: _requireApproval,
              title: Text(l.mobileGraphRequireApproval),
              onChanged: (v) => setState(() => _requireApproval = v == true),
            ),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TpButton(onPressed: _add, child: Text(l.agentGraphAdd)),
          ),
          const Divider(height: 24),
          Text(
            l.mobileGraphTasks,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(l.agentGraphEmpty),
            ),
          if (more)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(l.mobileLimited),
            ),
          for (final task in tasks) _task(task, tasks, workers),
        ],
      ),
    );
  }

  Widget _task(_Data task, List<_Data> tasks, List<_Data> workers) {
    final l = context.l10n;
    final id = task['id'] as String;
    final status = task['status'] as String? ?? '';
    final running = status == 'running';
    final settled =
        status == 'completed' || status == 'failed' || status == 'cancelled';
    final awaiting = task['awaitingApproval'] == true;
    final includeSummaries = task['includeSummaries'] == true;
    final requireApproval = task['requireApproval'] == true;
    final dependsOn = (task['dependsOn'] as List? ?? const []).cast<String>();
    final workerId = task['workerId'] as String?;
    final attempts = (task['attempts'] as List? ?? const []).cast<_Data>();
    final workspace = task['workspace'];
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 12),
      title: Text(
        task['title'] as String,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          awaiting ? l.mobileGraphAwaitingApproval : _status(l, status),
          if (workerId != null) _label(workers, workerId),
          if (workerId == null &&
              status != 'completed' &&
              status != 'cancelled')
            l.mobileGraphNeedsWorker,
          if (includeSummaries) l.mobileGraphSharesSummary,
          if (requireApproval && status == 'blocked')
            l.mobileGraphNeedsApproval,
          if (dependsOn.isNotEmpty)
            '${l.agentGraphDependsOn}: ${dependsOn.join(', ')}',
          if (workspace is _Data) _workspaceSummary(l, workspace),
        ].join(' · '),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      children: [
        if (workspace is _Data) _workspacePreview(l, id, workspace),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            task['prompt'] as String,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            if (awaiting && workerId != null && task['ticket'] is int)
              TpButton(
                key: ValueKey('mobileGraphApprove-$id'),
                onPressed: () => _send({
                  'op': 'approve',
                  'id': id,
                  'ticket': task['ticket'],
                }, mutation: true),
                child: Text(l.mobileGraphApprove),
              ),
            if (status == 'failed' || status == 'cancelled')
              TpButton(
                onPressed: () =>
                    _send({'op': 'retry', 'id': id}, mutation: true),
                child: Text(l.agentGraphRetry),
              ),
            if (!settled)
              TpButton(
                onPressed: () =>
                    _send({'op': 'cancel', 'id': id}, mutation: true),
                child: Text(l.agentGraphCancel),
              ),
            if (!running)
              TpButton(
                onPressed: () =>
                    _send({'op': 'remove', 'id': id}, mutation: true),
                child: Text(l.agentGraphRemove),
              ),
          ],
        ),
        if (task['workspace'] == null &&
            !running &&
            status != 'completed' &&
            workers.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            l.agentGraphWorker,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final worker in workers)
                if (worker['id'] != workerId)
                  ActionChip(
                    label: Text(
                      worker['label'] as String? ?? worker['id'] as String,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () => _send({
                      'op': 'assign',
                      'id': id,
                      'workerId': worker['id'],
                    }, mutation: true),
                  ),
            ],
          ),
        ],
        if (!running && tasks.length > 1) ...[
          const SizedBox(height: 8),
          Text(
            l.agentGraphDependsOn,
            style: Theme.of(context).textTheme.labelMedium,
          ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final other in tasks)
                if (other['id'] != id)
                  FilterChip(
                    selected: dependsOn.contains(other['id']),
                    label: Text(
                      other['title'] as String,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onSelected: (selected) {
                      final next = {...dependsOn};
                      if (selected) {
                        next.add(other['id'] as String);
                      } else {
                        next.remove(other['id']);
                      }
                      _send({
                        'op': 'deps',
                        'id': id,
                        'dependsOn': next.toList(),
                      }, mutation: true);
                    },
                  ),
            ],
          ),
        ],
        if (attempts.isNotEmpty) const Divider(height: 24),
        for (final attempt in attempts)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${l.agentGraphAttempt(attempt['number'] as int)} · '
                '${_outcome(l, attempt['outcome'] as String? ?? '')}'
                '${attempt['detail'] == null ? '' : ' · ${attempt['detail']}'}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    );
  }

  /// Worktree snapshot as reported by the computer. Purely read-only: no
  /// button here creates, refreshes or merges anything, and older hosts simply
  /// send no `workspace` at all.
  Widget _workspacePreview(AppLocalizations l, String id, _Data workspace) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    final branch = workspace['branch'] as String? ?? '';
    final target = workspace['targetBranch'] as String? ?? '';
    final committed = _workspaceNames(workspace['committed']);
    final pending = _workspaceNames(workspace['pending']);
    final conflicts = _workspaceNames(workspace['conflicts']);
    final committedCount = _workspaceCount(
      workspace['committedCount'],
      committed,
    );
    final pendingCount = _workspaceCount(workspace['pendingCount'], pending);
    final conflictsCount = _workspaceCount(
      workspace['conflictsCount'],
      conflicts,
    );
    final errorColor = theme.colorScheme.error;
    return Container(
      key: ValueKey('mobileWorkspace-$id'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline, size: 16, color: style?.color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l.mobileWorkspacePreview,
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ],
          ),
          if (workspace['error'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l.mobileWorkspaceError,
                style: style?.copyWith(color: errorColor),
              ),
            ),
          if (workspace['busy'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(l.mobileWorkspaceBusy, style: style),
            ),
          if (branch.isNotEmpty || target.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                target.isEmpty || target == branch
                    ? l.mobileWorkspaceBranchOnly(branch)
                    : l.mobileWorkspaceBranch(branch, target),
                style: style,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _mergeState(l, workspace['merge'] as String? ?? ''),
              style: style?.copyWith(
                color: workspace['merge'] == 'conflict' ? errorColor : null,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              l.mobileWorkspaceCommitted(committedCount),
              style: style,
            ),
          ),
          ..._workspaceNameRows(committed, style),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l.mobileWorkspacePending(pendingCount), style: style),
          ),
          ..._workspaceNameRows(pending, style),
          if (conflictsCount > 0 || conflicts.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l.mobileWorkspaceConflicts(conflictsCount),
                style: style?.copyWith(color: errorColor),
              ),
            ),
            ..._workspaceNameRows(
              conflicts,
              style?.copyWith(color: errorColor),
            ),
          ],
          if (workspace['sourceDirty'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(l.mobileWorkspaceSourceDirty, style: style),
            ),
          if (workspace['truncated'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(l.mobileWorkspaceTruncated, style: style),
            ),
        ],
      ),
    );
  }

  Iterable<Widget> _workspaceNameRows(List<String> names, TextStyle? style) => [
    for (final name in names)
      Padding(
        padding: const EdgeInsets.only(top: 2, left: 10),
        child: Text(
          name,
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
  ];

  String _workspaceSummary(AppLocalizations l, _Data workspace) {
    final branch = (workspace['branch'] as String? ?? '').trim();
    final merge = _mergeState(l, workspace['merge'] as String? ?? '');
    return branch.isEmpty ? merge : '$branch · $merge';
  }

  List<String> _workspaceNames(Object? value) => value is List
      ? value.whereType<String>().take(5).toList()
      : const <String>[];

  int _workspaceCount(Object? value, List<String> names) =>
      value is int && value >= 0 ? value : names.length;

  String _mergeState(AppLocalizations l, String merge) => switch (merge) {
    'unchanged' => l.mobileWorkspaceMergeUnchanged,
    'fastForward' => l.mobileWorkspaceMergeFastForward,
    'clean' => l.mobileWorkspaceMergeClean,
    'conflict' => l.mobileWorkspaceMergeConflict,
    _ => l.mobileWorkspaceMergeUnavailable,
  };

  String _label(List<_Data> workers, String id) {
    for (final worker in workers) {
      if (worker['id'] == id) return worker['label'] as String? ?? id;
    }
    return id;
  }

  String _status(AppLocalizations l, String status) => switch (status) {
    'ready' => l.agentGraphReady,
    'running' => l.agentGraphRunning,
    'completed' => l.agentGraphCompleted,
    'failed' => l.agentGraphFailed,
    'cancelled' => l.agentGraphCancelled,
    _ => l.agentGraphBlocked,
  };

  String _outcome(AppLocalizations l, String outcome) => switch (outcome) {
    'completed' => l.agentGraphCompleted,
    'failed' => l.agentGraphFailed,
    'cancelled' => l.agentGraphCancelled,
    'unconfirmed' => l.agentGraphUnconfirmed,
    _ => l.agentGraphRunning,
  };
}
