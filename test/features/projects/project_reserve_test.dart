// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place reserved from a project, walked through the whole app of the Demo at the width of a phone and of a desk: the event
// that is made of the booking, the event that could not be filed and is offered afterwards, one that was
// cancelled, and the event that is taken out.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../helpers/screens/demo_journeys.dart';
import '../../helpers/screens/project_reserve_journey.dart';

void main() {
  for (final size in reserveSizes) {
    final wide = size.width.toInt();

    testWidgets('$wide px: a place reserved from the project stands on it as an event', (tester) async {
      final journey = await pumpDemo(tester, openHub: false, size: size);
      await goTo(tester, '/money/projects/$demoOpenHouseId?part=work');
      final before = bookingIds(journey);
      await pressKey(tester, 'project-reserve');
      expect(pathOf(tester), '/reserve');
      expect(find.byKey(const ValueKey('project-reserve-line')), findsOneWidget);

      await bookShownSeat(tester);
      final booking = bookingsMadeSince(journey, before).single;
      expect(pathOf(tester), '/money/projects/$demoOpenHouseId');
      expect(find.byKey(ValueKey('project-booking-${booking.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('project-place-offer-${booking.id}')), findsNothing);
    });

    testWidgets('$wide px: a member reserves from Time and comes back to it', (tester) async {
      final journey = await pumpDemo(tester, persona: DemoPersona.member, openHub: false, size: size);
      await goTo(tester, '/time');
      final before = bookingIds(journey);
      await pressKey(tester, 'project-reserve');
      expect(pathOf(tester), '/reserve');
      await bookShownSeat(tester);
      final booking = bookingsMadeSince(journey, before).single;
      expect(pathOf(tester), '/time');
      expect(find.byKey(ValueKey('project-booking-${booking.id}')), findsOneWidget);
    });
  }

  for (final size in reserveSizes) {
    final wide = size.width.toInt();

    testWidgets('$wide px: when the event cannot be filed the booking stands, and is linked afterwards', (tester) async {
      final journey = await pumpDemo(tester, openHub: false, size: size);
      await fileFittingOut(tester);
      await goTo(tester, '/money/projects/$fittingOut?part=work');
      final before = bookingIds(journey);
      await pressKey(tester, 'project-reserve');
      await endFittingOut(tester, '2020-01-02');
      await bookShownSeat(tester);
      final booking = bookingsMadeSince(journey, before).single;
      expect(pathOf(tester), '/reserve');
      expect(find.textContaining('Your booking stands'), findsOneWidget);
      expect(find.textContaining('outside the dates of the project'), findsOneWidget);
      expect(await eventsOfBooking(tester, booking.id, on: fittingOut), isEmpty);

      await endFittingOut(tester, null);
      await pressKey(tester, 'project-reserve-back');
      expect(pathOf(tester), '/money/projects/$fittingOut');
      await linkBooking(tester, 'project-place-link-${booking.id}');
      expect(find.byKey(ValueKey('project-booking-${booking.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('project-place-offer-${booking.id}')), findsNothing);
      expect(bookingsMadeSince(journey, before), hasLength(1));
    });

    testWidgets('$wide px: a cancelled booking is said on its event, and taking the event out leaves the booking', (
      tester,
    ) async {
      final journey = await pumpDemo(tester, openHub: false, size: size);
      final booking = await reserveForOpenHouse(tester, journey);
      final event = (await eventsOfBooking(tester, booking.id)).single['id'];

      await pressKey(tester, 'project-entry-remove-$event');
      expect(find.textContaining('The booking of the place stays'), findsOneWidget);
      expect(find.byKey(const ValueKey('project-remove-booking')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('project-remove-confirm')));
      await tester.pumpAndSettle();
      expect(await eventsOfBooking(tester, booking.id), isEmpty);
      expect(journey.fixture.reservations.reservations.firstWhere((r) => r.id == booking.id).isActive, isTrue);

      await linkBooking(tester, 'project-place-link-${booking.id}');
      await journey.fixture.reservations.cancel(booking.id);
      containerOf(tester).invalidate(projectWorkProvider);
      await tester.pumpAndSettle();
      expect(await eventsOfBooking(tester, booking.id), hasLength(1));
      expect(find.text('The booking of the place was cancelled'), findsOneWidget);
    });
  }

  testWidgets('time made of the event keeps the times of its booking, which its form shows and does not ask', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    final booking = await reserveForOpenHouse(tester, journey);
    await pressKey(tester, 'project-entry-log-${(await eventsOfBooking(tester, booking.id)).single['id']}');
    expect(find.byKey(const ValueKey('project-booked-times')), findsOneWidget);
    expect(find.byKey(const ValueKey('project-field-minutes')), findsNothing);
    expect(find.byKey(const ValueKey('project-field-day')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('project-booked-times')),
        matching: find.byKey(ValueKey('project-booking-open-${booking.id}')),
      ),
      findsOneWidget,
    );
  });
}
