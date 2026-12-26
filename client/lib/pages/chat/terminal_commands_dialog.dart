import 'package:flutter/material.dart';
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/terminal/terminal_command_store.dart';
import '../../widgets/app_toast/app_toast.dart';

/// Opens the desktop terminal command library for one workspace.
///
/// Returns the command the user chose to paste — trimmed and re-validated, and
/// **nothing else**: the returned string is only typed into the terminal input
/// line by the caller, it is never submitted. Returns null when the dialog is
/// closed without choosing (saving or deleting a command does not choose it).
Future<String?> showTerminalCommandsDialog({
  required BuildContext context,
  required TerminalCommandStore store,
  double maxWidth = 560,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => TerminalCommandsDialog(store: store, maxWidth: maxWidth),
  );
}

/// Saved-command picker + editor. Holds no terminal reference on purpose: the
/// only way out is a validated string handed back to the caller.
class TerminalCommandsDialog extends StatefulWidget {
  const TerminalCommandsDialog({
    super.key,
    required this.store,
    this.maxWidth = 560,
  });

  final TerminalCommandStore store;
  final double maxWidth;

  @override
  State<TerminalCommandsDialog> createState() => _TerminalCommandsDialogState();
}

class _TerminalCommandsDialogState extends State<TerminalCommandsDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _commandController = TextEditingController();
  final FocusNode _nameFocus = FocusNode(debugLabel: 'terminal-command-name');
  final FocusNode _commandFocus = FocusNode(
    debugLabel: 'terminal-command-text',
  );

  late List<TerminalCommand> _commands;
  TerminalCommandDraftError? _error;
  String? _editingId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _commands = widget.store.list();
  }

  @override
  void didUpdateWidget(covariant TerminalCommandsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.store, widget.store)) {
      _commands = widget.store.list();
      _editingId = null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _commandController.dispose();
    _nameFocus.dispose();
    _commandFocus.dispose();
    super.dispose();
  }

  bool get _atLimit =>
      _editingId == null &&
      _commands.length >= TerminalCommandStore.maxCommands;

  void _clearError(String _) {
    if (_error == null) return;
    setState(() => _error = null);
  }

  Future<void> _save() async {
    if (_busy) return;
    final error = validateTerminalCommandDraft(
      title: _nameController.text,
      command: _commandController.text,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final saved = await widget.store.save(
      title: _nameController.text,
      command: _commandController.text,
      id: _editingId,
      active: () => mounted,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _commands = widget.store.list();
      if (saved != null) {
        _editingId = null;
        _nameController.clear();
        _commandController.clear();
      }
    });
    if (saved == null) {
      AppToast.show(
        context,
        message: context.l10n.terminalCommandsSaveFailed,
        variant: TpToastVariant.error,
        record: false,
      );
    }
  }

  void _beginEdit(TerminalCommand command) {
    if (_busy) return;
    setState(() {
      _editingId = command.id;
      _error = null;
    });
    _nameController.text = command.title;
    _commandController.text = command.command;
    _nameFocus.requestFocus();
  }

  void _cancelEdit() {
    setState(() {
      _editingId = null;
      _error = null;
    });
    _nameController.clear();
    _commandController.clear();
    _commandFocus.unfocus();
  }

  Future<void> _delete(TerminalCommand command) async {
    if (_busy) return;
    setState(() => _busy = true);
    final removed = await widget.store.deleteCommand(
      command.id,
      active: () => mounted,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _commands = widget.store.list();
      if (removed && _editingId == command.id) {
        _editingId = null;
        _error = null;
        _nameController.clear();
        _commandController.clear();
      }
    });
    if (!removed) {
      AppToast.show(
        context,
        message: context.l10n.terminalCommandsDeleteFailed,
        variant: TpToastVariant.error,
        record: false,
      );
    }
  }

  /// Hands the chosen command back to the caller. Re-validates first: a stored
  /// row is untrusted input — the preferences file can be edited by hand.
  void _use(TerminalCommand command) {
    if (_busy) return;
    final verified = verifiedTerminalCommandForPaste(command.command);
    if (verified == null) {
      setState(() => _commands = widget.store.list());
      AppToast.show(
        context,
        message: context.l10n.terminalCommandsErrorUnsafe,
        variant: TpToastVariant.error,
        record: false,
      );
      return;
    }
    Navigator.of(context).pop(verified);
  }

  String _messageFor(TerminalCommandDraftError error) {
    final l10n = context.l10n;
    return switch (error) {
      TerminalCommandDraftError.titleUnsafe ||
      TerminalCommandDraftError.commandUnsafe =>
        l10n.terminalCommandsErrorUnsafe,
      TerminalCommandDraftError.titleEmpty =>
        l10n.terminalCommandsErrorNameRequired,
      TerminalCommandDraftError.commandEmpty =>
        l10n.terminalCommandsErrorCommandRequired,
      TerminalCommandDraftError.titleTooLong =>
        l10n.terminalCommandsErrorNameTooLong,
      TerminalCommandDraftError.commandTooLong =>
        l10n.terminalCommandsErrorCommandTooLong,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    final spacing = context.tpSpacing;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.86;
    final editing = _editingId != null;
    final error = _error;
    final note = error != null
        ? _messageFor(error)
        : (_atLimit ? l10n.terminalCommandsLimitReached : null);
    final saveEnabled = !_busy && !_atLimit;

    return TpDialog(
      maxWidth: widget.maxWidth,
      maxHeight: maxHeight,
      child: TpDialogPinnedLayout(
        header: TpDialogHeader(
          title: l10n.terminalCommandsTitle,
          onClose: () => Navigator.of(context).pop(),
        ),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.terminalCommandsPlainTextHint, style: styles.mutedSm),
            const SizedBox(height: 4),
            Text(l10n.terminalCommandsPasteHint, style: styles.mutedSm),
            SizedBox(height: spacing.md),
            TpInput(
              controller: _nameController,
              focusNode: _nameFocus,
              textInputAction: TextInputAction.next,
              onChanged: _clearError,
              onSubmitted: (_) => _commandFocus.requestFocus(),
              decoration: InputDecoration(
                labelText: l10n.terminalCommandsNameLabel,
                hintText: l10n.terminalCommandsNameHint,
              ),
            ),
            SizedBox(height: spacing.sm),
            // Single-line fields silently concatenate pasted lines before
            // validation. Let the validator see (and reject) the raw paste.
            TpTextarea(
              minHeight: 64,
              maxHeight: 64,
              resizable: false,
              controller: _commandController,
              focusNode: _commandFocus,
              style: styles.mono.copyWith(fontSize: 13),
              onChanged: _clearError,

              decoration: InputDecoration(
                labelText: l10n.terminalCommandsCommandLabel,
                hintText: l10n.terminalCommandsCommandHint,
              ),
            ),
            if (note != null) ...[
              SizedBox(height: spacing.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, size: 16, color: cs.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      note,
                      style: styles.sm.copyWith(color: cs.error),
                    ),
                  ),
                ],
              ),
            ],
            SizedBox(height: spacing.sm),
            Row(
              children: [
                if (editing)
                  Expanded(
                    child: Text(
                      l10n.terminalCommandsEditing,
                      style: styles.mutedSm,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                else
                  const Spacer(),
                if (editing)
                  TextButton(
                    onPressed: _busy ? null : _cancelEdit,
                    child: Text(l10n.terminalCommandsCancelEdit),
                  ),
                TpButton(
                  onPressed: saveEnabled ? _save : null,
                  child: Text(l10n.terminalCommandsSave),
                ),
              ],
            ),
            SizedBox(height: spacing.md),
            const TpSeparator(),
            SizedBox(height: spacing.sm),
            if (_commands.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: spacing.lg),
                child: Center(
                  child: Text(
                    l10n.terminalCommandsEmpty,
                    style: styles.mutedSm,
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              for (final command in _commands)
                _CommandRow(
                  key: ValueKey(command.id),
                  command: command,
                  highlighted: command.id == _editingId,
                  onUse: () => _use(command),
                  onEdit: () => _beginEdit(command),
                  onDelete: () => _delete(command),
                ),
          ],
        ),
        footer: TpDialogActions(
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.terminalCommandsClose),
            ),
          ],
        ),
      ),
    );
  }
}

/// One saved command: tap the row (or the insert button) to send it back to the
/// terminal input line; the edit and delete buttons keep both actions reachable
/// from the keyboard.
class _CommandRow extends StatelessWidget {
  const _CommandRow({
    super.key,
    required this.command,
    required this.highlighted,
    required this.onUse,
    required this.onEdit,
    required this.onDelete,
  });

  final TerminalCommand command;
  final bool highlighted;
  final VoidCallback onUse;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final styles = TpTextStyles.of(context);
    return InkWell(
      onTap: onUse,
      child: Container(
        decoration: BoxDecoration(
          color: highlighted ? cs.primary.withValues(alpha: 0.08) : null,
          borderRadius: BorderRadius.circular(6),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    command.title,
                    style: styles.smMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    command.command,
                    style: styles
                        .monoColored(cs.onSurfaceVariant)
                        .copyWith(fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            TpIconButton(
              icon: Icons.edit_outlined,
              compact: true,
              size: TpIconButton.kCompactSize,
              tooltip: l10n.terminalCommandsEdit,
              onTap: onEdit,
            ),
            TpIconButton(
              icon: Icons.input,
              compact: true,
              size: TpIconButton.kCompactSize,
              tooltip: l10n.terminalCommandsUse,
              onTap: onUse,
            ),
            TpIconButton(
              icon: Icons.delete_outline,
              compact: true,
              size: TpIconButton.kCompactSize,
              tooltip: l10n.terminalCommandsDelete,
              onTap: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
