import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../../l10n/l10n_extensions.dart';
import '../mobile_layout.dart';

/// Confirmation for a source-control write, matching the shared Tp dialog
/// chrome and 48dp touch targets used across the paired mobile pages.
Future<bool> confirmMobileGit(
  BuildContext context, {
  required String title,
  required String detail,
}) async {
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

/// In-memory commit message drafts, keyed per mirrored pane so switching tabs,
/// refreshing, reconnecting or opening a diff never clears what was typed.
/// Cleared only after the commit succeeds or the user sends it.
class MobileGitDrafts {
  MobileGitDrafts._();

  static final MobileGitDrafts instance = MobileGitDrafts._();

  final _drafts = <String, String>{};

  String? read(String catalogId) => _drafts[catalogId];

  void write(String catalogId, String text) {
    if (text.isEmpty) {
      _drafts.remove(catalogId);
    } else {
      _drafts[catalogId] = text;
    }
  }

  void clear(String catalogId) => _drafts.remove(catalogId);
}
