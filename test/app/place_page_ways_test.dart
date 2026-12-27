// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ways to the page of a place, from the pages that name one: each opens the page of that very place, and there is none while
// places are not booked.
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/navigation/place_seams.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/ui/place_page_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/place_page_host.dart';
import '../helpers/pump_app.dart';

final _studio = Routes.place('office', DemoSpace.studio);

void main() {
  testWidgets('from the sheet of a place on the plan, which closes; a chair has no way there', (tester) async {
    await openPlaceDemo(tester, '/space/office/${DemoSpace.studio}');
    await pressOnPlace(tester, find.byKey(const ValueKey('space-place-page')));
    expect(placeAddress(tester), _studio);
    expect(find.byKey(const ValueKey('space-place-page')), findsNothing);
    expect(find.byKey(const ValueKey('place-page-${DemoSpace.studio}')), findsOneWidget);
    await goToPlace(tester, '/space/seat/seat-1');
    expect(find.byKey(const ValueKey('space-place-page')), findsNothing);
  });

  testWidgets('from the class rooms', (tester) async {
    await openPlaceDemo(tester, Routes.sessionRooms);
    await pressOnPlace(tester, keyed('session-room-place-').first);
    expect(placeAddress(tester), startsWith('/place/'));
    expect(keyed('place-page-'), findsWidgets);
  });

  testWidgets('from the places of a lease, whose sheets close', (tester) async {
    await openPlaceDemo(tester, _studio);
    await pressOnPlace(tester, placeUse('lease'));
    await pressOnPlace(tester, keyed('lease-place-page-').first);
    expect(placeAddress(tester), startsWith('/place/'));
    expect(keyed('place-page-'), findsWidgets);
    expect(keyed('lease-place-page-'), findsNothing, reason: 'the sheets over the page are closed');
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('from a storage place and from a site, at $width px', (tester) async {
      await openPlaceDemo(tester, '/stock/places', width: width);
      if (width < 600) {
        await pressOnPlace(tester, keyed('stock-place-page-').first);
      } else {
        await _throughMenu(tester);
      }
      expect(placeAddress(tester), startsWith('/place/'));
      await goToPlace(tester, '/settings/sites');
      if (width < 600) {
        await pressOnPlace(tester, keyed('site-place-').first);
      } else {
        await _throughMenu(tester);
      }
      expect(placeAddress(tester), startsWith('/place/site/'));
    });
  }

  testWidgets('while places are not booked there is no way there', (tester) async {
    const button = PlacePageButton(place: (kind: 'office', id: 'o'));
    await pumpApp(tester, const Scaffold(body: button));
    expect(find.byType(TextButton), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpApp(tester, const Scaffold(body: button), overrides: [placePagesProvider.overrideWithValue(true)]);
    expect(find.byType(TextButton), findsOneWidget);
  });
}

/// Opens the menus of the rows until one leads to the page of a place, and takes it.
Future<void> _throughMenu(WidgetTester tester) async {
  final menus = find.byWidgetPredicate((w) => '${w.key}'.contains('-more'));
  for (var i = 0; i < menus.evaluate().length; i++) {
    await pressOnPlace(tester, menus.at(i));
    final way = find.byIcon(Icons.place_outlined).hitTestable();
    if (way.evaluate().isNotEmpty) return pressOnPlace(tester, way.last);
    await escapeFromPlace(tester);
  }
  fail('no row leads to the page of a place');
}
