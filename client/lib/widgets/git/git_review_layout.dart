part of 'git_review_panel.dart';

extension _ReviewLayout on _GitReviewPanelState {
  Widget _buildToolbar(BuildContext context, GitState state) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final spacing = context.tpSpacing;
    final loading = widget.history ? _loadingPage : _loadingCompare;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.md,
        spacing.sm,
        spacing.xs,
        spacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.history
                  ? l10n.scmReviewHistoryTitle
                  : l10n.scmReviewCompareTitle,
              overflow: TextOverflow.ellipsis,
              style: styles.md.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (!widget.history)
            Flexible(flex: 2, child: _buildBaseSelector(context)),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          TpIconButton(
            icon: Icons.refresh_rounded,
            tooltip: l10n.gitRefresh,
            compact: true,
            color: cs.onSurfaceVariant,
            onTap: () => unawaited(
              widget.history ? _loadFirstPage() : _loadComparison(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBaseSelector(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final options = <String>[..._baseOptions];
    final selected = _base;
    if (selected != null && !options.contains(selected)) options.add(selected);
    if (options.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Text(
          l10n.scmReviewNoBaseBranch,
          style: styles.mutedSm,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Tooltip(
        message: l10n.scmReviewCompareBaseLabel,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: selected != null && options.contains(selected)
                  ? selected
                  : null,
              isDense: true,
              isExpanded: true,
              iconSize: 16,
              style: styles.sm.copyWith(color: cs.onSurface),
              dropdownColor: cs.surfaceContainerHigh,
              onChanged: (value) {
                if (value != null) _selectBase(value);
              },
              items: [
                for (final option in options)
                  DropdownMenuItem<String>(
                    value: option,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: Text(
                        option,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final split = _buildSplit(
      context,
      list: _buildSideList(context),
      detail: _buildDetail(context),
      hasSelection: widget.history
          ? _selectedSha != null
          : _selectedComparePath != null,
    );
    return split;
  }

  Widget _buildSplit(
    BuildContext context, {
    required Widget list,
    required Widget detail,
    required bool hasSelection,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 620;
        if (wide) {
          final listWidth = (constraints.maxWidth * 0.34).clamp(200.0, 320.0);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: listWidth, child: list),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outlineVariant
                    .withValues(alpha: 0.6),
              ),
              Expanded(child: detail),
            ],
          );
        }
        if (!hasSelection) return list;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              onPressed: _clearDetail,
              icon: const Icon(Icons.arrow_back, size: 16),
              label: Text(context.l10n.back),
            ),
            Expanded(child: detail),
          ],
        );
      },
    );
  }

  // -------------------------------------------------------------- side list

  Widget _buildSideList(BuildContext context) {
    return widget.history
        ? _buildHistoryList(context)
        : _buildCompareList(context);
  }

  Widget _buildHistoryList(BuildContext context) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    if (_historyError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.scmReviewHistoryFailed,
                textAlign: TextAlign.center,
                style: styles.md,
              ),
              const SizedBox(height: 4),
              Text(
                _historyError!,
                textAlign: TextAlign.center,
                style: styles.mutedSm,
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => unawaited(_loadFirstPage()),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l10n.scmReviewRetry),
              ),
            ],
          ),
        ),
      );
    }
    if (_commits.isEmpty) {
      if (_loadingPage) {
        return const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            l10n.scmReviewHistoryEmpty,
            textAlign: TextAlign.center,
            style: styles.mutedMd,
          ),
        ),
      );
    }
    final showFooter = _hasMore || _loadingMore || _moreError != null;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: _commits.length + (showFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= _commits.length) {
          return _buildHistoryFooter(context);
        }
        final commit = _commits[index];
        return _CommitTile(
          key: ValueKey<String>('review-commit-${commit.sha}'),
          commit: commit,
          selected: commit.sha == _selectedSha,
          onTap: () => _selectCommit(commit),
          graphRow: index < _graphRows.length ? _graphRows[index] : null,
          graphLanes: _graphLaneCount,
          refs: _graphRefs[commit.sha] ?? const [],
        );
      },
    );
  }

  Widget _buildHistoryFooter(BuildContext context) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    if (_loadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: Text(l10n.scmReviewLoadingMore, style: styles.mutedSm),
        ),
      );
    }
    if (_moreError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _moreError!,
              textAlign: TextAlign.center,
              style: styles.mutedSm,
            ),
            TextButton(
              onPressed: () => unawaited(_loadMore()),
              child: Text(l10n.scmReviewRetry),
            ),
          ],
        ),
      );
    }
    if (!_hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Center(
        child: TextButton(
          onPressed: () => unawaited(_loadMore()),
          child: Text(l10n.scmReviewLoadMore),
        ),
      ),
    );
  }

  Widget _buildCompareList(BuildContext context) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    if (_compareError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.scmReviewCompareFailed,
                textAlign: TextAlign.center,
                style: styles.md,
              ),
              const SizedBox(height: 4),
              Text(
                _compareError!,
                textAlign: TextAlign.center,
                style: styles.mutedSm,
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () => unawaited(_loadComparison()),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l10n.scmReviewRetry),
              ),
            ],
          ),
        ),
      );
    }
    final comparison = _comparison;
    if (comparison == null) {
      if (_loadingCompare) {
        return const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            _base == null
                ? l10n.scmReviewNoBaseBranch
                : l10n.scmReviewCompareEmpty,
            textAlign: TextAlign.center,
            style: styles.mutedMd,
          ),
        ),
      );
    }
    if (comparison.files.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            l10n.scmReviewCompareEmpty,
            textAlign: TextAlign.center,
            style: styles.mutedMd,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Text(
            '${_base ?? ''} · ${_GitReviewPanelState._shortSha(comparison.mergeBase)} '
            '+${comparison.additions} -${comparison.deletions}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: styles.mutedSm,
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(bottom: 4),
            itemCount: comparison.files.length,
            itemBuilder: (context, index) {
              final change = comparison.files[index];
              return _ReviewFilePathTile(
                key: ValueKey<String>('review-compare-file-${change.path}'),
                change: change,
                selected: change.path == _selectedComparePath,
                onTap: () => _showCompareFile(change.path),
                trailing: null,
              );
            },
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------------- detail

  Widget _buildDetail(BuildContext context) {
    return widget.history
        ? _buildCommitDetail(context)
        : _buildCompareDetail(context);
  }

  Widget _buildCommitDetail(BuildContext context) {
    final l10n = context.l10n;
    final styles = TpTextStyles.of(context);
    final sha = _selectedSha;
    if (sha == null) {
      return _ReviewHint(text: l10n.scmReviewSelectCommit);
    }
    GitReviewCommit? commit;
    for (final c in _commits) {
      if (c.sha == sha) {
        commit = c;
        break;
      }
    }
    final files = _commitFiles;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (commit != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        commit.subject,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: styles.md.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    TpIconButton(
                      key: const ValueKey('scm-commit-actions'),
                      icon: Icons.more_horiz,
                      tooltip: l10n.scmOpenRevision,
                      compact: true,
                      onTap: () => unawaited(
                        showGitRevisionDialog(context, _cubit, initialSha: sha),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${_GitReviewPanelState._shortSha(commit.sha)} · ${commit.author} · '
                  '${_GitReviewPanelState._formatDate(commit.date)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: styles.mutedSm,
                ),
              ],
            ),
          ),
        if (_commitFilesError != null)
          GitReviewErrorBanner(
            message: _commitFilesError!,
            onRetry: () => unawaited(_loadCommitFiles(sha)),
          )
        else if (_loadingCommitFiles && files == null)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (files != null && files.isNotEmpty)
          Flexible(
            flex: 2,
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 4),
              itemCount: files.length,
              itemBuilder: (context, index) {
                final change = files[index];
                return _ReviewFilePathTile(
                  key: ValueKey<String>('review-commit-file-${change.path}'),
                  change: change,
                  selected: change.path == _selectedCommitPath,
                  onTap: () => _showCommitFile(change.path),
                  trailing: null,
                );
              },
            ),
          )
        else if (files != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(l10n.gitNoChanges, style: styles.mutedSm),
          ),
        const Divider(height: 1),
        Expanded(flex: 3, child: _buildCommitDiffPane(context, sha)),
      ],
    );
  }

  Widget _buildCommitDiffPane(BuildContext context, String sha) {
    final path = _selectedCommitPath;
    if (path == null) {
      return _ReviewHint(text: context.l10n.scmReviewSelectFile);
    }
    return GitReviewDiffPane(
      cache: _cache,
      entryKey: 'commit:$sha:$path',
      path: path,
      loader: () => _loadCommitDiff(sha, path),
    );
  }

  Widget _buildCompareDetail(BuildContext context) {
    final l10n = context.l10n;
    final base = _base;
    final path = _selectedComparePath;
    if (base == null) return _ReviewHint(text: l10n.scmReviewNoBaseBranch);
    if (path == null) return _ReviewHint(text: l10n.scmReviewSelectFile);
    return GitReviewDiffPane(
      cache: _cache,
      entryKey: 'compare:$base:$path',
      path: path,
      loader: () => _loadCompareDiff(base, path),
    );
  }
}
