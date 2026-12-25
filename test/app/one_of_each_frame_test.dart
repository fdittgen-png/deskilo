// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A frame with destinations stands once among the open pages: a page of it opened over another page goes into the frame that
// is there, and whoever waited for a page closed on the way is answered.
import 'dart:async';

import 'package:deskilo/app/open_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// A frame with two destinations beside two plain pages.
GoRouter _router() => GoRouter(
  initialLocation: '/plain',
  routes: [
    for (final path in ['/plain', '/other']) GoRoute(path: path, builder: (_, _) => Scaffold(body: Text(path))),
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => Scaffold(body: shell),
      branches: [
        for (final path in ['/one', '/two'])
          StatefulShellBranch(routes: [GoRoute(path: path, builder: (_, _) => Text(path))]),
      ],
    ),
  ],
);

void main() {
  testWidgets('the page opens in the frame that is there, and back leads through it', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: openPagesConfig(router)));
    await tester.pumpAndSettle();
    Future<Object?> open(String path) => router.push<Object?>(path);
    unawaited(open('/one'));
    await tester.pumpAndSettle();
    var answered = false;
    unawaited(open('/other').then((_) => answered = true));
    await tester.pumpAndSettle();
    expect(find.text('/other'), findsOneWidget);

    unawaited(open('/two'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('/two'), findsOneWidget);
    expect(find.text('/other', skipOffstage: false), findsNothing);
    expect(answered, isTrue);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('/one'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('/plain'), findsOneWidget);
  });

  testWidgets('without the frame below, pages lie over each other as before', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: openPagesConfig(router)));
    for (final path in ['/other', '/one']) {
      unawaited(router.push(path));
      await tester.pumpAndSettle();
    }
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('/other'), findsOneWidget);
  });
}
