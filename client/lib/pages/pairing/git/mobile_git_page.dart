import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../cubits/pairing_client_cubit.dart';
import '../../../l10n/l10n_extensions.dart';
import '../mobile_layout.dart';
import 'mobile_git_changes.dart';
import 'mobile_git_history.dart';
import 'mobile_git_models.dart';

/// Standalone source-control page bound to the mirrored pane [catalogId].
///
/// Pushed by the mirror page; every read and write goes through [cubit]'s
/// workbench channel with the ticket the host issued for that pane only.
Future<void> showMobileGitPage(
  BuildContext context,
  PairingClientCubit cubit,
  String catalogId,
) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MobileGitPage(cubit: cubit, catalogId: catalogId),
    ),
  );
}

class MobileGitPage extends StatelessWidget {
  const MobileGitPage({
    super.key,
    required this.cubit,
    required this.catalogId,
  });

  final PairingClientCubit cubit;
  final String catalogId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.mobileGit)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: MobileGitPanel(cubit: cubit, catalogId: catalogId),
          ),
        ),
      ),
    );
  }
}

/// Source control body shared by [MobileGitPage] and the paired workbench Git
/// tab. Changes and commit history live side by side but stay independent of
/// the pane's session history; the history tab only appears once a modern host
/// has issued a ticket.
class MobileGitPanel extends StatefulWidget {
  const MobileGitPanel({
    super.key,
    required this.cubit,
    required this.catalogId,
  });

  final PairingClientCubit cubit;
  final String catalogId;

  @override
  State<MobileGitPanel> createState() => _MobileGitPanelState();
}

class _MobileGitPanelState extends State<MobileGitPanel> {
  late int _generation = widget.cubit.state.connectGeneration;
  MobileGitHostCapabilities? _caps;
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<PairingClientCubit, PairingClientState>(
      bloc: widget.cubit,
      listenWhen: (a, b) =>
          a.connectGeneration != b.connectGeneration ||
          a.activeCatalogId != b.activeCatalogId,
      listener: (context, state) {
        if (state.activeCatalogId == widget.catalogId &&
            state.connectGeneration != _generation) {
          // A reconnect re-issues tickets: drop the old one and let the
          // changes view re-read the snapshot. Drafts live in a separate store
          // so the composer survives this.
          setState(() {
            _generation = state.connectGeneration;
            _caps = null;
            _tab = 0;
          });
        }
      },
      builder: (context, state) {
        final caps = _caps;
        return Column(
          children: [
            if (caps != null) _tabBar(context),
            Expanded(
              child: _tab == 1 && caps != null
                  ? MobileGitHistoryView(
                      cubit: widget.cubit,
                      catalogId: widget.catalogId,
                      generation: _generation,
                      ticket: caps.ticket,
                      hasGraph: caps.hasGraph,
                    )
                  : MobileGitChangesView(
                      key: ValueKey((widget.catalogId, _generation)),
                      cubit: widget.cubit,
                      catalogId: widget.catalogId,
                      generation: _generation,
                      onCapabilitiesChanged: (value) {
                        if (!mounted || (value?.sameAs(_caps) ?? false)) return;
                        setState(() {
                          _caps = value;
                          if (value == null) _tab = 0;
                        });
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _tabBar(BuildContext context) {
    final l = context.l10n;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Row(
          children: [_tabButton(0, l.gitChanges), _tabButton(1, l.scmPHistory)],
        ),
      ),
    );
  }

  Widget _tabButton(int index, String label) {
    final selected = _tab == index;
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () => setState(() => _tab = index),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: MobileLayout.touch),
            child: Center(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  color: selected ? scheme.primary : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
