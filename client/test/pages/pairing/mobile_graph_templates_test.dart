import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ui/shared_ui.dart';
import 'package:teampilot/l10n/app_localizations.dart';
import 'package:teampilot/pages/pairing/mobile_graph_templates.dart';

Map<String, Object?> _state({
  String ticket = 't1',
  List<Object?> tasks = const [
    {'id': 'a', 'title': 'Existing'},
  ],
  bool paused = true,
  bool workspaceMutation = false,
}) => {
  'templateTicket': ticket,
  'tasks': tasks,
  'paused': paused,
  'workspaceMutation': workspaceMutation,
};

class _Host {
  _Host({Map<String, Object?>? state})
    : state = ValueNotifier(state ?? _state());

  final ValueNotifier<Map<String, Object?>> state;
  final calls = <Map<String, Object?>>[];
  List<Map<String, Object?>> items = const [];
  int refreshCount = 0;
  bool refreshThrows = false;
  Future<Map<String, Object?>> Function(Map<String, Object?> args)? handler;
  Future<void> Function()? onRefresh;

  Future<Map<String, Object?>> call(Map<String, Object?> args) async {
    calls.add(Map<String, Object?>.of(args));
    final override = handler;
    if (override != null) return override(args);
    if (args['op'] == 'list') {
      return {
        'ok': true,
        'items': items,
        'templateTicket': state.value['templateTicket'],
      };
    }
    return const {'ok': true};
  }

  Future<void> refresh() async {
    refreshCount++;
    if (refreshThrows) throw StateError('refresh failed');
    final handler = onRefresh;
    if (handler != null) await handler();
  }

  void dispose() => state.dispose();
}

class _App extends StatelessWidget {
  const _App({required this.host, this.enabled = true});

  final _Host host;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: ValueListenableBuilder<Map<String, Object?>>(
            valueListenable: host.state,
            builder: (context, state, _) => MobileGraphTemplates(
              state: state,
              call: host.call,
              refresh: host.refresh,
              enabled: enabled,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Host host, {
  bool enabled = true,
  Size size = const Size(360, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_App(host: host, enabled: enabled));
  await tester.pumpAndSettle();
}

Future<void> _toggleHeader(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('mobileGraphTemplateHeader')));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

TpButton _button(WidgetTester tester, String key) =>
    tester.widget<TpButton>(find.byKey(ValueKey(key)));

const _staleMessage =
    'The graph or template list changed. Refresh before continuing.';

void main() {
  testWidgets('stays idle until expanded, then lists lazily', (tester) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      for (var i = 0; i < 25; i++)
        {'id': 'tpl$i', 'name': 'Template $i', 'count': i + 1},
    ];
    await _pump(tester, host);

    expect(host.calls, isEmpty);
    expect(find.text('Task templates'), findsOneWidget);
    expect(find.text('Save current graph'), findsNothing);

    await _toggleHeader(tester);
    expect(host.calls, [
      {'op': 'list'},
    ]);
    expect(find.text('Template 0'), findsOneWidget);
    expect(find.text('Template 19'), findsOneWidget);
    expect(find.text('Template 20'), findsNothing);

    // Collapsing drops the loaded list; reopening lists again.
    await _toggleHeader(tester);
    expect(find.text('Template 0'), findsNothing);
    expect(find.text('Save current graph'), findsNothing);
    await _toggleHeader(tester);
    expect(host.calls.length, 2);
    expect(find.text('Template 0'), findsOneWidget);
  });

  testWidgets('disabled host explains unavailability and never requests', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    await _pump(tester, host, enabled: false);

    expect(
      find.text('This desktop version cannot manage task templates.'),
      findsOneWidget,
    );
    await _toggleHeader(tester);
    expect(host.calls, isEmpty);
    expect(find.text('Save current graph'), findsNothing);
  });

  testWidgets('shows an empty state when the host has no templates', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    await _pump(tester, host);
    await _toggleHeader(tester);

    expect(find.text('No saved templates yet.'), findsOneWidget);
    expect(host.calls, [
      {'op': 'list'},
    ]);
  });

  testWidgets('saves the current graph with the latest list ticket', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 3},
    ];
    host.onRefresh = () async {
      host.state.value = _state(
        ticket: 't2',
        tasks: const [
          {'id': 'a'},
          {'id': 'b'},
        ],
      );
    };
    await _pump(tester, host);
    await _toggleHeader(tester);

    expect(
      find.text(
        'The computer saves task titles and prompts in plain text. Paired devices can apply or delete these workspace templates.',
      ),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('mobileGraphTemplateName')),
      'Nightly',
    );
    await tester.pump();
    await _tapKey(tester, 'mobileGraphTemplateSave');

    expect(host.calls, [
      {'op': 'list'},
      {'op': 'save', 'name': 'Nightly', 'ticket': 't1'},
      {'op': 'list'},
    ]);
    expect(host.refreshCount, 1);
    expect(find.text('Template saved.'), findsOneWidget);
    expect(find.text('Daily'), findsOneWidget);
    final input = tester.widget<TpInput>(
      find.byKey(const ValueKey('mobileGraphTemplateName')),
    );
    expect(input.controller!.text, isEmpty);
    expect(
      _button(tester, 'mobileGraphTemplateApply:tpl1').onPressed,
      isNotNull,
    );
  });

  testWidgets('refuses to save an empty graph or a blank name', (tester) async {
    final host = _Host(state: _state(tasks: const []));
    addTearDown(host.dispose);
    await _pump(tester, host);
    await _toggleHeader(tester);

    expect(_button(tester, 'mobileGraphTemplateSave').onPressed, isNull);
    await tester.tap(
      find.byKey(const ValueKey('mobileGraphTemplateSave')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(host.calls.where((c) => c['op'] == 'save'), isEmpty);

    host.state.value = _state(
      tasks: const [
        {'id': 'a'},
      ],
    );
    await tester.pumpAndSettle();
    expect(_button(tester, 'mobileGraphTemplateSave').onPressed, isNotNull);

    await _tapKey(tester, 'mobileGraphTemplateSave');
    expect(find.text('Enter a template name.'), findsOneWidget);
    expect(host.calls.where((c) => c['op'] == 'save'), isEmpty);
    expect(host.refreshCount, 0);

    await tester.enterText(
      find.byKey(const ValueKey('mobileGraphTemplateName')),
      'x' * 81,
    );
    await tester.pump();
    await _tapKey(tester, 'mobileGraphTemplateSave');
    expect(find.text('Template name is too long.'), findsOneWidget);
    expect(host.calls.where((c) => c['op'] == 'save'), isEmpty);
  });

  testWidgets('apply stays disabled until pausing, idle trees, and limit', (
    tester,
  ) async {
    final host = _Host(state: _state(paused: false));
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 3},
    ];
    await _pump(tester, host);
    await _toggleHeader(tester);

    expect(_button(tester, 'mobileGraphTemplateApply:tpl1').onPressed, isNull);
    await tester.tap(
      find.byKey(const ValueKey('mobileGraphTemplateApply:tpl1')),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(host.calls.where((c) => c['op'] == 'apply'), isEmpty);
    expect(find.text('Apply template?'), findsNothing);

    host.state.value = _state(paused: true, workspaceMutation: true);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'A work tree operation is still running. Try again when it finishes.',
      ),
      findsOneWidget,
    );
    expect(_button(tester, 'mobileGraphTemplateApply:tpl1').onPressed, isNull);
    expect(_button(tester, 'mobileGraphTemplateSave').onPressed, isNull);
    expect(_button(tester, 'mobileGraphTemplateDelete:tpl1').onPressed, isNull);

    host.state.value = _state(
      tasks: [
        for (var i = 0; i < 48; i++) {'id': 'task$i'},
      ],
    );
    await tester.pumpAndSettle();
    expect(_button(tester, 'mobileGraphTemplateApply:tpl1').onPressed, isNull);

    host.state.value = _state(
      tasks: [
        for (var i = 0; i < 47; i++) {'id': 'task$i'},
      ],
    );
    await tester.pumpAndSettle();
    expect(
      _button(tester, 'mobileGraphTemplateApply:tpl1').onPressed,
      isNotNull,
    );
  });

  testWidgets('apply asks for confirmation and appends unbound tasks', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    host.onRefresh = () async {
      host.state.value = _state(ticket: 't2');
    };
    await _pump(tester, host);
    await _toggleHeader(tester);

    await _tapKey(tester, 'mobileGraphTemplateApply:tpl1');
    expect(find.text('Apply template?'), findsOneWidget);
    expect(
      find.text(
        'This adds tasks to the current graph. Assign panes before starting the graph.',
      ),
      findsOneWidget,
    );

    await _tapKey(tester, 'mobileGraphTemplateConfirmCancel');
    expect(host.calls.where((c) => c['op'] == 'apply'), isEmpty);
    expect(host.refreshCount, 0);

    await _tapKey(tester, 'mobileGraphTemplateApply:tpl1');
    await _tapKey(tester, 'mobileGraphTemplateConfirmApply');
    expect(host.calls, [
      {'op': 'list'},
      {'op': 'apply', 'id': 'tpl1', 'ticket': 't1'},
      {'op': 'list'},
    ]);
    expect(host.refreshCount, 1);
    expect(find.text('Template applied.'), findsOneWidget);
  });

  testWidgets('delete asks for confirmation before removing a template', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    host.onRefresh = () async {
      host.state.value = _state(ticket: 't2');
    };
    await _pump(tester, host);
    await _toggleHeader(tester);

    await _tapKey(tester, 'mobileGraphTemplateDelete:tpl1');
    expect(find.text('Delete template?'), findsOneWidget);
    await _tapKey(tester, 'mobileGraphTemplateConfirmCancel');
    expect(host.calls.where((c) => c['op'] == 'delete'), isEmpty);
    expect(host.refreshCount, 0);

    await _tapKey(tester, 'mobileGraphTemplateDelete:tpl1');
    await _tapKey(tester, 'mobileGraphTemplateConfirmDelete');
    expect(host.calls, [
      {'op': 'list'},
      {'op': 'delete', 'id': 'tpl1', 'ticket': 't1'},
      {'op': 'list'},
    ]);
    expect(host.refreshCount, 1);
    expect(find.text('Template deleted.'), findsOneWidget);
  });

  testWidgets('mismatched list ticket refreshes once and rereads', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    var listCalls = 0;
    host.handler = (args) async {
      if (args['op'] == 'list') {
        listCalls++;
        return {
          'ok': true,
          'items': host.items,
          'templateTicket': listCalls == 1
              ? 'old'
              : host.state.value['templateTicket'],
        };
      }
      return const {'ok': true};
    };
    host.onRefresh = () async {
      host.state.value = _state(ticket: 't2');
    };
    await _pump(tester, host);
    await _toggleHeader(tester);

    expect(host.refreshCount, 1);
    expect(listCalls, 2);
    expect(host.calls, [
      {'op': 'list'},
      {'op': 'list'},
    ]);
    expect(find.text('Daily'), findsOneWidget);
    expect(find.text(_staleMessage), findsNothing);
    expect(
      _button(tester, 'mobileGraphTemplateApply:tpl1').onPressed,
      isNotNull,
    );
  });

  testWidgets('persistent ticket mismatch stays stale until manual refresh', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    host.handler = (args) async {
      if (args['op'] == 'list') {
        return {'ok': true, 'items': host.items, 'templateTicket': 'old'};
      }
      return const {'ok': true};
    };
    await _pump(tester, host);
    await _toggleHeader(tester);

    // Only one automatic attempt is made.
    expect(host.refreshCount, 1);
    expect(host.calls.length, 2);
    expect(find.text(_staleMessage), findsOneWidget);
    expect(_button(tester, 'mobileGraphTemplateSave').onPressed, isNull);
    expect(_button(tester, 'mobileGraphTemplateApply:tpl1').onPressed, isNull);
    expect(_button(tester, 'mobileGraphTemplateDelete:tpl1').onPressed, isNull);

    host.handler = (args) async {
      if (args['op'] == 'list') {
        return {
          'ok': true,
          'items': host.items,
          'templateTicket': host.state.value['templateTicket'],
        };
      }
      return const {'ok': true};
    };
    await _tapKey(tester, 'mobileGraphTemplateRefresh');
    expect(host.calls.length, 3);
    expect(find.text(_staleMessage), findsNothing);
    expect(
      _button(tester, 'mobileGraphTemplateApply:tpl1').onPressed,
      isNotNull,
    );
  });

  testWidgets('a changed graph ticket turns the loaded list stale', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    await _pump(tester, host);
    await _toggleHeader(tester);
    expect(
      _button(tester, 'mobileGraphTemplateApply:tpl1').onPressed,
      isNotNull,
    );

    host.state.value = _state(ticket: 't9');
    await tester.pumpAndSettle();

    expect(find.text(_staleMessage), findsOneWidget);
    expect(_button(tester, 'mobileGraphTemplateSave').onPressed, isNull);
    expect(_button(tester, 'mobileGraphTemplateApply:tpl1').onPressed, isNull);

    await _tapKey(tester, 'mobileGraphTemplateRefresh');
    expect(find.text(_staleMessage), findsNothing);
    expect(host.calls.where((c) => c['op'] == 'list').length, 2);
    expect(
      _button(tester, 'mobileGraphTemplateApply:tpl1').onPressed,
      isNotNull,
    );
  });

  testWidgets('late list results are dropped after collapse', (tester) async {
    final host = _Host();
    addTearDown(host.dispose);
    final pending = Completer<Map<String, Object?>>();
    host.handler = (args) async {
      if (args['op'] == 'list') return pending.future;
      return const {'ok': true};
    };
    await _pump(tester, host);

    await tester.tap(find.byKey(const ValueKey('mobileGraphTemplateHeader')));
    await tester.pump();
    expect(find.text('Loading templates…'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('mobileGraphTemplateHeader')));
    await tester.pump();
    expect(find.text('Loading templates…'), findsNothing);

    pending.complete({
      'ok': true,
      'items': [
        {'id': 'tpl1', 'name': 'Daily', 'count': 2},
      ],
      'templateTicket': 't1',
    });
    await tester.pump();
    expect(host.calls.length, 1);
    expect(host.refreshCount, 0);
    expect(find.text('Daily'), findsNothing);

    host.handler = (args) async {
      if (args['op'] == 'list') {
        return {
          'ok': true,
          'items': [
            {'id': 'tpl2', 'name': 'Weekly', 'count': 1},
          ],
          'templateTicket': host.state.value['templateTicket'],
        };
      }
      return const {'ok': true};
    };
    await tester.tap(find.byKey(const ValueKey('mobileGraphTemplateHeader')));
    await tester.pumpAndSettle();
    expect(find.text('Weekly'), findsOneWidget);
    expect(find.text('Daily'), findsNothing);
    expect(host.calls.length, 2);
  });

  testWidgets('double taps send a single save request', (tester) async {
    final host = _Host();
    addTearDown(host.dispose);
    final pendingSave = Completer<Map<String, Object?>>();
    host.handler = (args) async {
      if (args['op'] == 'list') {
        return {
          'ok': true,
          'items': host.items,
          'templateTicket': host.state.value['templateTicket'],
        };
      }
      if (args['op'] == 'save') return pendingSave.future;
      return const {'ok': true};
    };
    host.onRefresh = () async {
      host.state.value = _state(ticket: 't2');
    };
    await _pump(tester, host);
    await _toggleHeader(tester);
    await tester.enterText(
      find.byKey(const ValueKey('mobileGraphTemplateName')),
      'Nightly',
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('mobileGraphTemplateSave')));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('mobileGraphTemplateSave')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(host.calls.where((c) => c['op'] == 'save').length, 1);

    pendingSave.complete({'ok': true});
    await tester.pumpAndSettle();
    expect(host.refreshCount, 1);
    expect(find.text('Template saved.'), findsOneWidget);
  });

  testWidgets('a save finishing after the host goes unavailable is ignored', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    final pendingSave = Completer<Map<String, Object?>>();
    host.handler = (args) async {
      if (args['op'] == 'list') {
        return {
          'ok': true,
          'items': host.items,
          'templateTicket': host.state.value['templateTicket'],
        };
      }
      if (args['op'] == 'save') return pendingSave.future;
      return const {'ok': true};
    };
    await _pump(tester, host);
    await _toggleHeader(tester);
    await tester.enterText(
      find.byKey(const ValueKey('mobileGraphTemplateName')),
      'Nightly',
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('mobileGraphTemplateSave')));
    await tester.pump();
    expect(host.calls.last, {'op': 'save', 'name': 'Nightly', 'ticket': 't1'});

    await tester.pumpWidget(_App(host: host, enabled: false));
    await tester.pump();
    expect(
      find.text('This desktop version cannot manage task templates.'),
      findsOneWidget,
    );

    pendingSave.complete({'ok': true});
    await tester.pumpAndSettle();
    expect(host.refreshCount, 0);
    expect(host.calls.length, 2);
    expect(find.text('Template saved.'), findsNothing);
  });

  testWidgets('rejected save keeps the list and reports the failure', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    host.handler = (args) async {
      if (args['op'] == 'list') {
        return {
          'ok': true,
          'items': host.items,
          'templateTicket': host.state.value['templateTicket'],
        };
      }
      return const {'ok': false};
    };
    await _pump(tester, host);
    await _toggleHeader(tester);
    await tester.enterText(
      find.byKey(const ValueKey('mobileGraphTemplateName')),
      'Nightly',
    );
    await tester.pump();
    await _tapKey(tester, 'mobileGraphTemplateSave');

    expect(find.text('Could not save the template.'), findsOneWidget);
    expect(find.text('Template saved.'), findsNothing);
    expect(host.refreshCount, 0);
    expect(find.text('Daily'), findsOneWidget);
    final input = tester.widget<TpInput>(
      find.byKey(const ValueKey('mobileGraphTemplateName')),
    );
    expect(input.controller!.text, 'Nightly');
  });

  testWidgets('apply and delete failures are reported without refreshing', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    host.handler = (args) async {
      if (args['op'] == 'list') {
        return {
          'ok': true,
          'items': host.items,
          'templateTicket': host.state.value['templateTicket'],
        };
      }
      return const {'ok': false};
    };
    await _pump(tester, host);
    await _toggleHeader(tester);

    await _tapKey(tester, 'mobileGraphTemplateApply:tpl1');
    await _tapKey(tester, 'mobileGraphTemplateConfirmApply');
    expect(find.text('Could not apply the template.'), findsOneWidget);
    expect(host.refreshCount, 0);

    await _tapKey(tester, 'mobileGraphTemplateDelete:tpl1');
    await _tapKey(tester, 'mobileGraphTemplateConfirmDelete');
    expect(find.text('Could not delete the template.'), findsOneWidget);
    expect(host.refreshCount, 0);
  });

  testWidgets('a failing refresh after save is reported and keeps the list', (
    tester,
  ) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    host.refreshThrows = true;
    await _pump(tester, host);
    await _toggleHeader(tester);
    await tester.enterText(
      find.byKey(const ValueKey('mobileGraphTemplateName')),
      'Nightly',
    );
    await tester.pump();
    await _tapKey(tester, 'mobileGraphTemplateSave');

    expect(host.calls.where((c) => c['op'] == 'save').length, 1);
    expect(host.refreshCount, 1);
    expect(host.calls.where((c) => c['op'] == 'list').length, 1);
    expect(find.text('Could not refresh the task graph.'), findsOneWidget);
    expect(find.text('Template saved.'), findsNothing);
  });

  testWidgets('load failures can be retried from the panel', (tester) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.handler = (args) async {
      if (args['op'] == 'list') return const {'ok': false};
      return const {'ok': true};
    };
    await _pump(tester, host);
    await _toggleHeader(tester);

    expect(find.text('Could not load templates.'), findsOneWidget);
    expect(_button(tester, 'mobileGraphTemplateSave').onPressed, isNull);
    expect(
      find.byKey(const ValueKey('mobileGraphTemplateRefresh')),
      findsOneWidget,
    );

    host.handler = (args) async {
      if (args['op'] == 'list') throw StateError('offline');
      return const {'ok': true};
    };
    await _tapKey(tester, 'mobileGraphTemplateRefresh');
    expect(find.text('Could not load templates.'), findsOneWidget);

    host.items = [
      {'id': 'tpl1', 'name': 'Daily', 'count': 2},
    ];
    host.handler = (args) async {
      if (args['op'] == 'list') {
        return {
          'ok': true,
          'items': host.items,
          'templateTicket': host.state.value['templateTicket'],
        };
      }
      return const {'ok': true};
    };
    await _tapKey(tester, 'mobileGraphTemplateRefresh');

    expect(find.text('Daily'), findsOneWidget);
    expect(find.text('Could not load templates.'), findsNothing);
    expect(host.calls.where((c) => c['op'] == 'list').length, 3);
    expect(
      _button(tester, 'mobileGraphTemplateApply:tpl1').onPressed,
      isNotNull,
    );
  });

  testWidgets('lays out on narrow phones without overflow', (tester) async {
    final host = _Host();
    addTearDown(host.dispose);
    host.items = [
      {
        'id': 'tpl1',
        'name':
            'A very long template name that wraps across lines on a small '
            'phone screen without pushing buttons off-screen',
        'count': 12,
      },
    ];
    await _pump(tester, host, size: const Size(320, 640));
    await _toggleHeader(tester);

    expect(find.textContaining('A very long template name'), findsOneWidget);
    expect(find.text('12 tasks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
