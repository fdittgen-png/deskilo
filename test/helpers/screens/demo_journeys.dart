// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in demo_journeys_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_routing.dart' show kDemoInstallationId;
import 'package:deskilo/core/navigation/navigation_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../demo_journey.dart';

import '../navigation.dart' show openReserveHub;

/// Enters the app on the demonstration fixture and opens the Reserve hub,
/// which is where a visitor lands.
///
/// The widget mounted is `DeskiloRoot`, not `DeskiloApp`: the
/// demonstration bar, the Demo container and every override a visitor
/// gets come from the product's own composition (#1564).
Future<DemoJourney> pumpDemo(
  WidgetTester tester, {
  DemoPersona persona = initialDemoPersona,
  bool openHub = true,
  Size size = const Size(800, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final journey = DemoJourney.start(persona: persona);
  addTearDown(journey.dispose);
  // #2414 — at this size the device default is the menu; these journeys
  // enter through the bar's round button, so the visitor has chosen it.
  journey.fixture.prefs.navigationStyle.style = NavigationStyle.classic.wire;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: journey.root,
      child: const DeskiloRoot(),
    ),
  );
  await tester.pumpAndSettle();
  if (openHub) {
    await openReserveHub(tester);
  }
  return journey;
}

/// The button of My places that goes into the business [id], by the reference the person's account gives it.
Finder openPlace(String id) => find.byKey(ValueKey('my-space-open-$kDemoInstallationId:$id'));

/// Brings the button of the business [id] into sight on My places and presses it.
Future<void> enterFromMyPlaces(WidgetTester tester, String id) async {
  // A fixed number of frames: the Demo keeps timers and streams alive.
  Future<void> frames() async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/me/spaces');
  await frames();
  await tester.scrollUntilVisible(
    openPlace(id),
    300,
    scrollable: find
        .descendant(of: find.byKey(const ValueKey('my-spaces-list')), matching: find.byType(Scrollable))
        .first,
  );
  await tester.pump();
  await tester.tap(openPlace(id));
  await frames();
}
