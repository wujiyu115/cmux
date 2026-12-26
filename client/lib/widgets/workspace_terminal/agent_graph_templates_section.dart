import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/agent_graph_runner.dart';
import '../../services/chat/agent_graph_template_store.dart';

/// Result of the last user action in this section, rendered as localized text
/// in [build] so no string is captured before an async gap.
enum _TemplatesNotice { invalid, saveFailed, applied, applyFailed }

/// Desktop board section: save the current task graph as a reusable template
/// and apply or delete saved templates.
///
/// Two independent stores back this section: [store] holds templates private to
/// this device (the default scope) and `store.forWorkspace(workspaceId)` holds
/// templates shared with a workspace, which paired devices can add to, apply
/// and delete. Switching scope never copies anything — old private templates
/// stay private until the user saves them again in the workspace scope.
class AgentGraphTemplatesSection extends StatefulWidget {
  const AgentGraphTemplatesSection({
    super.key,
    required this.graph,
    required this.store,
  });

  final AgentTaskGraph graph;
  final AgentGraphTemplateStore store;

  @override
  State<AgentGraphTemplatesSection> createState() =>
      _AgentGraphTemplatesSectionState();
}

class _AgentGraphTemplatesSectionState
    extends State<AgentGraphTemplatesSection> {
  final _name = TextEditingController();
  List<AgentGraphTemplate> _templates = const [];
  bool _saving = false;
  String? _deletingId;
  String? _applyingId;
  _TemplatesNotice? _notice;

  /// False = private (this device), true = shared with the current workspace.
  bool _sharedScope = false;

  /// Created on the first switch to the workspace scope only, so private users
  /// never touch workspace storage.
  AgentGraphTemplateStore? _workspaceStore;
  String? _workspaceStoreId;

  /// Revision notifier of the store currently in charge; the exact instance is
  /// kept so it can be detached again even if the getter rebuilds one.
  ValueListenable<int>? _revision;
  int _seenRevision = 0;

  /// Bumped for every started action, scope/graph switch and on dispose, so a
  /// stale continuation never touches state that belongs to a newer action or
  /// a dead element.
  int _generation = 0;

  bool get _busy => _saving || _deletingId != null || _applyingId != null;

  AgentGraphTemplateStore get _activeStore => _sharedScope
      ? _workspaceStoreFor(widget.graph.workspaceId)
      : widget.store;

  /// Resolves (and lazily creates) the workspace store for [workspaceId]. Once
  /// created for a workspace it is reused for the rest of this section's life.
  AgentGraphTemplateStore _workspaceStoreFor(String workspaceId) {
    final existing = _workspaceStore;
    if (existing != null && _workspaceStoreId == workspaceId) return existing;
    final created = widget.store.forWorkspace(workspaceId);
    _workspaceStore = created;
    _workspaceStoreId = workspaceId;
    return created;
  }

  @override
  void initState() {
    super.initState();
    final store = widget.store;
    _templates = store.list();
    _listen(store);
  }

  @override
  void didUpdateWidget(covariant AgentGraphTemplatesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final workspaceChanged =
        oldWidget.graph.workspaceId != widget.graph.workspaceId;
    if (oldWidget.store == widget.store && !workspaceChanged) return;
    // A cached workspace store belongs to one workspace (and one base store);
    // drop it so the active scope resolves a fresh one.
    _workspaceStore = null;
    _workspaceStoreId = null;
    _resetForStoreChange();
  }

  /// Clears pending UI state and re-reads the store now in charge.
  void _resetForStoreChange() {
    _detach();
    _generation++;
    _saving = false;
    _deletingId = null;
    _applyingId = null;
    _notice = null;
    _name.clear();
    final store = _activeStore;
    _templates = store.list();
    _listen(store);
  }

  void _listen(AgentGraphTemplateStore store) {
    _detach();
    final listenable = store.revision;
    _revision = listenable;
    _seenRevision = listenable.value;
    listenable.addListener(_onRevisionChanged);
  }

  void _detach() {
    _revision?.removeListener(_onRevisionChanged);
    _revision = null;
  }

  /// A store write (from this section or, for the workspace scope, from a
  /// paired device) bumped the revision. Reads are skipped when the revision
  /// did not change and while one of our own actions is in flight, because
  /// that action refreshes the list when it completes.
  void _onRevisionChanged() {
    final listenable = _revision;
    if (listenable == null) return;
    final value = listenable.value;
    if (value == _seenRevision) return;
    _seenRevision = value;
    if (!mounted || _busy) return;
    setState(() {
      _templates = _activeStore.list();
    });
  }

  /// Marks the current store revision as seen, so our own write does not look
  /// like an external update.
  void _syncSeenRevision() {
    final value = _revision?.value;
    if (value != null) _seenRevision = value;
  }

  @override
  void dispose() {
    _generation++;
    _detach();
    _name.dispose();
    super.dispose();
  }

  void _switchScope(bool shared) {
    if (shared == _sharedScope) return;
    final store = shared
        ? _workspaceStoreFor(widget.graph.workspaceId)
        : widget.store;
    _detach();
    _generation++;
    _sharedScope = shared;
    _saving = false;
    _deletingId = null;
    _applyingId = null;
    _notice = null;
    _name.clear();
    _templates = store.list();
    _listen(store);
    setState(() {});
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    final tasks = widget.graph.tasks;
    if (name.isEmpty || tasks.isEmpty) {
      setState(() => _notice = _TemplatesNotice.invalid);
      return;
    }
    final store = _activeStore;
    final generation = ++_generation;
    setState(() {
      _saving = true;
      _notice = null;
    });
    AgentGraphTemplate? saved;
    try {
      saved = await store.save(
        name: name,
        tasks: tasks,
        active: () => mounted && _generation == generation,
      );
    } on Object {
      saved = null;
    }
    if (!mounted || _generation != generation) return;
    _syncSeenRevision();
    setState(() {
      _saving = false;
      if (saved == null) {
        _notice = _TemplatesNotice.saveFailed;
      } else {
        _name.clear();
        _templates = store.list();
      }
    });
  }

  Future<void> _apply(AgentGraphTemplate template) async {
    if (_busy) return;
    if (!widget.graph.stopped || widget.graph.workspaceMutation) {
      setState(() => _notice = _TemplatesNotice.applyFailed);
      return;
    }
    final generation = ++_generation;
    setState(() {
      _applyingId = template.id;
      _notice = null;
    });
    await Future<void>.microtask(() {});
    if (!mounted || _generation != generation) return;
    var applied = false;
    try {
      applied = applyAgentGraphTemplate(widget.graph, template);
    } on Object {
      applied = false;
    }
    if (!mounted || _generation != generation) return;
    setState(() {
      _applyingId = null;
      _notice = applied
          ? _TemplatesNotice.applied
          : _TemplatesNotice.applyFailed;
    });
  }

  Future<void> _delete(AgentGraphTemplate template) async {
    if (_busy) return;
    final store = _activeStore;
    final generation = ++_generation;
    setState(() {
      _deletingId = template.id;
      _notice = null;
    });
    var deleted = false;
    try {
      deleted = await store.deleteTemplate(
        template.id,
        active: () => mounted && _generation == generation,
      );
    } on Object {
      deleted = false;
    }
    if (!mounted || _generation != generation) return;
    _syncSeenRevision();
    setState(() {
      _deletingId = null;
      _notice = deleted ? null : _TemplatesNotice.saveFailed;
      _templates = store.list();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.graph,
    builder: (context, _) {
      final l = context.l10n;
      final blocked = !widget.graph.stopped || widget.graph.workspaceMutation;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.agentGraphTemplates),
          _scopeSwitch(context),
          Text(
            _sharedScope
                ? l.agentGraphTemplateScopeSharedHint
                : l.agentGraphTemplateScopePrivateHint,
            key: const ValueKey('agentGraphTemplateScopeHint'),
          ),
          Text(
            _sharedScope
                ? l.agentGraphTemplateScopeSharedPlaintext
                : l.agentGraphTemplatePlaintext,
            key: const ValueKey('agentGraphTemplatePlaintext'),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 220,
                child: TpInput(
                  key: const ValueKey('agentGraphTemplateName'),
                  controller: _name,
                  decoration: InputDecoration(
                    labelText: l.agentGraphTemplateName,
                  ),
                  onSubmitted: (_) => _save(),
                ),
              ),
              TpButton(
                key: const ValueKey('agentGraphTemplateSave'),
                onPressed: _busy ? null : _save,
                child: Text(l.agentGraphTemplateSave),
              ),
            ],
          ),
          if (_notice case final notice?)
            Text(
              switch (notice) {
                _TemplatesNotice.invalid => l.agentGraphTemplateInvalid,
                _TemplatesNotice.saveFailed => l.agentGraphTemplateSaveFailed,
                _TemplatesNotice.applied => l.agentGraphTemplateApplied,
                _TemplatesNotice.applyFailed => l.agentGraphTemplateApplyFailed,
              },
              key: const ValueKey('agentGraphTemplateNotice'),
              style: notice == _TemplatesNotice.applied
                  ? null
                  : TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_templates.isEmpty)
            Text(
              l.agentGraphTemplateEmpty,
              key: const ValueKey('agentGraphTemplateEmpty'),
            )
          else
            for (final template in _templates)
              _templateRow(context, template, blocked),
        ],
      );
    },
  );

  /// Scope selector: private device templates (default) or templates shared
  /// with the current workspace for paired devices.
  Widget _scopeSwitch(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TpButton(
            key: const ValueKey('agentGraphTemplateScopePrivate'),
            variant: _sharedScope
                ? TpButtonVariant.outline
                : TpButtonVariant.primary,
            onPressed: _sharedScope ? () => _switchScope(false) : null,
            child: Text(l.agentGraphTemplateScopePrivate),
          ),
          TpButton(
            key: const ValueKey('agentGraphTemplateScopeWorkspace'),
            variant: _sharedScope
                ? TpButtonVariant.primary
                : TpButtonVariant.outline,
            onPressed: _sharedScope ? null : () => _switchScope(true),
            child: Text(l.agentGraphTemplateScopeWorkspace),
          ),
        ],
      ),
    );
  }

  /// One saved template: name, task count, apply and delete. Deliberately
  /// shows nothing about workers, paths or run status.
  Widget _templateRow(
    BuildContext context,
    AgentGraphTemplate template,
    bool blocked,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      key: ValueKey('agentGraphTemplateRow-${template.id}'),
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(template.name, maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(
            '${template.tasks.length}',
            key: ValueKey('agentGraphTemplateCount-${template.id}'),
            style: theme.textTheme.bodySmall,
          ),
          TpButton(
            key: ValueKey('agentGraphTemplateApply-${template.id}'),
            onPressed: blocked || _busy ? null : () => _apply(template),
            child: Text(l.agentGraphTemplateApply),
          ),
          TpButton(
            key: ValueKey('agentGraphTemplateDelete-${template.id}'),
            onPressed: _busy ? null : () => _delete(template),
            child: Text(l.agentGraphTemplateDelete),
          ),
        ],
      ),
    );
  }
}
