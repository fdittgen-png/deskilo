// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4813 -- the owner's walk of 10 Dec: Calendar › Alerts, a member's request to delete a booking, Accept. The
// booking it names is gone from the bookings and from the calendar, and the decision says so; Refuse leaves the
// booking as it was.
import 'package:deskilo/app/desk_calendar/desk_booking_chip.dart' show deskBookingKey;
import 'package:deskilo/app/router.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/demo_journeys.dart' show pumpDemo;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

const _request = 'demo-delete-request';

Future<void> _decide(WidgetTester tester, {required bool accept}) async {
  ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go('/calendar?view=alerts');
  await _settle(tester);
  final entry = find.byKey(const ValueKey('calendar-decisions-entry'));
  if (entry.evaluate().isNotEmpty) {
    await tester.ensureVisible(entry.first);
    await tester.tap(entry.first);
    await _settle(tester);
  }
  final button = find.byKey(
    ValueKey('pending-decisions-section-event-${accept ? 'accept' : 'reject'}-$_request'),
    skipOffstage: false,
  );
  expect(button, findsOneWidget, reason: 'the deletion request is listed for the owner');
  await Scrollable.ensureVisible(tester.element(button), alignment: 0.5);
  await _settle(tester);
  await tester.tap(button);
  await _settle(tester);
}

void main() {
  testWidgets('accepting a deletion request removes the booking it names, and says so', (tester) async {
    final journey = await pumpDemo(tester, openHub: false, size: const Size(1432, 735));
    final target = journey.fixture.events.events.singleWhere((e) => e.id == _request).payload['reservation_id']! as String;
    await _decide(tester, accept: true);
    final booking = journey.fixture.reservations.reservations.singleWhere((r) => r.id == target);
    expect(booking.status, ReservationStatus.cancelled, reason: 'the booking the request names is cancelled');
    expect(find.byKey(const ValueKey('pending-decisions-section-event-accept-$_request'), skipOffstage: false),
        findsNothing);
    expect(find.textContaining('Accepted:'), findsOneWidget, reason: 'the decision says what it did');
    // the calendar's week of the booking no longer shows it
    final day = booking.startsAt.toIso8601String().substring(0, 10);
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .read(routerProvider)
        .go('/calendar?view=week&day=$day');
    await _settle(tester);
    expect(find.byKey(deskBookingKey(target), skipOffstage: false), findsNothing);
  });

  testWidgets('refusing a deletion request leaves the booking as it was', (tester) async {
    final journey = await pumpDemo(tester, openHub: false, size: const Size(1432, 735));
    final target = journey.fixture.events.events.singleWhere((e) => e.id == _request).payload['reservation_id']! as String;
    final before = journey.fixture.reservations.reservations.singleWhere((r) => r.id == target).status;
    await _decide(tester, accept: false);
    expect(journey.fixture.reservations.reservations.singleWhere((r) => r.id == target).status, before);
  });
}
