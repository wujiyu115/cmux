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

  /// Bumped for every started action and on dispose, so a stale continuation
  /// never touches state that belongs to a newer action or a dead element.
  int _generation = 0;

  bool get _busy => _saving || _deletingId != null || _applyingId != null;

  @override
  void initState() {
    super.initState();
    _templates = widget.store.list();
  }

  @override
  void didUpdateWidget(covariant AgentGraphTemplatesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store) _templates = widget.store.list();
  }

  @override
  void dispose() {
    _generation++;
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    final tasks = widget.graph.tasks;
    if (name.isEmpty || tasks.isEmpty) {
      setState(() => _notice = _TemplatesNotice.invalid);
      return;
    }
    final generation = ++_generation;
    setState(() {
      _saving = true;
      _notice = null;
    });
    AgentGraphTemplate? saved;
    try {
      saved = await widget.store.save(
        name: name,
        tasks: tasks,
        active: () => mounted && _generation == generation,
      );
    } on Object {
      saved = null;
    }
    if (!mounted || _generation != generation) return;
    setState(() {
      _saving = false;
      if (saved == null) {
        _notice = _TemplatesNotice.saveFailed;
      } else {
        _name.clear();
        _templates = widget.store.list();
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
    final generation = ++_generation;
    setState(() {
      _deletingId = template.id;
      _notice = null;
    });
    var deleted = false;
    try {
      deleted = await widget.store.deleteTemplate(
        template.id,
        active: () => mounted && _generation == generation,
      );
    } on Object {
      deleted = false;
    }
    if (!mounted || _generation != generation) return;
    setState(() {
      _deletingId = null;
      _notice = deleted ? null : _TemplatesNotice.saveFailed;
      _templates = widget.store.list();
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
          Text(
            l.agentGraphTemplatePlaintext,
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
