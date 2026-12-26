import 'package:flutter/material.dart';

import '../../cubits/pairing_client_cubit.dart';
import '../../l10n/l10n_extensions.dart';
import '../../services/pairing/pairing_client.dart';
import 'mobile_new_tab.dart';

/// Resolve the host's current defaults for both workspace and pane launchers.
/// A sheet opened on one connection must never launch on another desktop.
Future<String?> showPairedNewTab(
  BuildContext context,
  PairingClientCubit cubit,
) async {
  final connection = cubit.client;
  if (connection == null) return null;
  bool current() =>
      context.mounted && !cubit.isClosed && identical(connection, cubit.client);
  PairingPaneDefaults? host;
  try {
    host = await connection.paneDefaults().timeout(const Duration(seconds: 2));
  } on Object {
    // Older hosts can still launch agents as chats and open plain terminals.
  }
  if (!context.mounted || !current()) return null;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failure = context.l10n.newTabSaveFailed;
  final result = await pickMobileLaunch(
    context,
    defaults: host?.agentModes ?? const {},
    supportsCli: host?.supportsAgentCli ?? false,
    initialMode: cubit.newTabMode,
    onModeChanged: (mode) async {
      if (current() && !await cubit.setNewTabMode(mode) && current()) {
        messenger?.showSnackBar(SnackBar(content: Text(failure)));
      }
    },
  );
  return current() ? result : null;
}
