import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../../l10n/l10n_extensions.dart';
import 'chat_composer_assist_strip.dart';
import 'chat_composer_assist_trigger.dart';

/// Cap on the inline template panel height so it never pushes the composer
/// off a short (phone) viewport.
const double chatComposerAssistTemplatesMaxHeight = 208;

int _recentRank(Map<String, String> template) {
  final raw = (template['lastUsed'] ?? '').trim();
  final rank = int.tryParse(raw);
  return rank == null || rank < 0 ? -1 : rank;
}

/// Most-recently used templates first (`lastUsed` ascending), then unused
/// templates in the default workspace-then-alphabetical order.
List<Map<String, String>> chatComposerOrderTemplates(
  List<Map<String, String>> templates,
) {
  final base = chatComposerSortTemplates(templates);
  final recent = <({int rank, int index, Map<String, String> item})>[];
  final unused = <Map<String, String>>[];
  for (final (index, item) in base.indexed) {
    final rank = _recentRank(item);
    if (rank < 0) {
      unused.add(item);
    } else {
      recent.add((rank: rank, index: index, item: item));
    }
  }
  recent.sort((a, b) {
    final byRank = a.rank.compareTo(b.rank);
    return byRank != 0 ? byRank : a.index.compareTo(b.index);
  });
  return [for (final entry in recent) entry.item, ...unused];
}

/// Inline prompt-template list shown above the composer input.
class ChatComposerTemplatePanel extends StatelessWidget {
  const ChatComposerTemplatePanel({
    super.key,
    required this.templates,
    required this.draft,
    required this.foreground,
    required this.onInsert,
    required this.onClose,
    this.onCreate,
    this.onDelete,
  });

  final List<Map<String, String>> templates;
  final String draft;
  final Color foreground;
  final ValueChanged<Map<String, String>> onInsert;
  final VoidCallback onClose;
  final VoidCallback? onCreate;
  final ValueChanged<Map<String, String>>? onDelete;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final sorted = chatComposerOrderTemplates(templates);
    return Container(
      key: chatComposerAssistTemplatesPanelKey,
      margin: const EdgeInsets.only(bottom: 6),
      constraints: const BoxConstraints(
        maxHeight: chatComposerAssistTemplatesMaxHeight,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: foreground.withValues(alpha: 0.16)),
        color: foreground.withValues(alpha: 0.04),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 4, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l.chatComposerAssistTemplatesToggle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: foreground.withValues(alpha: 0.85),
                    ),
                  ),
                ),
                if (onCreate != null)
                  ChatComposerAssistChip(
                    key: chatComposerAssistNewTemplateKey,
                    icon: Icons.add,
                    label: l.chatComposerAssistTemplateNew,
                    foreground: foreground,
                    onTap: onCreate!,
                  ),
                IconButton(
                  tooltip: l.chatComposerAssistClose,
                  icon: Icon(
                    Icons.close,
                    size: 15,
                    color: foreground.withValues(alpha: 0.7),
                  ),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          if (sorted.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
              child: Text(
                l.chatComposerAssistTemplatesEmpty,
                style: TextStyle(
                  fontSize: 12,
                  color: foreground.withValues(alpha: 0.6),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 6),
                itemCount: sorted.length,
                itemBuilder: (context, index) => _TemplateRow(
                  template: sorted[index],
                  draft: draft,
                  foreground: foreground,
                  onInsert: onInsert,
                  onDelete: onDelete,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TemplateRow extends StatelessWidget {
  const _TemplateRow({
    required this.template,
    required this.draft,
    required this.foreground,
    required this.onInsert,
    required this.onDelete,
  });

  final Map<String, String> template;
  final String draft;
  final Color foreground;
  final ValueChanged<Map<String, String>> onInsert;
  final ValueChanged<Map<String, String>>? onDelete;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = (template['id'] ?? '').trim();
    final title = (template['title'] ?? '').trim();
    final workspace = chatComposerTemplateScope(template) == 'workspace';
    final preview = chatComposerRenderTemplate(
      template['body'] ?? '',
      input: draft,
    ).replaceAll(RegExp(r'\s+'), ' ').trim();
    final deletable = id.isNotEmpty && onDelete != null;
    return InkWell(
      key: chatComposerAssistTemplateRowKey(id.isEmpty ? title : id),
      canRequestFocus: false,
      onTap: () => onInsert(template),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title.isEmpty ? id : title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: foreground.withValues(alpha: 0.92),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        workspace
                            ? l.chatComposerAssistTemplateScopeWorkspace
                            : l.chatComposerAssistTemplateScopeGlobal,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10,
                          color: foreground.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                  if (preview.isNotEmpty)
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: foreground.withValues(alpha: 0.6),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: l.chatComposerAssistTemplateInsert,
              icon: Icon(
                Icons.input,
                size: 15,
                color: foreground.withValues(alpha: 0.7),
              ),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: () => onInsert(template),
            ),
            if (deletable)
              IconButton(
                tooltip: l.chatComposerAssistTemplateDelete,
                icon: Icon(
                  Icons.delete_outline,
                  size: 15,
                  color: foreground.withValues(alpha: 0.7),
                ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () => onDelete!(template),
              ),
          ],
        ),
      ),
    );
  }
}

/// Collects a new template; resolves to `{id: '', title, body, scope}`.
Future<Map<String, String>?> showChatComposerTemplateEditor(
  BuildContext context, {
  String initialScope = 'workspace',
}) {
  return showDialog<Map<String, String>>(
    context: context,
    builder: (context) =>
        ChatComposerTemplateEditorDialog(initialScope: initialScope),
  );
}

class ChatComposerTemplateEditorDialog extends StatefulWidget {
  const ChatComposerTemplateEditorDialog({
    super.key,
    this.initialScope = 'workspace',
  });

  final String initialScope;

  @override
  State<ChatComposerTemplateEditorDialog> createState() =>
      _ChatComposerTemplateEditorDialogState();
}

class _ChatComposerTemplateEditorDialogState
    extends State<ChatComposerTemplateEditorDialog> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _body = TextEditingController();
  late String _scope = widget.initialScope == 'global' ? 'global' : 'workspace';
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _title.text.trim();
    final body = _body.text.trim();
    if (title.isEmpty || body.isEmpty) {
      setState(
        () => _error = context.l10n.chatComposerAssistTemplateIncomplete,
      );
      return;
    }
    Navigator.of(context).pop(<String, String>{
      'id': '',
      'title': title,
      'body': body,
      'scope': _scope,
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.chatComposerAssistTemplateNew),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TpInput(
              key: const ValueKey('chat-composer-assist-template-title-field'),
              controller: _title,
              autofocus: true,
              decoration: InputDecoration(
                hintText: l.chatComposerAssistTemplateTitle,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('chat-composer-assist-template-body-field'),
              controller: _body,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                hintText: l.chatComposerAssistTemplateBody,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SegmentedButton<String>(
                    segments: [
                      ButtonSegment(
                        value: 'workspace',
                        label: Text(l.chatComposerAssistTemplateScopeWorkspace),
                      ),
                      ButtonSegment(
                        value: 'global',
                        label: Text(l.chatComposerAssistTemplateScopeGlobal),
                      ),
                    ],
                    selected: {_scope},
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    onSelectionChanged: (values) =>
                        setState(() => _scope = values.first),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TpButton(
          variant: TpButtonVariant.ghost,
          size: TpControlSize.small,
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.chatComposerAssistTemplateCancel),
        ),
        TpButton(
          key: const ValueKey('chat-composer-assist-template-save'),
          size: TpControlSize.small,
          onPressed: _submit,
          child: Text(l.chatComposerAssistTemplateSave),
        ),
      ],
    );
  }
}
