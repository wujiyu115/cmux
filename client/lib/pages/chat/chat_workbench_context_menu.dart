import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_alacritty/flutter_alacritty.dart';
import 'package:flutter_alacritty/input/paste.dart' as alacritty_paste;
import 'package:flutter_alacritty/input/term_mode.dart' show anyMouse;
import 'package:shared_ui/shared_ui.dart';

import '../../l10n/l10n_extensions.dart';
import '../../services/chat/chat_selection.dart';
import '../../services/terminal/terminal_command_store.dart';
import '../../services/terminal/terminal_export.dart';
import '../../widgets/app_toast/app_toast.dart';
import 'terminal_commands_dialog.dart';

/// Right-click menu for the chat workbench terminal surface.
Future<void> showChatWorkbenchTerminalContextMenu({
  required BuildContext context,
  required BuildContext menuContext,
  required TerminalController terminalController,
  required Offset globalPosition,
  required TerminalEngine engine,
  required CellOffset? cellOffset,
  required bool sessionRunning,
  required VoidCallback onFindRequested,
  required Future<void> Function(String link) onOpenLink,
  required Future<void> Function() onExportScrollback,
  required VoidCallback onDisconnect,
  required Future<void> Function() onRestart,
  required String workspaceId,
}) async {
  final mloc = MaterialLocalizations.of(menuContext);
  final hasSelection = terminalController.selectionActive;
  final mouseReporting = anyMouse(engine.grid.modeFlags);
  final linkUri = cellOffset != null
      ? engine.hyperlinkAt(cellOffset.row, cellOffset.column)
      : null;
  final specs = <TpActionMenuSpec>[
    TpActionMenuSpec.item(
      value: 'find',
      icon: Icons.search,
      label: context.l10n.terminalFind,
    ),
    if (linkUri != null)
      TpActionMenuSpec.item(
        value: 'openLink',
        icon: Icons.link,
        label: context.l10n.terminalOpenLink,
      ),
    TpActionMenuSpec.item(
      value: 'export',
      icon: Icons.download_outlined,
      label: context.l10n.terminalExportScrollback,
    ),
    const TpActionMenuSpec.divider(),
    TpActionMenuSpec.item(
      value: 'paste',
      icon: Icons.content_paste,
      label: mloc.pasteButtonLabel,
    ),
    TpActionMenuSpec.item(
      value: 'commands',
      icon: Icons.terminal,
      label: menuContext.l10n.terminalCommandsMenuLabel,
    ),
    TpActionMenuSpec.item(
      value: 'addToChat',
      icon: Icons.add_comment_outlined,
      label: menuContext.l10n.chatSelectionAdd,
      enabled: hasSelection && ChatSelection.hasTargetsFor(workspaceId),
    ),
    TpActionMenuSpec.item(
      value: 'copy',
      icon: Icons.content_copy,
      label: (!hasSelection && mouseReporting)
          ? menuContext.l10n.terminalCopySelectHint
          : mloc.copyButtonLabel,
      enabled: hasSelection,
    ),
    TpActionMenuSpec.item(
      value: 'selectAll',
      icon: Icons.select_all,
      label: mloc.selectAllButtonLabel,
    ),
    TpActionMenuSpec.item(
      value: 'clearSelection',
      icon: Icons.deselect,
      label: 'Clear selection',
    ),
    if (sessionRunning) ...[
      const TpActionMenuSpec.divider(),
      const TpActionMenuSpec.item(
        value: 'disconnect',
        icon: Icons.link_off,
        label: 'Disconnect',
      ),
      const TpActionMenuSpec.item(
        value: 'restart',
        icon: Icons.restart_alt,
        label: 'Restart session',
      ),
    ],
  ];

  final selected = await showTpActionMenuFromSpecs<String>(
    context: menuContext,
    globalPosition: globalPosition,
    specs: specs,
  );
  if (!menuContext.mounted) return;
  switch (selected) {
    case 'find':
      onFindRequested();
    case 'openLink':
      if (linkUri != null) {
        await onOpenLink(linkUri);
      }
    case 'export':
      await onExportScrollback();
    case 'paste':
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text != null && text.isNotEmpty) {
        terminalController.onTerminalInputStart();
        engine.write(
          alacritty_paste.pasteBytes(text, modeFlags: engine.grid.modeFlags),
        );
        terminalController.clearSelection();
      }
    case 'commands':
      await _pasteSavedTerminalCommand(
        menuContext: menuContext,
        workspaceId: workspaceId,
        terminalController: terminalController,
        engine: engine,
      );
    case 'addToChat':
      final text = terminalController.readSelectionText() ?? '';
      await ChatSelection.addFromMenu(
        context: menuContext,
        workspaceId: workspaceId,
        text: text,
        globalPosition: globalPosition,
      );
    case 'copy':
      final text = terminalController.readSelectionText();
      if (text != null && text.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: text));
      }
    case 'selectAll':
      final grid = engine.grid;
      if (grid.rows > 0 && grid.columns > 0) {
        terminalController.selectionStart(0, 0, false, 0);
        terminalController.selectionUpdate(
          grid.rows - 1,
          grid.columns - 1,
          false,
        );
      }
    case 'clearSelection':
      terminalController.clearSelection();
    case 'disconnect':
      onDisconnect();
    case 'restart':
      await onRestart();
    default:
      break;
  }
}

/// Opens the workspace's terminal command library and types the chosen command
/// into the terminal the menu was opened on.
///
/// The library only hands back a validated string; this is the one place that
/// writes it, through the same bracketed-paste path as the clipboard paste and
/// without a trailing carriage return, so nothing runs until the user submits.
/// The clipboard is never read or written.
Future<void> _pasteSavedTerminalCommand({
  required BuildContext menuContext,
  required String workspaceId,
  required TerminalController terminalController,
  required TerminalEngine engine,
}) async {
  final store = await TerminalCommandStore.open(workspaceId);
  if (!menuContext.mounted) return;
  final chosen = await showTerminalCommandsDialog(
    context: menuContext,
    store: store,
  );
  if (chosen == null) return;
  if (!menuContext.mounted) return;
  final paste = pasteSavedTerminalCommand(
    terminalController: terminalController,
    engine: engine,
    command: chosen,
  );
  if (!paste) {
    if (!menuContext.mounted) return;
    AppToast.show(
      menuContext,
      message: menuContext.l10n.terminalCommandsUnavailable,
      variant: TpToastVariant.error,
      record: false,
    );
  }
}

/// Types one saved command into [engine] if — and only if — the text still
/// validates and [terminalController] is still attached to that same engine.
///
/// Returns false when nothing was typed (unsafe text, or the source terminal
/// went away while the dialog was open).
bool pasteSavedTerminalCommand({
  required TerminalController terminalController,
  required TerminalEngine engine,
  required String command,
}) {
  final verified = verifiedTerminalCommandForPaste(command);
  if (verified == null) return false;
  if (!identical(terminalController.engine, engine)) return false;
  try {
    terminalController.onTerminalInputStart();
    engine.write(
      alacritty_paste.pasteBytes(verified, modeFlags: engine.grid.modeFlags),
    );
    terminalController.clearSelection();
    return true;
  } on Object {
    return false;
  }
}

Future<void> exportChatWorkbenchTerminalScrollback(
  BuildContext context,
  TerminalEngine engine,
) async {
  final path = await FilePicker.platform.saveFile(
    dialogTitle: context.l10n.terminalExportScrollback,
    fileName: 'terminal-scrollback.txt',
    type: FileType.custom,
    allowedExtensions: ['txt'],
  );
  if (path == null || !context.mounted) return;
  await File(path).writeAsString(exportTerminalScrollback(engine));
}
