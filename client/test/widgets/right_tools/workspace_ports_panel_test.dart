import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/ports_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/services/ports/ports.dart';
import 'package:teampilot/theme/app_typography_scale.dart';
import 'package:teampilot/widgets/right_tools/ports_panel.dart';
import 'package:teampilot/widgets/right_tools/workspace_ports_panel.dart';

import '../../services/ports/support/port_test_fakes.dart';
import '../../support/test_runtime_context.dart';

class _StubRunner implements PortCommandRunner {
  @override
  Future<PortCommandResult> run(
    String executable,
    List<String> arguments,
  ) async {
    return const PortCommandResult(exitCode: 0, stdout: '');
  }
}

Widget _host(Widget child) {
  final theme = ThemeData.light();
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: theme,
    home: TpTheme(
      data: TpThemeData.fromColorScheme(
        theme.colorScheme,
        scale: 1.0,
        controlScale: AppTypographyScale.standard.multiplier,
      ),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('local runtime renders the injected ports panel without SSH', (
    tester,
  ) async {
    final cubit = PortsCubit(
      localDiscovery: PortDiscoveryService(
        runner: _StubRunner(),
        platform: PortHostPlatform.linux,
      ),
    );
    addTearDown(() => tester.runAsync(cubit.close));

    await tester.pumpWidget(
      _host(
        WorkspacePortsPanel(
          workContext: testRuntimeContext('/repo'),
          cubit: cubit,
          autoRefresh: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(PortsPanel), findsOneWidget);
    // No SSH client configured in this context: forwarding is unavailable.
    expect(find.byKey(PortsPanelKeys.addForward), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows forwarding action when an SSH-capable cubit is injected', (
    tester,
  ) async {
    final cubit = PortsCubit(
      localDiscovery: PortDiscoveryService(
        runner: _StubRunner(),
        platform: PortHostPlatform.linux,
      ),
      forwardManager: PortForwardManager(
        transport: FakeForwardTransport(),
        isPortAvailable: (host, port) async => true,
      ),
      disposeForwardManager: true,
    );
    addTearDown(() => tester.runAsync(cubit.close));

    await tester.pumpWidget(
      _host(
        WorkspacePortsPanel(
          workContext: testRuntimeContext('/repo'),
          cubit: cubit,
          autoRefresh: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(PortsPanelKeys.addForward), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('creates an owned local cubit without host providers', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        WorkspacePortsPanel(
          workContext: testRuntimeContext('/repo'),
          autoRefresh: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(PortsPanel), findsOneWidget);
    expect(find.byKey(PortsPanelKeys.addForward), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
