import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/cubits/ports_cubit.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/models/port_forward.dart';
import 'package:teampilot/services/ports/ports.dart';
import 'package:teampilot/theme/app_typography_scale.dart';
import 'package:teampilot/widgets/right_tools/ports_panel.dart';

import '../../services/ports/support/port_test_fakes.dart';

const _localSs = '''
State  Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
LISTEN 0      511          0.0.0.0:3000        0.0.0.0:*     users:(("nginx",pid=100,fd=6))
''';

const _remoteSs = '''
State  Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
LISTEN 0      244          127.0.0.1:5432      0.0.0.0:*
''';

class _StubRunner implements PortCommandRunner {
  _StubRunner(this.responses);

  final Map<String, PortCommandResult> responses;
  final List<String> calls = <String>[];

  @override
  Future<PortCommandResult> run(
    String executable,
    List<String> arguments,
  ) async {
    final key = '$executable ${arguments.join(' ')}';
    calls.add(key);
    return responses[key] ?? PortCommandResult.failure('missing $executable');
  }
}

class _StubRemoteExecutor implements RemotePortCommandExecutor {
  _StubRemoteExecutor(this.responses);

  final Map<String, PortCommandResult> responses;
  final List<String> calls = <String>[];

  @override
  Future<PortCommandResult> exec(
    String executable,
    List<String> arguments,
  ) async {
    final key = '$executable ${arguments.join(' ')}';
    calls.add(key);
    return responses[key] ?? PortCommandResult.failure('missing $executable');
  }
}

class _GatedRunner implements PortCommandRunner {
  _GatedRunner([String? stdout]) : _stdout = stdout ?? _localSs;

  final String _stdout;
  final Completer<void> gate = Completer<void>();

  @override
  Future<PortCommandResult> run(
    String executable,
    List<String> arguments,
  ) async {
    await gate.future;
    return PortCommandResult(exitCode: 0, stdout: _stdout);
  }
}

PortsCubit _cubit({
  required _StubRunner localRunner,
  _StubRemoteExecutor? remoteExecutor,
  FakeForwardTransport? transport,
  FakePortProbe? probe,
}) {
  return PortsCubit(
    localDiscovery: PortDiscoveryService(
      runner: localRunner,
      platform: PortHostPlatform.linux,
    ),
    remoteDiscovery: remoteExecutor == null
        ? null
        : RemotePortDiscoveryService(executor: remoteExecutor),
    forwardManager: PortForwardManager(
      transport: transport ?? FakeForwardTransport(),
      isPortAvailable: (probe ?? FakePortProbe()).call,
    ),
    disposeForwardManager: true,
    now: () => DateTime.utc(2024, 1, 1),
  );
}

Future<void> _pumpPanel(
  WidgetTester tester,
  PortsCubit cubit, {
  double width = 360,
  double height = 600,
  bool autoRefresh = false,
}) async {
  final theme = ThemeData.light();
  await tester.pumpWidget(
    MaterialApp(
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
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              height: height,
              child: PortsPanel(cubit: cubit, autoRefresh: autoRefresh),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('renders local and remote listening ports', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final localRunner = _StubRunner({
      'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _localSs),
    });
    final remoteExecutor = _StubRemoteExecutor({
      'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _remoteSs),
    });
    final cubit = _cubit(
      localRunner: localRunner,
      remoteExecutor: remoteExecutor,
    );
    addTearDown(() => tester.runAsync(cubit.close));
    await cubit.refresh();
    await _pumpPanel(tester, cubit);

    expect(find.text(l10n.portsTitle), findsOneWidget);
    expect(find.text(l10n.portsLocal), findsOneWidget);
    expect(find.text(l10n.portsRemote), findsOneWidget);
    expect(find.text(l10n.portsActiveForwards), findsOneWidget);
    expect(find.text('0.0.0.0:3000'), findsOneWidget);
    expect(find.text('127.0.0.1:5432'), findsOneWidget);
    expect(find.text(l10n.portsProtocolTcp), findsNWidgets(2));
    expect(find.text('${l10n.portsProcess}: nginx (pid 100)'), findsOneWidget);
    expect(find.byKey(PortsPanelKeys.error), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refresh button rescans local ports', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final localRunner = _StubRunner({
      'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _localSs),
    });
    final cubit = _cubit(localRunner: localRunner);
    addTearDown(() => tester.runAsync(cubit.close));
    await _pumpPanel(tester, cubit);

    // Before scanning the panel shows the empty state, not a port list.
    expect(find.text(l10n.portsNoPorts), findsOneWidget);
    expect(localRunner.calls, isEmpty);

    await tester.tap(find.byKey(PortsPanelKeys.refresh));
    await tester.pump();
    await tester.pump();

    expect(localRunner.calls, ['ss -ltnp']);
    expect(find.text('0.0.0.0:3000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows scanning indicator while a scan is in flight', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final gated = _GatedRunner();
    final cubit = PortsCubit(
      localDiscovery: PortDiscoveryService(
        runner: gated,
        platform: PortHostPlatform.linux,
      ),
      disposeForwardManager: true,
    );
    addTearDown(() => tester.runAsync(cubit.close));
    await _pumpPanel(tester, cubit);

    await tester.tap(find.byKey(PortsPanelKeys.refresh));
    await tester.pump();
    expect(find.text(l10n.portsScanning), findsOneWidget);

    gated.gate.complete();
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.portsScanning), findsNothing);
    expect(find.text('0.0.0.0:3000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add-forward dialog validates and starts a forward', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final transport = FakeForwardTransport();
    final cubit = _cubit(
      localRunner: _StubRunner({
        'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _localSs),
      }),
      transport: transport,
    );
    addTearDown(() => tester.runAsync(cubit.close));
    await _pumpPanel(tester, cubit);

    await tester.tap(find.byKey(PortsPanelKeys.addForward));
    await tester.pumpAndSettle();
    expect(find.text(l10n.portsForwardTitle), findsOneWidget);

    await tester.enterText(find.byKey(PortsPanelKeys.localPortInput), '18080');
    await tester.enterText(
      find.byKey(PortsPanelKeys.remoteHostInput),
      'example.com',
    );
    await tester.enterText(find.byKey(PortsPanelKeys.remotePortInput), '70000');
    await tester.tap(find.byKey(PortsPanelKeys.submitForward));
    await tester.pump();

    // Invalid port keeps the dialog open and labels the field.
    expect(find.text(l10n.portsInvalidPort), findsOneWidget);
    expect(find.byKey(PortsPanelKeys.addForwardDialog), findsOneWidget);
    expect(transport.calls, isEmpty);

    await tester.enterText(find.byKey(PortsPanelKeys.remotePortInput), '80');
    await tester.tap(find.byKey(PortsPanelKeys.submitForward));
    await tester.pumpAndSettle();

    expect(find.byKey(PortsPanelKeys.addForwardDialog), findsNothing);
    expect(transport.calls, ['local:127.0.0.1:18080->example.com:80']);
    expect(find.byKey(PortsPanelKeys.forwardAction('fwd-1')), findsOneWidget);
    expect(find.text(l10n.portsForwardStarted), findsOneWidget);
    expect(find.text(l10n.portsStopForward), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stop button closes an active forward', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final transport = FakeForwardTransport();
    final cubit = _cubit(
      localRunner: _StubRunner({
        'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _localSs),
      }),
      transport: transport,
    );
    addTearDown(() => tester.runAsync(cubit.close));
    final entry = await cubit.addForward(
      const PortForwardConfig(
        localPort: 18080,
        remoteHost: 'example.com',
        remotePort: 80,
      ),
    );
    expect(entry!.status, PortForwardStatus.active);
    await _pumpPanel(tester, cubit);

    final stopButton = find.byKey(PortsPanelKeys.forwardAction(entry.id));
    expect(stopButton, findsOneWidget);
    expect(find.text(l10n.portsStopForward), findsOneWidget);

    await tester.tap(stopButton);
    await tester.pump();
    await tester.pump();

    expect(transport.handles.single.isClosed, isTrue);
    expect(find.byKey(PortsPanelKeys.forwardAction(entry.id)), findsNothing);
    expect(cubit.state.forwards, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed forward shows error and can be dismissed', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final transport = FakeForwardTransport()
      ..failWith = const PortForwardException('bind refused');
    final cubit = _cubit(
      localRunner: _StubRunner({
        'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _localSs),
      }),
      transport: transport,
    );
    addTearDown(() => tester.runAsync(cubit.close));
    final entry = await cubit.addForward(
      const PortForwardConfig(
        localPort: 18080,
        remoteHost: 'example.com',
        remotePort: 80,
      ),
    );
    expect(entry!.status, PortForwardStatus.failed);
    await _pumpPanel(tester, cubit);

    expect(find.byKey(PortsPanelKeys.error), findsOneWidget);
    expect(find.text(l10n.portsLoadFailed), findsOneWidget);
    expect(find.textContaining('bind refused'), findsWidgets);

    final action = find.byKey(PortsPanelKeys.forwardAction(entry.id));
    expect(action, findsOneWidget);
    expect(
      find.descendant(of: action, matching: find.text(l10n.portsCancel)),
      findsOneWidget,
    );

    await tester.tap(action);
    await tester.pump();
    await tester.pump();

    expect(find.byKey(PortsPanelKeys.forwardAction(entry.id)), findsNothing);
    expect(cubit.state.forwards, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('local discovery failure renders the error banner', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final cubit = _cubit(localRunner: _StubRunner(const {}));
    addTearDown(() => tester.runAsync(cubit.close));
    await cubit.scanLocal();
    await _pumpPanel(tester, cubit);

    expect(find.byKey(PortsPanelKeys.error), findsOneWidget);
    expect(find.text(l10n.portsLoadFailed), findsOneWidget);
    expect(find.textContaining('missing netstat'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow layout renders without overflow', (tester) async {
    final cubit = _cubit(
      localRunner: _StubRunner({
        'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _localSs),
      }),
      remoteExecutor: _StubRemoteExecutor({
        'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _remoteSs),
      }),
    );
    addTearDown(() => tester.runAsync(cubit.close));
    await cubit.refresh();
    await cubit.addForward(
      const PortForwardConfig(
        localPort: 18080,
        remoteHost: 'example.com',
        remotePort: 80,
      ),
    );
    await _pumpPanel(tester, cubit, width: 220, height: 500);

    expect(find.byKey(PortsPanelKeys.refresh), findsOneWidget);
    expect(find.byKey(PortsPanelKeys.addForward), findsOneWidget);
    expect(find.byKey(PortsPanelKeys.forwardAction('fwd-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide layout renders without overflow', (tester) async {
    final cubit = _cubit(
      localRunner: _StubRunner({
        'ss -ltnp': const PortCommandResult(exitCode: 0, stdout: _localSs),
      }),
    );
    addTearDown(() => tester.runAsync(cubit.close));
    await cubit.scanLocal();
    await _pumpPanel(tester, cubit, width: 480, height: 500);

    expect(find.text('0.0.0.0:3000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
