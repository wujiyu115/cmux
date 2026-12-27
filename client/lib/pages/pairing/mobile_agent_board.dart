part of 'mobile_workbench.dart';

class _MobileAgentBoard extends StatefulWidget {
  const _MobileAgentBoard({
    required this.host,
    required this.items,
    required this.refresh,
  });
  final _MobileWorkbenchState host;
  final List<_Data> items;
  final Future<void> Function() refresh;
  @override
  State<_MobileAgentBoard> createState() => _MobileAgentBoardState();
}

class _MobileAgentBoardState extends State<_MobileAgentBoard> {
  _MobileWorkbenchState get host => widget.host;
  @override
  void initState() {
    super.initState();
    host._selected.retainAll(
      widget.items
          .where((a) => a['ready'] == true)
          .map((a) => a['id'] as String)
          .toSet(),
    );
  }

  Future<void> _submit() async {
    final l = context.l10n;
    final total = host._selected.length;
    final prompt = host._prompt.text.trim();
    final minutes = int.tryParse(host._minutes.text);
    if (prompt.isEmpty ||
        total == 0 ||
        host._repeat && (minutes == null || minutes < 1 || minutes > 10080)) {
      host.notify(l.chatPaneSendFailed);
      return;
    }
    await host.perform(() async {
      final result = await host.call(host._repeat ? 'schedule' : 'dispatch', {
        'ids': host._selected.toList(),
        'prompt': prompt,
        if (host._repeat) ...{'minutes': minutes, 'persist': host._persist},
      });
      final sent = (result['sent'] as List).cast<String>();
      if (!mounted) return;
      host._selected.removeAll(sent);
      if (sent.length == total) host._prompt.clear();
      host.notify(l.mobileTasksSent(sent.length, total));
      await widget.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return RefreshIndicator(
      onRefresh: widget.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: MobileLayout.pagePadding,
        children: [
          for (final item in widget.items) _agent(item),
          const SizedBox(height: MobileLayout.sectionGap),
          TpTextarea(
            controller: host._prompt,
            minHeight: 90,
            maxHeight: 180,
            resizable: false,
            decoration: InputDecoration(hintText: l.agentTask),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: MobileLayout.row,
            value: host._repeat,
            title: Text(l.agentSchedule),
            onChanged: (v) => setState(() => host._repeat = v == true),
          ),
          if (host._repeat) ...[
            TpInput(
              controller: host._minutes,
              decoration: InputDecoration(
                labelText: l.agentMinutes,
                hintText: '1 – 10080',
              ),
              keyboardType: TextInputType.number,
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              minTileHeight: MobileLayout.row,
              value: host._persist,
              title: Text(l.chatScheduleRestore),
              subtitle: Text(l.chatScheduleHint),
              onChanged: (v) => setState(() => host._persist = v == true),
            ),
          ],
          TpButton(
            onPressed: host._selected.isEmpty ? null : _submit,
            child: Text(host._repeat ? l.agentSchedule : l.agentRunSelected),
          ),
        ],
      ),
    );
  }

  Widget _agent(_Data item) {
    final l = context.l10n;
    final id = item['id'] as String;
    final reply = item['reply'] as String;
    final state = item['waiting'] == true
        ? l.agentWaiting
        : item['failed'] == true
        ? l.agentFailed
        : item['busy'] == true
        ? l.agentRunning
        : item['ready'] == true
        ? l.agentReady
        : l.chatPaneStartingRpc;
    final job = item['job'] as _Data?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: MobileLayout.row,
          leading: Checkbox(
            value: host._selected.contains(id),
            onChanged: item['ready'] != true
                ? null
                : (v) => setState(() {
                    if (v == true) {
                      host._selected.add(id);
                    } else {
                      host._selected.remove(id);
                    }
                  }),
          ),
          title: Text(
            '${item['family']} · ${item['title']}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            [
              state,
              item['model'],
              if (item['tokens'] != null)
                '${l.agentProfileUsage} ${item['tokens']}',
            ].whereType<String>().join(' · '),
          ),
          trailing: const Icon(Icons.open_in_new, size: 22),
          onTap: () => host.perform(() => host.openPane('ws:$id')),
        ),
        if (reply.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: MobileLayout.smallGap),
            child: SelectableText(reply, maxLines: 4),
          ),
        if (job != null) _schedule(id, job),
        const Divider(),
      ],
    );
  }

  Widget _schedule(String id, _Data job) {
    final l = context.l10n;
    final paused = job['paused'] == true;
    Future<void> update({bool remove = false}) async {
      if (remove &&
          !await host.confirm(l.mobileJobRemove, job['prompt'] as String)) {
        return;
      }
      if (!mounted) return;
      await host.perform(() async {
        await host.call('job', {
          'id': id,
          'anchor': job['anchor'],
          'remove': remove,
          'paused': !paused,
        });
        await widget.refresh();
      });
    }

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: Icon(paused ? Icons.pause_circle_outline : Icons.schedule),
      title: Text(
        job['prompt'] as String,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${l.agentMinutes} ${job['minutes']} · ${paused
            ? l.agentPause
            : job['persist'] == true
            ? l.chatScheduleRestore
            : l.agentSchedule}',
      ),
      children: [
        Wrap(
          spacing: MobileLayout.smallGap,
          runSpacing: MobileLayout.smallGap,
          children: [
            TpButton(
              onPressed: () => update(),
              child: Text(paused ? l.agentResume : l.agentPause),
            ),
            TpButton(
              onPressed: () => update(remove: true),
              child: Text(l.agentRemove),
            ),
          ],
        ),
        if ((job['runs'] as List).isNotEmpty) Text(l.mobileTaskHistory),
        for (final run in (job['runs'] as List).cast<_Data>())
          ListTile(
            dense: true,
            minTileHeight: MobileLayout.touch,
            title: Text(
              '${DateTime.fromMillisecondsSinceEpoch(run['at'] as int).toString().split('.').first} · ${switch (run['status']) {
                'running' => l.agentRunning,
                'completed' => l.agentDone,
                'skipped' => l.agentSkipped,
                _ => l.agentFailed,
              }}',
            ),
            subtitle: run['detail'] == null
                ? null
                : Text(run['detail'] as String),
          ),
      ],
    );
  }
}
