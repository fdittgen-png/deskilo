// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A message belongs to the page it was raised on, and lies over no sheet that opens after it. One with an undo stays in
// both cases: the way back is not taken from the person.
import 'dart:async';

import 'package:deskilo/core/ui/app_sheet.dart';
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// An app with two pages.
Future<GoRouter> _pump(WidgetTester tester) async {
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      for (final path in ['/start', '/other'])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text(path)),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return router;
}

BuildContext _at(GoRouter router) => router.routerDelegate.navigatorKey.currentContext!;

final _undo = UndoAction(label: 'Undo', onPressed: () {});

void main() {
  /// Opens another page and gives the message raised before it time to go.
  Future<void> leave(WidgetTester tester, GoRouter router) async {
    router.go('/other');
    await tester.pumpAndSettle();
  }

  /// Opens a sheet over the page.
  Future<void> openSheet(WidgetTester tester, GoRouter router) async {
    unawaited(showAppSheet<void>(context: _at(router), builder: (_) => const SizedBox(height: 200, child: Text('sheet'))));
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsOneWidget);
  }

  for (final (name, go) in [('another page', leave), ('a sheet', openSheet)]) {
    testWidgets('a message goes when $name opens', (tester) async {
      final router = await _pump(tester);
      AppSnack.success(_at(router), 'booked', action: SnackBarAction(label: 'Details', onPressed: () {}));
      await tester.pumpAndSettle();
      expect(find.text('booked'), findsOneWidget);
      await go(tester, router);
      expect(find.text('booked'), findsNothing);
    });

    testWidgets('a message with an undo stays when $name opens', (tester) async {
      final router = await _pump(tester);
      AppSnack.info(_at(router), 'removed', action: _undo);
      await tester.pumpAndSettle();
      await go(tester, router);
      expect(find.text('removed'), findsOneWidget);
    });
  }

  testWidgets('a failure stays when a sheet opens by itself after it', (tester) async {
    final router = await _pump(tester);
    AppSnack.error(_at(router), 'not remembered');
    await tester.pumpAndSettle();
    await openSheet(tester, router);
    expect(find.text('not remembered'), findsOneWidget);
  });

  testWidgets('a message raised with the way to another page is read there', (tester) async {
    final router = await _pump(tester);
    AppSnack.success(_at(router), 'saved');
    await leave(tester, router);
    expect(find.text('saved'), findsOneWidget);
  });

  testWidgets('a message raised from inside an open sheet stays', (tester) async {
    final router = await _pump(tester);
    await openSheet(tester, router);
    AppSnack.error(_at(router), 'refused');
    await tester.pumpAndSettle();
    expect(find.text('refused'), findsOneWidget);
  });
}
