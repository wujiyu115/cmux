import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../cubits/editor_cubit.dart';
import '../../cubits/workbench/workbench_tab.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/chat/chat_review.dart';
import '../../theme/workspace_surface_layers.dart';
import '../../widgets/diff/diff_review_sheet.dart';
import '../../widgets/diff/diff_viewer.dart';
import '../../widgets/workbench/file_diff_surface_toggle.dart';

/// Center-pane git diff for one path + staged|unstaged|changes.
class DiffEditorSurface extends StatelessWidget {
  const DiffEditorSurface({
    required this.workspaceId,
    required this.diffKey,
    super.key,
  });

  final String workspaceId;
  final String diffKey;

  @override
  Widget build(BuildContext context) {
    final tab = context.select<EditorCubit, DiffTabState?>(
      (c) => c.state.bucket(workspaceId).openDiffs[diffKey],
    );
    final cs = Theme.of(context).colorScheme;
    if (tab == null) {
      return ColoredBox(
        color: cs.workspaceCard,
        child: Center(child: Text(context.l10n.diffNoChanges)),
      );
    }

    final stagedLabel = tab.source == WorkbenchDiffSource.staged
        ? ' (staged)'
        : '';
    final reload = context.read<EditorCubit>().diffReloadFor(diffKey);

    return ColoredBox(
      color: cs.workspaceCardChrome(WorkspacePageChrome.workspace),
      child: DiffViewer.fromUnifiedDiff(
        key: ValueKey(Object.hash(diffKey, tab.diffText, tab.title)),
        title: '${tab.title}$stagedLabel',
        reviewAction: _DiffReviewAction(
          workspaceId: workspaceId,
          path: tab.title,
          loadDiff: () async => await reload?.call(false, true) ?? tab.diffText,
        ),
        diffText: tab.diffText,
        filePath: tab.absolutePath,
        reloadDiff: reload == null
            ? null
            : (ignoreWhitespace, fullContext) async {
                final editor = context.read<EditorCubit>();
                final next = await reload(ignoreWhitespace, fullContext);
                if (next == null || !context.mounted) return next;
                editor.updateDiffText(workspaceId, diffKey, next);
                return next;
              },
        onSwitchToFile: () {
          unawaited(
            switchFileDiffSurface(
              context: context,
              workspaceId: workspaceId,
              absolutePath: tab.absolutePath,
              target: FileDiffSurfaceMode.file,
            ),
          );
        },
      ),
    );
  }
}

/// Review entry: opens the annotation sheet, loading the diff on demand.
class _DiffReviewAction extends StatelessWidget {
  const _DiffReviewAction({
    required this.workspaceId,
    required this.path,
    required this.loadDiff,
  });

  final String workspaceId;
  final String path;
  final Future<String?> Function() loadDiff;

  @override
  Widget build(BuildContext context) {
    final count = ChatReviewStores.of(workspaceId).notesFor(path).length;
    final l10n = context.l10n;
    return Tooltip(
      message: l10n.chatReviewTitle,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => showDiffReviewSheet(
          context,
          workspaceId: workspaceId,
          path: path,
          loadDiff: loadDiff,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.rate_review_outlined, size: 16),
              if (count > 0) ...[
                const SizedBox(width: 4),
                Text('$count', style: const TextStyle(fontSize: 11)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
