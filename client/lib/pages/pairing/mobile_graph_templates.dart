import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import 'mobile_layout.dart';

/// Collapsible task-graph template manager for the paired mobile workbench.
///
/// The panel is lazy: it sends nothing until the user expands it. It only ever
/// talks to the desktop host through [call] (`list` / `save` / `apply` /
/// `delete`) and reloads the graph snapshot through [refresh] after a
/// mutation. Templates never carry graph bodies, prompts, or commands — the
/// list response holds only id / name / count.
///
/// Isolation is driven by the host snapshot: [state] belongs to the workspace
/// the phone is currently subscribed to, and every mutation must carry the
/// exact `templateTicket` returned by the latest `list` response. If the list
/// ticket and the graph snapshot ticket disagree, the panel refreshes the
/// graph once, re-reads the list, and otherwise stays stale until the user
/// refreshes.
class MobileGraphTemplates extends StatefulWidget {
  const MobileGraphTemplates({
    super.key,
    required this.state,
    required this.call,
    required this.refresh,
    required this.enabled,
  });

  /// Graph snapshot of the current workspace. Keys used here:
  /// `templateTicket` (String), `tasks` (List), `paused` (bool),
  /// `workspaceMutation` (bool).
  final Map<String, Object?> state;

  /// Host bridge: `{'op': 'list'}`, `{'op': 'save', 'name': ..., 'ticket': ...}`,
  /// `{'op': 'apply', 'id': ..., 'ticket': ...}`,
  /// `{'op': 'delete', 'id': ..., 'ticket': ...}`.
  final Future<Map<String, Object?>> Function(Map<String, Object?> args) call;

  /// Re-reads the graph snapshot after a mutation.
  final Future<void> Function() refresh;

  /// True only when the desktop host supports templates and the template
  /// store is available. When false the panel renders a hint and never
  /// requests anything.
  final bool enabled;

  @override
  State<MobileGraphTemplates> createState() => _MobileGraphTemplatesState();
}

class _GraphTemplate {
  const _GraphTemplate({
    required this.id,
    required this.name,
    required this.count,
  });

  final String id;
  final String name;
  final int count;
}

class _MobileGraphTemplatesState extends State<MobileGraphTemplates> {
  static const int _maxListedTemplates = 20;
  static const int _maxGraphTasks = 50;
  static const int _maxNameLength = 80;

  final TextEditingController _name = TextEditingController();

  bool _open = false;
  bool _loading = false;
  bool _busy = false;
  bool _stale = false;
  bool _loadFailed = false;
  String? _error;
  String? _status;
  List<_GraphTemplate> _items = const [];
  String? _ticket;

  /// Invalidation counter for every async hop. Any collapse, disable, or new
  /// request bumps it so late results are dropped instead of applied.
  int _epoch = 0;

  @override
  void dispose() {
    _epoch++;
    _name.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(MobileGraphTemplates oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      if (oldWidget.enabled) {
        _epoch++;
        _open = false;
        _loading = false;
        _busy = false;
        _stale = false;
        _loadFailed = false;
        _error = null;
        _status = null;
        _items = const [];
        _ticket = null;
        _name.clear();
      }
      return;
    }
    if (_ticket != null &&
        !_busy &&
        !_loading &&
        !_stale &&
        _ticket != _stateTicket) {
      _ticket = null;
      _stale = true;
      _error = null;
    }
  }

  String? get _stateTicket {
    final value = widget.state['templateTicket'];
    return value is String && value.isNotEmpty ? value : null;
  }

  int get _taskCount {
    final value = widget.state['tasks'];
    return value is List ? value.length : 0;
  }

  bool get _workspaceBusy => widget.state['workspaceMutation'] == true;

  bool get _paused => widget.state['paused'] == true;

  bool get _ticketFresh =>
      _ticket != null && _ticket == _stateTicket && !_stale;

  void _toggle() {
    if (!widget.enabled) return;
    if (_open) {
      _epoch++;
      setState(() {
        _open = false;
        _loading = false;
        _busy = false;
        _stale = false;
        _loadFailed = false;
        _error = null;
        _status = null;
        _items = const [];
        _ticket = null;
      });
      return;
    }
    setState(() {
      _open = true;
      _error = null;
      _status = null;
    });
    unawaited(_loadList());
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _status = null;
    });
  }

  void _markStale() {
    if (!mounted) return;
    setState(() {
      _ticket = null;
      _stale = true;
      _error = null;
      _status = null;
    });
  }

  List<_GraphTemplate> _parseItems(Object? raw) {
    if (raw is! List) return const [];
    final parsed = <_GraphTemplate>[];
    for (final entry in raw) {
      if (parsed.length >= _maxListedTemplates) break;
      if (entry is! Map) continue;
      final id = entry['id'];
      final name = entry['name'];
      if (id is! String || id.isEmpty || name is! String) continue;
      final count = entry['count'];
      parsed.add(
        _GraphTemplate(id: id, name: name, count: count is int ? count : 0),
      );
    }
    return parsed;
  }

  Future<void> _loadList({bool allowAutoRefresh = true}) async {
    if (!mounted || !widget.enabled) return;
    final l = context.l10n;
    final epoch = ++_epoch;
    setState(() {
      _loading = true;
      _error = null;
      _loadFailed = false;
      _stale = false;
    });
    Map<String, Object?> result;
    try {
      result = await widget.call(const {'op': 'list'});
    } on Object {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
        _ticket = null;
        _items = const [];
        _error = l.mobileGraphTemplateLoadFailed;
      });
      return;
    }
    if (!mounted || epoch != _epoch) return;
    if (result['ok'] != true) {
      setState(() {
        _loading = false;
        _loadFailed = true;
        _ticket = null;
        _items = const [];
        _error = l.mobileGraphTemplateLoadFailed;
      });
      return;
    }
    final items = _parseItems(result['items']);
    final rawTicket = result['templateTicket'];
    final listTicket = rawTicket is String ? rawTicket : '';
    if (listTicket.isNotEmpty && listTicket == _stateTicket) {
      setState(() {
        _loading = false;
        _stale = false;
        _loadFailed = false;
        _error = null;
        _ticket = listTicket;
        _items = items;
      });
      return;
    }
    String? refreshFailure;
    if (allowAutoRefresh) {
      var refreshed = false;
      try {
        await widget.refresh();
        refreshed = true;
      } on Object {
        refreshed = false;
        refreshFailure = l.mobileGraphTemplateRefreshFailed;
      }
      if (!mounted || epoch != _epoch) return;
      if (refreshed) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || epoch != _epoch) return;
        await _loadList(allowAutoRefresh: false);
        return;
      }
    }
    if (!mounted || epoch != _epoch) return;
    setState(() {
      _loading = false;
      _stale = true;
      _ticket = null;
      _items = items;
      _error = refreshFailure;
    });
  }

  Future<void> _onSave() async {
    if (_busy || _loading) return;
    final l = context.l10n;
    if (_workspaceBusy) {
      _fail(l.mobileGraphTemplateWorkspaceBusy);
      return;
    }
    if (_taskCount <= 0) {
      _fail(l.mobileGraphTemplateNeedTasks);
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      _fail(l.mobileGraphTemplateNameRequired);
      return;
    }
    if (name.length > _maxNameLength) {
      _fail(l.mobileGraphTemplateNameTooLong);
      return;
    }
    if (!_ticketFresh) {
      _markStale();
      return;
    }
    await _mutate(
      args: {'op': 'save', 'name': name, 'ticket': _ticket!},
      success: l.mobileGraphTemplateSaved,
      failure: l.mobileGraphTemplateSaveFailed,
      onSuccess: _name.clear,
    );
  }

  bool _applyAllowed(_GraphTemplate item, AppLocalizations l) {
    if (_workspaceBusy) {
      _fail(l.mobileGraphTemplateWorkspaceBusy);
      return false;
    }
    if (!_paused) {
      _fail(l.mobileGraphTemplateNeedPaused);
      return false;
    }
    if (_taskCount + item.count > _maxGraphTasks) {
      _fail(l.mobileGraphTemplateTooMany);
      return false;
    }
    if (!_ticketFresh) {
      _markStale();
      return false;
    }
    return true;
  }

  Future<void> _onApply(_GraphTemplate item) async {
    if (_busy || _loading) return;
    final l = context.l10n;
    if (!_applyAllowed(item, l)) return;
    final review = _epoch;
    final confirmed = await _confirm(
      item: item,
      title: l.mobileGraphTemplateApplyConfirmTitle,
      body: l.mobileGraphTemplateApplyConfirmBody,
      confirmLabel: l.mobileGraphTemplateConfirm,
      confirmKey: const ValueKey('mobileGraphTemplateConfirmApply'),
    );
    if (!mounted || !confirmed || review != _epoch || !widget.enabled) return;
    if (_busy || _loading) return;
    if (!_applyAllowed(item, l)) return;
    await _mutate(
      args: {'op': 'apply', 'id': item.id, 'ticket': _ticket!},
      success: l.mobileGraphTemplateApplied,
      failure: l.mobileGraphTemplateApplyFailed,
    );
  }

  Future<void> _onDelete(_GraphTemplate item) async {
    if (_busy || _loading) return;
    final l = context.l10n;
    if (_workspaceBusy) {
      _fail(l.mobileGraphTemplateWorkspaceBusy);
      return;
    }
    if (!_ticketFresh) {
      _markStale();
      return;
    }
    final review = _epoch;
    final confirmed = await _confirm(
      item: item,
      title: l.mobileGraphTemplateDeleteConfirmTitle,
      body: l.mobileGraphTemplateDeleteConfirmBody,
      confirmLabel: l.mobileGraphTemplateConfirm,
      confirmKey: const ValueKey('mobileGraphTemplateConfirmDelete'),
    );
    if (!mounted || !confirmed || review != _epoch || !widget.enabled) return;
    if (_busy || _loading) return;
    if (_workspaceBusy) {
      _fail(l.mobileGraphTemplateWorkspaceBusy);
      return;
    }
    if (!_ticketFresh) {
      _markStale();
      return;
    }
    await _mutate(
      args: {'op': 'delete', 'id': item.id, 'ticket': _ticket!},
      success: l.mobileGraphTemplateDeleted,
      failure: l.mobileGraphTemplateDeleteFailed,
    );
  }

  Future<void> _mutate({
    required Map<String, Object?> args,
    required String success,
    required String failure,
    VoidCallback? onSuccess,
  }) async {
    if (_busy) return;
    final l = context.l10n;
    final epoch = ++_epoch;
    setState(() {
      _busy = true;
      _error = null;
      _status = null;
    });
    var ok = false;
    try {
      final result = await widget.call(args);
      if (!mounted || epoch != _epoch) return;
      ok = result['ok'] == true;
    } on Object {
      if (!mounted || epoch != _epoch) return;
      ok = false;
    }
    if (!mounted || epoch != _epoch) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = failure;
      });
      return;
    }
    onSuccess?.call();
    var refreshed = true;
    try {
      await widget.refresh();
    } on Object {
      refreshed = false;
    }
    if (!mounted || epoch != _epoch) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || epoch != _epoch) return;
    if (!refreshed) {
      setState(() {
        _busy = false;
        _error = l.mobileGraphTemplateRefreshFailed;
      });
      return;
    }
    setState(() {
      _busy = false;
      _error = null;
      _status = success;
    });
    await _loadList();
  }

  Future<bool> _confirm({
    required _GraphTemplate item,
    required String title,
    required String body,
    required String confirmLabel,
    required Key confirmKey,
  }) async {
    final l = context.l10n;
    final result = await showTpDialog<bool>(
      context: context,
      builder: (dialogContext) => TpDialog(
        maxWidth: 420,
        scrollable: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(dialogContext).textTheme.titleMedium),
            const SizedBox(height: MobileLayout.smallGap),
            Text(
              '${item.name} · ${item.count} ${l.mobileGraphTemplateTaskUnit}',
            ),
            const SizedBox(height: MobileLayout.gap),
            Text(body),
            const SizedBox(height: MobileLayout.inset),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: MobileLayout.smallGap,
              runSpacing: MobileLayout.smallGap,
              children: [
                TpButton(
                  key: const ValueKey('mobileGraphTemplateConfirmCancel'),
                  variant: TpButtonVariant.ghost,
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(l.mobileGraphTemplateCancel),
                ),
                TpButton(
                  key: confirmKey,
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(confirmLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return TpCard.outlined(
      borderRadius: MobileLayout.radius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('mobileGraphTemplateHeader'),
            onTap: widget.enabled ? _toggle : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: MobileLayout.touch),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: MobileLayout.inset,
                  vertical: MobileLayout.smallGap,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.library_books_outlined,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: MobileLayout.smallGap),
                    Expanded(
                      child: Text(
                        l.mobileGraphTemplateTitle,
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (widget.enabled)
                      Icon(
                        _open ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (!widget.enabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MobileLayout.inset,
                0,
                MobileLayout.inset,
                MobileLayout.inset,
              ),
              child: Text(
                l.mobileGraphTemplateUnavailable,
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (widget.enabled && _open)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MobileLayout.inset,
                0,
                MobileLayout.inset,
                MobileLayout.inset,
              ),
              child: _buildBody(context),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final ready = _ticketFresh && !_workspaceBusy && !_busy && !_loading;
    final canSave = ready && _taskCount > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.mobileGraphTemplateSaveNotice, style: theme.textTheme.bodySmall),
        const SizedBox(height: MobileLayout.gap),
        TpInput(
          key: const ValueKey('mobileGraphTemplateName'),
          controller: _name,
          enabled: !_busy && !_loading && !_workspaceBusy,
          decoration: InputDecoration(hintText: l.mobileGraphTemplateNameHint),
          onSubmitted: (_) => unawaited(_onSave()),
        ),
        const SizedBox(height: MobileLayout.gap),
        Wrap(
          spacing: MobileLayout.smallGap,
          runSpacing: MobileLayout.smallGap,
          children: [
            TpButton(
              key: const ValueKey('mobileGraphTemplateSave'),
              onPressed: canSave ? () => unawaited(_onSave()) : null,
              child: Text(l.mobileGraphTemplateSave),
            ),
            if (_stale || _loadFailed)
              TpButton(
                key: const ValueKey('mobileGraphTemplateRefresh'),
                variant: TpButtonVariant.outline,
                onPressed: _busy || _loading
                    ? null
                    : () => unawaited(_loadList()),
                child: Text(l.mobileGraphTemplateRefresh),
              ),
          ],
        ),
        if (_workspaceBusy)
          Padding(
            padding: const EdgeInsets.only(top: MobileLayout.smallGap),
            child: Text(
              l.mobileGraphTemplateWorkspaceBusy,
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (_loading)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.mobileGraphTemplateLoading,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        if (_stale)
          Padding(
            padding: const EdgeInsets.only(top: MobileLayout.smallGap),
            child: Text(
              l.mobileGraphTemplateStale,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.tertiary,
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: MobileLayout.smallGap),
            child: Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(top: MobileLayout.smallGap),
            child: Text(
              _status!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        if (!_loading && !_loadFailed && !_stale && _items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              l.mobileGraphTemplateEmpty,
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (_items.isNotEmpty) ...[
          const Divider(height: MobileLayout.sectionGap),
          for (final item in _items) _buildItem(context, item),
        ],
      ],
    );
  }

  Widget _buildItem(BuildContext context, _GraphTemplate item) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final base = _ticketFresh && !_workspaceBusy && !_busy && !_loading;
    final canApply =
        base &&
        _paused &&
        item.count > 0 &&
        _taskCount + item.count <= _maxGraphTasks;
    final canDelete = base;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MobileLayout.smallGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              const SizedBox(width: MobileLayout.smallGap),
              TpStatusBadge(
                label: '${item.count} ${l.mobileGraphTemplateTaskUnit}',
              ),
            ],
          ),
          const SizedBox(height: MobileLayout.smallGap),
          Wrap(
            spacing: MobileLayout.smallGap,
            runSpacing: MobileLayout.smallGap,
            children: [
              TpButton(
                key: ValueKey('mobileGraphTemplateApply:${item.id}'),
                variant: TpButtonVariant.outline,
                onPressed: canApply ? () => unawaited(_onApply(item)) : null,
                child: Text(l.mobileGraphTemplateApply),
              ),
              TpButton(
                key: ValueKey('mobileGraphTemplateDelete:${item.id}'),
                variant: TpButtonVariant.destructive,
                onPressed: canDelete ? () => unawaited(_onDelete(item)) : null,
                child: Text(l.mobileGraphTemplateDelete),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
