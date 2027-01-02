// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the browser's history never leads from a visit that was left to the same address in the person's own business, and Back
// gets past the pages of the visit.
import 'package:deskilo/app/open_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

GoRouter _pages() => GoRouter(routes: [for (final path in ['/', '/next', '/wide']) GoRoute(path: path, builder: (_, _) => Text(path))]);

String _on(GoRouter router) => router.routerDelegate.currentConfiguration.last.matchedLocation;

void main() {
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
