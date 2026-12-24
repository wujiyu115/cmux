import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../pages/home_workspace/workspace/chat/chat_markdown.dart';
import '../../services/chat/agent_skill_store.dart';

Future<void> showAgentArtifact(BuildContext context, String text) async {
  await showTpDialog<void>(
    context: context,
    builder: (context) {
      final l = context.l10n;
      return TpDialog(
        maxWidth: 820,
        maxHeight: 680,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TpDialogHeader(title: l.agentArtifact),
            Flexible(
              child: SingleChildScrollView(
                child: ChatMarkdown(
                  source: text,
                  style: Theme.of(context).textTheme.bodyMedium!,
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                TpButton(
                  onPressed: () async {
                    try {
                      await AgentSkillStore.exportMarkdown(text);
                    } on Object {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l.agentContentError)),
                        );
                      }
                    }
                  },
                  child: Text(l.agentExport),
                ),
                TpButton(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: Text(l.agentCopy),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

class AgentSkills extends StatefulWidget {
  const AgentSkills({super.key, required this.onInsert});
  final ValueChanged<String> onInsert;
  @override
  State<AgentSkills> createState() => _AgentSkillsState();
}

class _AgentSkillsState extends State<AgentSkills> {
  final _store = AgentSkillStore();
  Map<String, String> _installed = {};
  List<String> _catalog = [];
  bool _busy = false, _error = false;
  String _query = '';
  @override
  void initState() {
    super.initState();
    _run(() async {});
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      await action();
      _installed = await _store.installed();
    } on Object {
      _error = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(String name, String text) async {
    if (!mounted) return;
    final result = await showTpDialog<bool>(
      context: context,
      builder: (context) {
        final l = context.l10n;
        return TpDialog(
          maxWidth: 720,
          maxHeight: 620,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TpDialogHeader(title: name),
              Text(l.agentReviewSkill),
              Flexible(
                child: SingleChildScrollView(child: SelectableText(text)),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TpButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(l.chatPaneCancel),
                  ),
                  TpButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(l.agentInstall),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (result == true) await _store.save(name, text);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ExpansionTile(
      title: Text(l.agentSkills),
      children: [
        Wrap(
          spacing: 6,
          children: [
            TpButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      _catalog = await _store.catalog();
                    }),
              child: Text(l.agentBrowse),
            ),
            TpButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      final picked = await _store.pick();
                      if (picked != null) await _review(picked.$1, picked.$2);
                    }),
              child: Text(l.agentImport),
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_error) Text(l.agentContentError),
        if (_catalog.isNotEmpty || _installed.isNotEmpty)
          TpInput(
            decoration: InputDecoration(hintText: l.chatPaneSearch),
            onChanged: (v) => setState(() => _query = v.toLowerCase()),
          ),
        for (final name in {..._installed.keys, ..._catalog})
          if (name.toLowerCase().contains(_query))
            ListTile(
              dense: true,
              title: Text(name),
              onTap: () => _run(
                () async => _review(
                  name,
                  _installed[name] ?? await _store.preview(name),
                ),
              ),
              trailing: _installed.containsKey(name)
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TpIconButton(
                          icon: Icons.add,
                          tooltip: l.agentInsert,
                          onTap: () => widget.onInsert(_installed[name]!),
                        ),
                        TpIconButton(
                          icon: Icons.delete_outline,
                          tooltip: l.agentRemove,
                          onTap: () => _run(() => _store.save(name, null)),
                        ),
                      ],
                    )
                  : const Icon(Icons.visibility_outlined),
            ),
      ],
    );
  }
}
