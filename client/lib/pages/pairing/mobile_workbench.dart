import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../cubits/pairing_client_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import 'paired_new_tab.dart';
import 'git/mobile_git_page.dart';
import 'mobile_graph_assignment.dart';
import 'mobile_layout.dart';
import 'mobile_graph_timeline.dart';
import 'mobile_graph_templates.dart';
import 'pairing_sheet_parts.dart';

import 'pairing_reconnect_strip.dart';
import 'mobile_transfer_bar.dart';

part 'mobile_agent_board.dart';
part 'mobile_file_editor.dart';
part 'mobile_graph_board.dart';
part 'mobile_workbench_browser.dart';

typedef _Data = Map<String, Object?>;

/// All operations from this route are pinned to the subscription it opened on.
class MobileWorkbench extends StatefulWidget {
  const MobileWorkbench({
    super.key,
    required this.cubit,
    required this.catalogId,
    required this.chat,
    required this.supported,
  });
  final PairingClientCubit cubit;
  final String catalogId;
  final bool chat, supported;
  @override
  State<MobileWorkbench> createState() => _MobileWorkbenchState();
}

class _MobileWorkbenchState extends State<MobileWorkbench> {
  PairingClientCubit get client => widget.cubit;
  bool _acting = false;
  late int _generation = client.state.connectGeneration;
  bool get current =>
      mounted &&
      !client.isClosed &&
      !client.state.reconnecting &&
      client.state.activeCatalogId == widget.catalogId &&
      client.state.connectGeneration == _generation;
  int _tab = 0;
  int _refresh = 0;
  final _prompt = TextEditingController();
  final _selected = <String>{};
  final _history = TextEditingController();
  final _name = TextEditingController();
  final _minutes = TextEditingController(text: '30');
  bool _repeat = false, _persist = false;
  @override
  void initState() {
    super.initState();
    _name.text = client.state.mirroredPaneTitle ?? '';
    unawaited(client.refreshWorkspaces());
  }

  @override
  void dispose() {
    for (final field in [_prompt, _history, _name, _minutes]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<_Data> call(String action, [_Data args = const {}]) {
    if (!current) throw StateError('Inactive workbench');
    return client.workbench(widget.catalogId, action, args);
  }

  void notify(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> perform(Future<void> Function() run) async {
    if (_acting || !current) return;
    setState(() => _acting = true);
    try {
      await run();
    } on Object {
      if (mounted) notify(context.l10n.mobileWorkbenchFailed);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> openPane(String id) async {
    if (!current) return;
    if (id != widget.catalogId) await client.openSession(id);
    if (mounted && client.state.activeCatalogId == id) Navigator.pop(context);
  }

  Future<bool> confirm(String title, String detail) async {
    final l = context.l10n;
    return await showTpDialog<bool>(
          context: context,
          builder: (context) => TpDialog(
            maxWidth: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TpDialogHeader(title: title),
                Flexible(child: SingleChildScrollView(child: Text(detail))),
                const SizedBox(height: MobileLayout.inset),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: MobileLayout.smallGap,
                  children: [
                    TpButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(l.cancel),
                    ),
                    TpButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(l.confirm),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  void reload() => setState(() => _refresh++);
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tabs = [
      (Icons.view_carousel_outlined, l.mobileSessions, 0),
      (Icons.smart_toy_outlined, l.mobileAgents, 1),
      (Icons.account_tree_outlined, l.mobileGraphTab, 5),
      (Icons.folder_outlined, l.mobileFiles, 2),
      (Icons.difference_outlined, l.mobileGit, 3),
      (Icons.history, l.mobileHistory, 4),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.mobileWorkbench),
            if (client.state.mirroredPaneTitle case final title?)
              Text(
                title,
                style: Theme.of(context).textTheme.labelMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          if (_tab == 2)
            IconButton(
              tooltip: l.mobileTransferUpload,
              icon: const Icon(Icons.upload_file),
              onPressed: _acting
                  ? null
                  : () => unawaited(client.transfers.pick(widget.catalogId)),
            ),
          IconButton(
            tooltip: l.mobileReload,
            icon: const Icon(Icons.refresh),
            onPressed: _acting
                ? null
                : () {
                    unawaited(client.refreshWorkspaces());
                    reload();
                  },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: Row(
            children: [
              for (final tab in tabs)
                Expanded(
                  child: Semantics(
                    selected: tab.$3 == _tab,
                    button: true,
                    child: InkWell(
                      onTap: _acting
                          ? null
                          : () => setState(() => _tab = tab.$3),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: MobileLayout.touch,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                tab.$1,
                                size: 22,
                                color: tab.$3 == _tab
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tab.$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: tab.$3 == _tab
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: BlocConsumer<PairingClientCubit, PairingClientState>(
              bloc: client,
              listenWhen: (a, b) => a.connectGeneration != b.connectGeneration,
              listener: (_, state) {
                if (state.activeCatalogId == widget.catalogId) {
                  setState(() {
                    _generation = state.connectGeneration;
                    _refresh++;
                  });
                }
              },
              builder: (context, state) {
                if (state.reconnecting) {
                  return Column(
                    children: [
                      PairingReconnectStrip(cubit: client),
                      MobileTransferBar(cubit: client.transfers),
                      Expanded(
                        child: Center(child: Text(l.mobileOfflineReadOnly)),
                      ),
                    ],
                  );
                }
                if (!current) return Center(child: Text(l.mobileRefreshNeeded));
                return Column(
                  children: [
                    if (_acting) const LinearProgressIndicator(),
                    MobileTransferBar(cubit: client.transfers),
                    Expanded(
                      child: AbsorbPointer(
                        absorbing: _acting,
                        child: _tab == 0
                            ? _panes(state)
                            : _tab == 5
                            ? _MobileGraphBoard(
                                key: ValueKey(_refresh),
                                host: this,
                              )
                            : !widget.supported
                            ? Center(child: Text(l.mobileWorkbenchFailed))
                            : _tab == 3
                            ? MobileGitPanel(
                                key: ValueKey(_refresh),
                                cubit: client,
                                catalogId: widget.catalogId,
                              )
                            : _WorkbenchBrowser(
                                key: ValueKey((_tab, _refresh)),
                                host: this,
                                tab: _tab,
                              ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _panes(PairingClientState state) {
    final l = context.l10n;
    return ListView(
      padding: MobileLayout.pagePadding,
      children: [
        if (widget.supported) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: MobileLayout.gap),
            child: Text(
              l.mobilePaneActions,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          Wrap(
            spacing: MobileLayout.smallGap,
            runSpacing: MobileLayout.smallGap,
            children: [
              ActionChip(
                avatar: const Icon(Icons.add),
                label: Text(l.newTabTitle),
                onPressed: () async {
                  final launch = await showPairedNewTab(context, client);
                  if (!current || launch == null) return;
                  await perform(
                    () async => openPane(
                      (await call('launch', {'launch': launch}))['catalogId']
                          as String,
                    ),
                  );
                },
              ),
              ActionChip(
                avatar: Icon(
                  widget.chat ? Icons.terminal : Icons.chat_outlined,
                ),
                label: Text(widget.chat ? l.mobileToTerminal : l.mobileToChat),
                onPressed: () => perform(() async {
                  await call('view', {
                    'mode': widget.chat ? 'terminal' : 'chat',
                  });
                  if (mounted && current) Navigator.pop(context);
                }),
              ),
            ],
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(l.mobileRename),
            leading: const Icon(Icons.edit_outlined),
            children: [
              Row(
                children: [
                  Expanded(
                    child: TpInput(
                      controller: _name,
                      decoration: InputDecoration(hintText: l.mobileRename),
                    ),
                  ),
                  const SizedBox(width: MobileLayout.smallGap),
                  TpButton(
                    onPressed: () => perform(() async {
                      await call('rename', {'name': _name.text});
                      await client.refreshWorkspaces();
                    }),
                    child: Text(l.save),
                  ),
                ],
              ),
            ],
          ),
        ],
        const SizedBox(height: MobileLayout.sectionGap),
        Padding(
          padding: const EdgeInsets.only(bottom: MobileLayout.smallGap),
          child: Text(
            l.mobileSwitchPane,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        for (final workspace in state.workspaces)
          if (workspace.panes.any((p) => p.live)) ...[
            Padding(
              padding: const EdgeInsets.only(
                top: MobileLayout.sectionGap,
                bottom: MobileLayout.smallGap,
              ),
              child: Text(
                workspace.title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            for (final pane in workspace.panes)
              if (pane.live && pane.catalogId != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: MobileLayout.row,
                  selected: pane.catalogId == widget.catalogId,
                  leading: Icon(
                    pane.catalogId == widget.catalogId
                        ? Icons.radio_button_checked
                        : pane.isChat
                        ? Icons.forum_outlined
                        : Icons.terminal,
                    size: 22,
                    semanticLabel: pane.isChat
                        ? l.newPaneModeChat
                        : l.newPaneModeTerminal,
                  ),
                  title: Text(
                    pane.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    pane.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => perform(() => openPane(pane.catalogId!)),
                ),
          ],
      ],
    );
  }
}
