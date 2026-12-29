import 'package:flutter/material.dart';

import '../../../l10n/l10n_extensions.dart';
import '../../../theme/app_fonts.dart';
import '../../../theme/app_typography_scale.dart';
import '../mobile_layout.dart';
import 'mobile_git_models.dart';
import 'mobile_git_patch.dart';

/// Unified diff of one file, tinted by its leading marker. Lines wrap instead
/// of scrolling horizontally, same reasoning as the legacy mirror diff: a long
/// line is unreadable on a phone either way.
class MobileGitDiffLines extends StatelessWidget {
  const MobileGitDiffLines({super.key, required this.diff});

  final String diff;

  @override
  Widget build(BuildContext context) {
    final lines = diff.replaceAll('\r\n', '\n').split('\n');
    final style = appMonoTextStyle(
      context,
      fontSize: context.appTypography.bodySmall,
    );
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: MobileLayout.smallGap),
      itemCount: lines.length,
      itemBuilder: (context, index) =>
          _GitDiffLine(text: lines[index], style: style),
    );
  }
}

enum _GitDiffLineKind { added, removed, hunk, header, context }

class _GitDiffLine extends StatelessWidget {
  const _GitDiffLine({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (Color? background, Color foreground) = switch (_kindOf(text)) {
      _GitDiffLineKind.added => (
        cs.primary.withValues(alpha: 0.14),
        cs.onSurface,
      ),
      _GitDiffLineKind.removed => (
        cs.error.withValues(alpha: 0.12),
        cs.onSurface,
      ),
      _GitDiffLineKind.hunk => (
        cs.surfaceContainerHighest,
        cs.onSurfaceVariant,
      ),
      _GitDiffLineKind.header => (null, cs.onSurfaceVariant),
      _GitDiffLineKind.context => (null, cs.onSurface),
    };
    return Container(
      width: double.infinity,
      color: background,
      padding: const EdgeInsets.symmetric(
        horizontal: MobileLayout.gap,
        vertical: 2,
      ),
      child: Text(text, style: style.copyWith(color: foreground)),
    );
  }

  /// `+++`/`---` are file headers and must be classified before the single
  /// character `+`/`-` body markers they start with.
  static _GitDiffLineKind _kindOf(String line) {
    if (line.startsWith('@@')) return _GitDiffLineKind.hunk;
    if (line.startsWith('+++') ||
        line.startsWith('---') ||
        line.startsWith('diff --git') ||
        line.startsWith('index ') ||
        line.startsWith('new file') ||
        line.startsWith('deleted file') ||
        line.startsWith('similarity index') ||
        line.startsWith('rename ') ||
        line.startsWith('\\')) {
      return _GitDiffLineKind.header;
    }
    if (line.startsWith('+')) return _GitDiffLineKind.added;
    if (line.startsWith('-')) return _GitDiffLineKind.removed;
    return _GitDiffLineKind.context;
  }
}

/// Full-screen diff of a single file scope (staged vs HEAD, worktree vs index,
/// or one commit's change). [load] is passed in so the same page serves the
/// legacy whole-file path and the ticket-bound `scmDiff` path.
class MobileGitDiffPage extends StatefulWidget {
  const MobileGitDiffPage({
    super.key,
    required this.title,
    required this.scopeLabel,
    required this.load,
    this.patch,
    this.onPatched,
  });

  final String title;
  final String scopeLabel;
  final Future<MobileGitDiff> Function() load;

  /// Present only when the host advertises `canPatch` and this row is a
  /// modified, conflict-free file: enables the line-selection page.
  final MobileGitPatchLaunch? patch;

  /// Reloads the parent snapshot after lines were staged or un-staged.
  final Future<void> Function()? onPatched;

  @override
  State<MobileGitDiffPage> createState() => _MobileGitDiffPageState();
}

class _MobileGitDiffPageState extends State<MobileGitDiffPage> {
  bool _loading = true;
  bool _failed = false;
  bool _stale = false;
  MobileGitDiff? _diff;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _stale = false;
    });
    try {
      final diff = await widget.load();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _diff = diff;
      });
    } on MobileGitStaleException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _stale = true;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  /// Opens line-level staging and reloads this diff once the parent refreshed
  /// the snapshot, so the page never shows lines that were just applied.
  Future<void> _openPatchPage(
    BuildContext context,
    MobileGitPatchLaunch launch,
  ) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MobileGitPatchPage(
          launch: launch,
          onPatched: () async {
            await widget.onPatched?.call();
            if (mounted) await _load();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final launch = widget.patch;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (launch != null &&
              !_failed &&
              !_stale &&
              (launch.stillListed?.call() ?? true))
            IconButton(
              tooltip: l.scmPhonePatchLines,
              icon: const Icon(Icons.fact_check_outlined),
              onPressed: _loading
                  ? null
                  : () => _openPatchPage(context, launch),
            ),
          IconButton(
            tooltip: l.gitRefresh,
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    MobileLayout.gutter,
                    MobileLayout.smallGap,
                    MobileLayout.gutter,
                    0,
                  ),
                  child: Text(
                    widget.scopeLabel,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (_diff?.truncated == true)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      MobileLayout.gutter,
                      MobileLayout.smallGap,
                      MobileLayout.gutter,
                      0,
                    ),
                    child: Text(
                      l.scmPTruncatedDiff,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                Expanded(child: _body(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final l = context.l10n;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_stale) return _centered(l.scmPStaleRead, action: _load);
    if (_failed) return _centered(l.pairingDiffFailed, action: _load);
    final diff = _diff?.diff ?? '';
    if (diff.isEmpty) return _centered(l.pairingDiffEmpty);
    return MobileGitDiffLines(diff: diff);
  }

  Widget _centered(String text, {VoidCallback? action}) {
    final l = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(MobileLayout.sectionGap),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: MobileLayout.gap),
              TextButton(onPressed: action, child: Text(l.gitRefresh)),
            ],
          ],
        ),
      ),
    );
  }
}
