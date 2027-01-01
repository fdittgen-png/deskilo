// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages that are open stay the same ones when the window changes: a page
// still answers whoever opened it, and no redirect sends an open page away.
// An address from outside is read by the router as before.
import 'dart:async';

import 'package:deskilo/app/open_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// A router of three pages; `/narrow` sends whoever opens it in a wide window
/// on to `/wide`, as the cash page does at the desk.
GoRouter _pages() => GoRouter(
  routes: [
    for (final path in ['/', '/next', '/wide'])
      GoRoute(path: path, builder: (_, _) => Text(path)),
    GoRoute(
      path: '/narrow',
      redirect: (context, _) => _isWide(context) ? '/wide' : null,
      builder: (_, _) => const Text('/narrow'),
    ),
  ],
);

/// Whether the window of [context] is a wide one, followed as it changes.
bool _isWide(BuildContext context) => MediaQuery.sizeOf(context).width > 900;

/// An app that draws a wide window around its router as the desk does, which
/// gives the router another place in the tree.
Future<GoRouter> _open(WidgetTester tester) async {
  tester.view
    ..physicalSize = const Size(600, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = _pages();
  addTearDown(router.dispose);
  final config = openPagesConfig(router);
  await tester.pumpWidget(
    MaterialApp.router(
      routerConfig: config,
      builder: (context, child) => _isWide(context)
          ? Row(children: [const SizedBox(width: 80), Expanded(child: child!)])
          : child!,
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// Gives the window another width.
Future<void> _resize(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 900);
  await tester.pumpAndSettle();
}

/// The address of the page on top.
String _on(GoRouter router) =>
    router.routerDelegate.currentConfiguration.last.matchedLocation;

void main() {
  for (final (what, width) in [
    ('drawn around the router', 1200.0),
    ('only wider', 700.0),
  ]) {
    testWidgets('a page still answers when the window is $what', (
      tester,
    ) async {
      final router = await _open(tester);
      String? answer;
      unawaited(
        router.push<String>('/next').then((given) => answer = given),
      );
      await tester.pumpAndSettle();
      await _resize(tester, width);
      expect(find.text('/next'), findsOneWidget);
      router.pop('done');
      await tester.pumpAndSettle();
      expect(answer, 'done');
      expect(_on(router), '/');
    });
  }

  testWidgets('a redirect that follows the window leaves an open page', (
    tester,
  ) async {
    final router = await _open(tester);
    router.go('/narrow');
    await tester.pumpAndSettle();
    await _resize(tester, 1200);
    expect(_on(router), '/narrow');
  });

  testWidgets('and sends on whoever arrives after that', (tester) async {
    final router = await _open(tester);
    await _resize(tester, 1200);
    router.go('/narrow');
    await tester.pumpAndSettle();
    expect(_on(router), '/wide');
  });

  testWidgets("the browser's Back shows the page before", (tester) async {
    final router = await _open(tester);
    final before = router.routeInformationProvider.value;
    router.go('/next');
    await tester.pumpAndSettle();
    expect(_on(router), '/next');
    await router.routeInformationProvider.didPushRouteInformation(
      RouteInformation(uri: before.uri, state: before.state),
    );
    await tester.pumpAndSettle();
    expect(_on(router), '/');
  });

  testWidgets('a page of a visit, met with the browser\'s Back after it was left, opens no page of the person\'s own business', (tester) async {
    final visit = _pages(), own = _pages();
    addTearDown(visit.dispose);
    addTearDown(own.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: openPagesConfig(visit, looking: true)));
    visit.go('/next');
    await tester.pumpAndSettle();
    final left = openPagesConfig(visit, looking: true).routeInformationParser!.restoreRouteInformation(visit.routerDelegate.currentConfiguration)!;
    await tester.pumpWidget(MaterialApp.router(key: UniqueKey(), routerConfig: openPagesConfig(own, afterLook: () => '/wide')));
    await tester.pumpAndSettle();
    final told = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.navigation, (call) async {
      if (call.method == 'routeInformationUpdated') told.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.navigation, null));
    await own.routeInformationProvider.didPushRouteInformation(RouteInformation(uri: left.uri, state: left.state));
    await tester.pumpAndSettle();
    expect(_on(own), '/wide');
    expect((told.single! as Map)['replace'], isTrue, reason: 'else the next Back would meet the same page of the visit again');
    final mine = openPagesConfig(own).routeInformationParser!.restoreRouteInformation(own.routerDelegate.currentConfiguration)!;
    own.go('/next');
    await tester.pumpAndSettle();
    await own.routeInformationProvider.didPushRouteInformation(RouteInformation(uri: mine.uri, state: mine.state));
    await tester.pumpAndSettle();
    expect(_on(own), '/wide', reason: 'a page of their own opens as ever');
  });
}
