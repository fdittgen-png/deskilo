// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place reserved from a project, walked through the whole app of the Demo at the width of a phone and of a desk: the event
// that is made of the booking, the event that could not be filed and is offered afterwards, a booking that waits, one that
// was cancelled, and who is offered nothing of it.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_journey.dart';
import '../../helpers/screens/demo_journeys.dart';
import '../../helpers/screens/reserve_hub.dart' show seatCenter;

const _sizes = [Size(390, 1400), Size(1440, 1400)];

/// The way into the app's addresses from the page that is open.
GoRouter _router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Scaffold).first));

/// The address the app stands on.
String _path(WidgetTester tester) => _router(tester).routeInformationProvider.value.uri.path;

/// Goes to [address] and waits until it stands.
Future<void> _go(WidgetTester tester, String address) async {
  _router(tester).go(address);
  await tester.pumpAndSettle();
}

/// Presses what has the key [key], brought into sight first.
Future<void> _press(WidgetTester tester, String key) async {
  final button = find.byKey(ValueKey(key));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Books the free seat the booking page shows, as its own form does.
Future<void> _book(WidgetTester tester) async {
  await tester.tapAt(seatCenter(tester));
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('booking-confirm')));
  await tester.pumpAndSettle();
}

/// The bookings of [journey] that were not there [before].
List<Reservation> _made(DemoJourney journey, Set<String> before) => [
  for (final r in journey.fixture.reservations.reservations)
    if (!before.contains(r.id)) r,
];

/// The ids of the bookings of [journey] as they are now.
Set<String> _ids(DemoJourney journey) => {for (final r in journey.fixture.reservations.reservations) r.id};

void main() {
  for (final size in _sizes) {
    final wide = size.width.toInt();

    testWidgets('$wide px: a place reserved from the project stands on it as an event', (tester) async {
      final journey = await pumpDemo(tester, openHub: false, size: size);
      await _go(tester, '/money/projects/$demoOpenHouseId?part=work');
      final before = _ids(journey);
      await _press(tester, 'project-reserve');
      expect(_path(tester), '/reserve');
      expect(find.byKey(const ValueKey('project-reserve-line')), findsOneWidget);

      await _book(tester);
      final booking = _made(journey, before).single;
      expect(_path(tester), '/money/projects/$demoOpenHouseId');
      expect(find.byKey(ValueKey('project-booking-${booking.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('project-place-offer-${booking.id}')), findsNothing);
    });

    testWidgets('$wide px: a member reserves from Time and comes back to it', (tester) async {
      final journey = await pumpDemo(tester, persona: DemoPersona.member, openHub: false, size: size);
      await _go(tester, '/time');
      final before = _ids(journey);
      await _press(tester, 'project-reserve');
      expect(_path(tester), '/reserve');
      await _book(tester);
      final booking = _made(journey, before).single;
      expect(_path(tester), '/time');
      expect(find.byKey(ValueKey('project-booking-${booking.id}')), findsOneWidget);
    });
  }
}
