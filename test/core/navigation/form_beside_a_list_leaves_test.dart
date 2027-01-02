// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A form opened at the side of a list asks before the router takes its page
// away (the browser's Back, a link), as Escape does, and asks once.
import 'dart:io';

import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/pump_app.dart';

/// A finder by the key of a button or a dialog.
Finder keyed(String key) => find.byKey(ValueKey(key));

/// Opens a list at [at] with a form over it in which 'Atelier' is typed.
Future<GoRouter> _typed(WidgetTester tester, String at) async {
  tester.view
    ..physicalSize = const Size(1440, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext list;
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(path: '/overview', builder: (_, _) => const Scaffold(body: Text('overview'))),
      GoRoute(
        path: '/list',
        onExit: leaveRecord,
        builder: (context, _) {
          list = context;
          return const Scaffold(body: Text('list'));
        },
        routes: [
          GoRoute(
            path: ':id',
            onExit: leaveRecord,
            pageBuilder: (context, state) => recordPage(context, state, (id) => Text(id)),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(tester, null, router: router);
  await tester.pumpAndSettle();
  showTask<void>(
    list,
    size: TaskSize.beside,
    builder: (_) => const Material(child: TextField(key: ValueKey('name'), autofocus: true)),
  ).ignore();
  await tester.pumpAndSettle();
  await tester.enterText(keyed('name'), 'Atelier');
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('keep editing: the form and what was typed stay', (tester) async {
    final router = await _typed(tester, '/list');
    router.go('/overview');
    await tester.pumpAndSettle();
    expect(keyed('unsaved-changes-dialog'), findsOneWidget);
    await tester.tap(keyed('unsaved-changes-keep'));
    await tester.pumpAndSettle();
    expect(find.text('Atelier'), findsOneWidget);
    expect(find.text('overview'), findsNothing);
  });

  testWidgets('discard: one question, also where the record and its list both ask', (tester) async {
    final router = await _typed(tester, '/list/a');
    router.go('/overview');
    await tester.pumpAndSettle();
    await tester.tap(keyed('unsaved-changes-discard'));
    await tester.pumpAndSettle();
    expect(keyed('unsaved-changes-dialog'), findsNothing);
    expect(find.text('overview'), findsOneWidget);
  });

  testWidgets('a form that was closed asks nothing more', (tester) async {
    final router = await _typed(tester, '/list');
    Navigator.of(tester.element(keyed('name'))).pop();
    router.go('/overview');
    await tester.pumpAndSettle();
    expect(keyed('unsaved-changes-dialog'), findsNothing);
    expect(find.text('overview'), findsOneWidget);
  });

  test('every list with records beside it asks on its way out', () {
    for (final file in Directory('lib/app/routes').listSync().whereType<File>()) {
      final source = file.readAsStringSync();
      final records = RegExp(r'\brecordPage\(|stockItemRoutePage\b').allMatches(source).where((m) => m.start > 0).length;
      if (records == 0 && !source.contains('BillingCustomersScreen()')) continue;
      final asks = RegExp(r'onExit: leaveRecord\b').allMatches(source).length;
      expect(asks, greaterThanOrEqualTo(records == 0 ? 2 : records + 1), reason: file.path);
    }
  });
}
