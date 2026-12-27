// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's reference business through the real app, for the tests of the page of a place and of the ways to it.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'demo_journey.dart';

/// Opens the Demo's reference business as [persona] at the address [to].
Future<ProviderContainer> openPlaceDemo(
  WidgetTester tester,
  String to, {
  DemoPersona persona = DemoPersona.owner,
  double width = 1440,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root
      .read(pendingDemoLinkProvider.notifier)
      .hold(DemoLink.parse({'space': 'pezenas', 'to': '/calendar'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  await viewPlaceAs(tester, persona);
  await goToPlace(tester, to);
  return _app(tester);
}

ProviderContainer _app(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));

/// The visitor looks on as [persona] from now on, on whatever page they are.
Future<void> viewPlaceAs(WidgetTester tester, DemoPersona persona) async {
  // the session is held above the app, which is built anew for the persona
  final root = ProviderScope.containerOf(tester.element(find.byType(DeskiloRoot)));
  root.read(demoSessionControllerProvider.notifier).viewAs(persona);
  await tester.pumpAndSettle();
}

/// Goes to the address [to] as a link does.
Future<void> goToPlace(WidgetTester tester, String to) async {
  _app(tester).read(routerProvider).go(to);
  await tester.pumpAndSettle();
}

/// The address of the page on top.
String placeAddress(WidgetTester tester) =>
    _app(tester).read(routerProvider).routerDelegate.currentConfiguration.last.matchedLocation;

/// Presses what [finder] finds, scrolled into view first.
Future<void> pressOnPlace(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Presses Escape.
Future<void> escapeFromPlace(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
}

/// The line of the use [name], once it says something.
Finder placeUse(String name) =>
    find.descendant(of: find.byKey(ValueKey('place-use-$name')), matching: find.byType(ListTile));

/// The first thing whose key begins with [start].
Finder keyed(String start) =>
    find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(start));
