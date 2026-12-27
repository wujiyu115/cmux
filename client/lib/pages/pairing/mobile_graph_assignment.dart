import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import 'mobile_layout.dart';

typedef _Entry = ({String task, String pane, String title, String label});

/// Collapsible pane-assignment panel for the paired mobile task graph.
///
/// The panel is lazy: expanding it sends nothing. It only talks to the desktop
/// through [call] (`preview` / `apply`) and reloads the graph snapshot through
/// [refresh] after a successful apply. The phone can never invent its own
/// binding — `preview` only carries the ordered pane ids and `apply` only
/// carries the ticket the host issued for that exact preview — and nothing
/// here starts the graph.
///
/// A selection change, collapse, graph change or expired ticket discards the
/// preview and bumps an epoch counter, so late answers from the host are
/// dropped instead of applied.
class MobileGraphAssignment extends StatefulWidget {
  const MobileGraphAssignment({
    super.key,
    required this.state,
    required this.call,
    required this.refresh,
    required this.enabled,
  });

  /// Graph snapshot of the current workspace. Keys used here:
  /// `assignmentVersion` (int), `paused` (bool), `running` (int),
  /// `workspaceMutation` (bool), `workers` / `tasks` (List of maps).
  final Map<String, Object?> state;

  /// Host bridge: `{'op': 'preview', 'panes': [paneId, ...]}` and
  /// `{'op': 'apply', 'ticket': ticket}`.
  final Future<Map<String, Object?>> Function(Map<String, Object?> args) call;

  /// Re-reads the graph snapshot after a successful apply.
  final Future<void> Function() refresh;

  /// True only when the desktop host supports assignment. When false the panel
  /// renders a hint and never requests anything.
  final bool enabled;

  @override
  State<MobileGraphAssignment> createState() => _MobileGraphAssignmentState();
}

class _MobileGraphAssignmentState extends State<MobileGraphAssignment> {
  static const double _maxChipLabelWidth = 200;

  bool _open = false;
  bool _previewing = false;
  bool _applying = false;
  bool _voided = false;
  String? _error;
  String? _status;
  String? _ticket;
  List<_Entry> _entries = const [];
  final List<String> _selected = [];
  String _signature = '';

  /// Invalidation counter for every async hop (preview / apply / refresh).
  int _epoch = 0;

  bool get _dirty =>
      _open ||
      _ticket != null ||
      _previewing ||
      _applying ||
      _voided ||
      _error != null ||
      _status != null ||
      _selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _signature = _signatureOf(widget.state);
  }

  @override
  void dispose() {
    _epoch++;
    super.dispose();
  }

  @override
  void didUpdateWidget(MobileGraphAssignment oldWidget) {
    super.didUpdateWidget(oldWidget);
    final signature = _signatureOf(widget.state);
    if (!_supported) {
      if (_dirty) _reset();
      _signature = signature;
      return;
    }
    if (signature == _signature) return;
    _signature = signature;
    // An in-flight apply owns its epoch and refreshes the snapshot itself.
    if (_applying) return;
    if (_ticket == null && !_previewing) return;
    _epoch++;
    _clearPreview();
    _voided = true;
  }

  List<Map<String, Object?>> _maps(Object? raw) => [
    if (raw is List)
      for (final item in raw)
        if (item is Map) item.cast<String, Object?>(),
  ];

  List<Map<String, Object?>> get _tasks => _maps(widget.state['tasks']);

  List<Map<String, Object?>> get _panes => _maps(widget.state['workers']);

  bool get _paused => widget.state['paused'] == true;

  bool get _workspaceBusy => widget.state['workspaceMutation'] == true;

  bool get _running {
    final value = widget.state['running'];
    return value is int && value > 0;
  }

  bool get _supported =>
      widget.enabled && widget.state['assignmentVersion'] == 1;

  bool get _available => _supported && _paused && !_running && !_workspaceBusy;

  String _signatureOf(Map<String, Object?> state) => [
    '${state['assignmentVersion']}',
    '${state['paused'] == true}',
    '${state['running'] is int ? state['running'] : 0}',
    '${state['workspaceMutation'] == true}',
    for (final task in _maps(state['tasks']))
      't:${_text(task, 'id')}:${_text(task, 'title')}',
    for (final pane in _maps(state['workers']))
      'p:${_text(pane, 'id')}:${_text(pane, 'label')}',
  ].join('|');

  String _text(Map<String, Object?> map, String key) {
    final value = map[key];
    return value is String ? value.trim() : '';
  }

  /// Display name, falling back to a localized position for empty names.
  String _name(String prefix, String raw, int index) {
    final text = raw.trim();
    return text.isNotEmpty ? text : '$prefix ${index >= 0 ? index + 1 : 1}';
  }

  String _entryText(AppLocalizations l, _Entry entry) {
    final task = _tasks.indexWhere((map) => _text(map, 'id') == entry.task);
    final pane = _panes.indexWhere((map) => _text(map, 'id') == entry.pane);
    final taskName = _name(l.mobileGraphAssignmentTask, entry.title, task);
    final paneName = _name(l.mobileGraphAssignmentPane, entry.label, pane);
    return '$taskName → $paneName';
  }

  String _unavailable(AppLocalizations l) => _workspaceBusy
      ? l.mobileGraphTemplateWorkspaceBusy
      : l.mobileGraphAssignmentNeedPaused;

  void _clearPreview() {
    _previewing = false;
    _ticket = null;
    _entries = const [];
    _voided = false;
    _error = null;
    _status = null;
  }

  void _reset() {
    _epoch++;
    _open = false;
    _applying = false;
    _clearPreview();
    _selected.clear();
  }

  void _select(String id) {
    if (_applying || id.isEmpty) return;
    _epoch++;
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
      _clearPreview();
    });
  }

  void _toggle() {
    if (!_supported || _applying) return;
    final next = !_open;
    _epoch++;
    setState(() {
      _open = next;
      _clearPreview();
      if (!next) _selected.clear();
    });
  }

  List<_Entry> _parseEntries(Object? raw) {
    if (raw is! List) return const [];
    final parsed = <_Entry>[];
    for (final item in raw) {
      if (parsed.length >= 50 || item is! Map) continue;
      final map = item.cast<String, Object?>();
      final task = _text(map, 'task');
      final pane = _text(map, 'pane');
      if (task.isEmpty || pane.isEmpty) continue;
      parsed.add((
        task: task,
        pane: pane,
        title: _text(map, 'title'),
        label: _text(map, 'label'),
      ));
    }
    return parsed;
  }

  Future<void> _onPreview() async {
    if (_applying || _previewing) return;
    final l = context.l10n;
    if (!_available) {
      setState(() => _error = _unavailable(l));
      return;
    }
    if (_selected.isEmpty) return;
    final epoch = ++_epoch;
    setState(() {
      _clearPreview();
      _previewing = true;
    });
    Map<String, Object?> result;
    try {
      result = await widget.call({
        'op': 'preview',
        'panes': List<String>.of(_selected),
      });
    } on Object {
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _clearPreview();
        _error = l.mobileGraphAssignmentPreviewFailed;
      });
      return;
    }
    if (!mounted || epoch != _epoch) return;
    final ticket = result['ticket'];
    final entries = _parseEntries(result['entries']);
    setState(() {
      _clearPreview();
      if (result['ok'] == true &&
          ticket is String &&
          ticket.isNotEmpty &&
          entries.isNotEmpty) {
        _ticket = ticket;
        _entries = entries;
      } else {
        _error = l.mobileGraphAssignmentPreviewFailed;
      }
    });
  }

  Future<void> _onApply() async {
    if (_applying || _previewing) return;
    final l = context.l10n;
    final ticket = _ticket;
    if (ticket == null) return;
    if (!_available) {
      _epoch++;
      setState(() {
        _clearPreview();
        _voided = true;
      });
      return;
    }
    final review = _epoch;
    final confirmed = await _confirm(l);
    if (!mounted || !confirmed || review != _epoch || !_available) return;
    if (_applying || _previewing || _ticket != ticket) return;
    final epoch = ++_epoch;
    setState(() {
      _error = null;
      _status = null;
      _applying = true;
    });
    var ok = false;
    try {
      final result = await widget.call({'op': 'apply', 'ticket': ticket});
      if (!mounted || epoch != _epoch) return;
      ok = result['ok'] == true;
    } on Object {
      if (!mounted || epoch != _epoch) return;
      ok = false;
    }
    if (!mounted || epoch != _epoch) return;
    if (!ok) {
      setState(() {
        _applying = false;
        _clearPreview();
        _error = l.mobileGraphAssignmentApplyFailed;
      });
      return;
    }
    var refreshed = true;
    try {
      await widget.refresh();
    } on Object {
      refreshed = false;
    }
    if (!mounted || epoch != _epoch) return;
    setState(() {
      _applying = false;
      _clearPreview();
      _selected.clear();
      _error = refreshed ? null : l.mobileGraphAssignmentRefreshFailed;
      _status = refreshed ? l.mobileGraphAssignmentApplied : null;
    });
  }

  Future<bool> _confirm(AppLocalizations l) async {
    final result = await showTpDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        return TpDialog(
          maxWidth: 420,
          scrollable: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.mobileGraphAssignmentConfirmTitle,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: MobileLayout.smallGap),
              Text(l.mobileGraphAssignmentConfirmBody),
              const SizedBox(height: MobileLayout.gap),
              for (final entry in _entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    _entryText(l, entry),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: MobileLayout.gap),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: MobileLayout.smallGap,
                runSpacing: MobileLayout.smallGap,
                children: [
                  TpButton(
                    key: const ValueKey('mobileGraphAssignmentConfirmCancel'),
                    variant: TpButtonVariant.ghost,
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: Text(l.mobileGraphTemplateCancel),
                  ),
                  TpButton(
                    key: const ValueKey('mobileGraphAssignmentConfirmApply'),
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: Text(l.mobileGraphTemplateConfirm),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    return result == true;
  }

  Widget _message(String text, {Color? color, Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.only(top: MobileLayout.smallGap),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final supported = _supported;
    return TpCard.outlined(
      borderRadius: MobileLayout.radius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('mobileGraphAssignmentHeader'),
            onTap: supported ? _toggle : null,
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
                      Icons.swap_horiz,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: MobileLayout.smallGap),
                    Expanded(
                      child: Text(
                        l.mobileGraphAssignmentTitle,
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (supported)
                      Icon(
                        _open ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (!supported)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                MobileLayout.inset,
                0,
                MobileLayout.inset,
                MobileLayout.inset,
              ),
              child: Text(
                l.mobileGraphAssignmentUnavailable,
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (supported && _open)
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
    final busy = _applying || _previewing;
    final canPreview = _available && !busy && _selected.isNotEmpty;
    final canApply = _available && !busy && _ticket != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.mobileGraphAssignmentNotice, style: theme.textTheme.bodySmall),
        const SizedBox(height: MobileLayout.gap),
        if (_tasks.isEmpty)
          Text(l.mobileGraphAssignmentEmpty, style: theme.textTheme.bodySmall)
        else if (_panes.isEmpty)
          Text(l.mobileGraphAssignmentNoPanes, style: theme.textTheme.bodySmall)
        else ...[
          Text(
            l.mobileGraphAssignmentSelectHint,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: MobileLayout.smallGap),
          Wrap(
            spacing: MobileLayout.smallGap,
            runSpacing: MobileLayout.smallGap,
            children: [
              for (final (index, pane) in _panes.indexed)
                _paneChip(l, index, pane),
            ],
          ),
          const SizedBox(height: MobileLayout.gap),
          if (!_available) _message(_unavailable(l)),
          Wrap(
            spacing: MobileLayout.smallGap,
            runSpacing: MobileLayout.smallGap,
            children: [
              TpButton(
                key: const ValueKey('mobileGraphAssignmentPreview'),
                onPressed: canPreview ? () => unawaited(_onPreview()) : null,
                child: Text(l.mobileGraphAssignmentPreview),
              ),
              TpButton(
                key: const ValueKey('mobileGraphAssignmentApply'),
                variant: TpButtonVariant.outline,
                onPressed: canApply ? () => unawaited(_onApply()) : null,
                child: Text(l.mobileGraphAssignmentApply),
              ),
            ],
          ),
          if (_previewing) _message(l.mobileGraphAssignmentPreviewing),
          if (_voided && _ticket == null)
            _message(
              l.mobileGraphAssignmentStale,
              color: theme.colorScheme.tertiary,
            ),
          if (_error != null) _message(_error!, color: theme.colorScheme.error),
          if (_status != null)
            _message(_status!, color: theme.colorScheme.primary),
          if (_ticket != null) ...[
            const Divider(height: MobileLayout.sectionGap),
            for (final entry in _entries)
              Padding(
                key: ValueKey('mobileGraphAssignmentEntry:${entry.task}'),
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  _entryText(l, entry),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ],
      ],
    );
  }

  Widget _paneChip(AppLocalizations l, int index, Map<String, Object?> pane) {
    final id = _text(pane, 'id');
    final order = _selected.indexOf(id);
    final name = _name(
      l.mobileGraphAssignmentPane,
      _text(pane, 'label'),
      index,
    );
    return FilterChip(
      key: ValueKey('mobileGraphAssignmentPane:$id'),
      selected: order >= 0,
      label: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxChipLabelWidth),
        child: Text(
          order >= 0 ? '${order + 1} · $name' : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      onSelected: id.isEmpty || _applying ? null : (_) => _select(id),
    );
  }
}
