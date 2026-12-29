import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';

/// Fixed commit message box pinned above the primary action bar.
///
/// The box itself never triggers a commit: the dynamic primary action below
/// decides whether pressing "commit" is the right next step (staged changes
/// only — conflicts win over committing).
class ScmCommitBox extends StatelessWidget {
  const ScmCommitBox({
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.onSuggest,
    super.key,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSuggest;

  @override
  Widget build(BuildContext context) {
    final bodyStyle = TpTextStyles.of(context).md;
    return TpTextarea(
      key: const Key('scm-commit-message'),
      controller: controller,
      minHeight: tpTextareaHeightForLines(bodyStyle, lines: 2),
      maxHeight: tpTextareaHeightForLines(bodyStyle, lines: 5),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        suffixIconConstraints: const BoxConstraints.tightFor(
          width: 30,
          height: 30,
        ),
        suffixIcon: onSuggest == null
            ? null
            : TpIconButton(
                key: const Key('scm-suggest-message'),
                compact: true,
                icon: Icons.auto_awesome_outlined,
                tooltip: context.l10n.scmSuggestMessage,
                onTap: onSuggest,
              ),
      ),
      onChanged: onChanged,
    );
  }
}
