// Right-hand (or inline) read-only diff surface for the review UI.
//
// Purely presentational: it reads a [GitDiffCache] entry and renders loading,
// error + retry, or the unified diff through the shared [DiffViewer]. The owner
// decides which entry is selected; the pane also requests the entry on demand
// so a click always resolves even if the row never prefetched.

import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import 'git_review_diff_cache.dart';
import '../diff/diff_viewer.dart';

/// Inline error banner used by the review dialog and review panel.
///
/// Shows the localized `Git: <message>` text and an optional dismiss / retry.
class GitReviewErrorBanner extends StatelessWidget {
  const GitReviewErrorBanner({
    super.key,
    required this.message,
    this.onDismiss,
    this.onRetry,
  });

  /// Raw diagnostic message (already localized by the caller when needed).
  final String message;

  final VoidCallback? onDismiss;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Container(
      color: cs.errorContainer,
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: cs.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.gitError(message),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TpTextStyles.of(context).sm
                  .copyWith(color: cs.onErrorContainer),
            ),
          ),
          if (onRetry != null)
            TpIconButton(
              icon: Icons.refresh_rounded,
              tooltip: l10n.scmReviewRetry,
              compact: true,
              color: cs.onErrorContainer,
              onTap: onRetry!,
            ),
          if (onDismiss != null)
            TpIconButton(
              icon: Icons.close_rounded,
              tooltip: MaterialLocalizations.of(context).cancelButtonLabel,
              compact: true,
              color: cs.onErrorContainer,
              onTap: onDismiss!,
            ),
        ],
      ),
    );
  }
}

class GitReviewDiffPane extends StatefulWidget {
  const GitReviewDiffPane({
    super.key,
    required this.cache,
    required this.entryKey,
    required this.path,
    required this.loader,
    this.reloadDiff,
    this.emptyHint,
  });

  /// Shared diff cache owned by the surrounding panel/dialog.
  final GitDiffCache cache;

  /// Cache key for the selected file, or null when nothing is selected.
  final String? entryKey;

  /// Repo-relative path of the selected file (labels + parser hints).
  final String? path;

  /// Loader for [entryKey]; only used when the cache has no entry yet.
  final GitDiffLoader loader;

  /// Optional re-fetch hooks for the viewer's ignore-whitespace / full-context
  /// toggles. Null hides both toggles.
  final Future<String?> Function(bool ignoreWhitespace, bool fullContext)?
  reloadDiff;

  /// Shown when [entryKey] is null. Defaults to the localized "select a file".
  final String? emptyHint;

  @override
  State<GitReviewDiffPane> createState() => _GitReviewDiffPaneState();
}

class _GitReviewDiffPaneState extends State<GitReviewDiffPane> {
  @override
  void initState() {
    super.initState();
    _scheduleEnsure();
  }

  @override
  void didUpdateWidget(covariant GitReviewDiffPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entryKey != widget.entryKey ||
        oldWidget.cache != widget.cache) {
      _scheduleEnsure();
    }
  }

  void _scheduleEnsure() {
    final key = widget.entryKey;
    if (key == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.entryKey != key) return;
      widget.cache.ensure(key, widget.loader);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final key = widget.entryKey;
    if (key == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            widget.emptyHint ?? context.l10n.scmReviewSelectFile,
            textAlign: TextAlign.center,
            style: styles.mutedMd,
          ),
        ),
      );
    }

    final entry = widget.cache.entry(key);
    if (entry == null) {
      // Retry path after a cache invalidation: re-request once the frame ends.
      _scheduleEnsure();
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (entry.isError) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: cs.error, size: 24),
              const SizedBox(height: 8),
              Text(
                context.l10n.scmReviewDiffLoadFailed,
                style: styles.md,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              SelectableText(
                entry.error!,
                textAlign: TextAlign.center,
                style: styles.mutedSm,
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => widget.cache.reload(key, widget.loader),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(context.l10n.scmReviewRetry),
              ),
            ],
          ),
        ),
      );
    }

    final text = entry.text ?? '';
    return DiffViewer.fromUnifiedDiff(
      // A fresh state per entry: DiffViewer keeps its parsed result in state and
      // does not re-read initialResult when only the widget updates.
      key: ValueKey<String>('review-diff-$key'),
      diffText: text,
      filePath: widget.path,
      // Cached diff text is regular `-U3` context; never claim full context.
      initialFullContext: false,
      reloadDiff: widget.reloadDiff,
    );
  }
}
