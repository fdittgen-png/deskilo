// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1301 S3 — the booking sheet answers "place · date · time · confirm"
// without scrolling past what a member rarely needs, and a booking ends
// on the reservation itself, one tap away.
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/reserve_hub.dart' show pumpHub, seatCenter;
import '../../helpers/test_clock.dart' show kTestNow;

void main() {
  testWidgets('operator actions wait behind Manage resource; confirm stays in view',
      (tester) async {
    await pumpHub(tester);
    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();

    expect(find.byType(BookingSheet), findsOneWidget);
    expect(find.byKey(const ValueKey('booking-confirm')), findsOneWidget);
    expect(find.text('Make not reservable'), findsNothing,
        reason: 'taking a seat out of service is not part of booking it');

    final more = find.byKey(const ValueKey('booking-manage-options'));
    expect(more, findsOneWidget);
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Make not reservable'), findsOneWidget);
  });

  testWidgets('a booking ends on the reservation: Details opens its sheet',
      (tester) async {
    final repo = await pumpHub(tester);
    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('booking-confirm')));
    await tester.pumpAndSettle();

    expect(repo.reservations, hasLength(1));
    final details = find.descendant(
        of: find.byType(SnackBar), matching: find.text('Details'));
    expect(details, findsOneWidget);

    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.byType(ReservationDetailSheet), findsOneWidget);
  });

  testWidgets('a place somebody else took meanwhile is refused, and the plan then shows it as taken', (tester) async {
    final repo = await pumpHub(tester);
    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();
    final free = find.byKey(const ValueKey('booking-confirm'));
    expect(free, findsOneWidget);

    // another member books the whole day while the sheet is open
    final day = DateTime(kTestNow.year, kTestNow.month, kTestNow.day);
    repo.reservations.add(
      Reservation(
        id: 'faster',
        workspaceId: 'ws-1',
        seatId: 'seat-4',
        memberId: 'member-2',
        startsAt: day,
        endsAt: day.add(const Duration(days: 1)),
        status: ReservationStatus.reserved,
      ),
    );
    await tester.tap(free);
    await tester.pumpAndSettle();
    expect(repo.reservations, hasLength(1), reason: 'nothing was booked');

    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();
    expect(free, findsNothing, reason: 'the place is no longer offered');
  });
}
