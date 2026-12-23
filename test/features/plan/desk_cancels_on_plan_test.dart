// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever runs the desk cancels a booking on the plan from its own sheet, whether the person may be checked in now or not;
// a member without the right is told who has the seat and is offered no cancel.

import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/book_for_others.dart' show pumpPlanWithRoster;
import '../../helpers/screens/plan_screen.dart' show foreignReservation, seatCenter;
import '../../helpers/screens/time_scroller.dart' show pickChipTime;

/// Taps the sheet's cancel and answers its question.
Future<void> cancelFromSheet(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('reservation-cancel')));
  await tester.tap(find.byKey(const ValueKey('reservation-cancel')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('reservation-detail-sheet-plan-cancel-reservation-button')));
  await tester.pumpAndSettle();
}

void main() {
  // #490 — the fixture workspace is Europe/Berlin; anchor the SEEDS to
  // it too, so the suite passes on any device timezone.
  setUpAll(() => WorkspaceTime.install('Europe/Berlin'));
  tearDownAll(WorkspaceTime.reset);
  testWidgets('the owner cancels the booking of a member who may be checked in', (tester) async {
    final env = await pumpPlanWithRoster(
      tester,
      seedReservations: (repo) => repo.reservations.add(foreignReservation()),
    );

    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();

    // Window is open, so both admin tiles show.
    expect(find.text('Check in Ana Lima'), findsOneWidget);
    await cancelFromSheet(tester);

    expect(env.reservations.reservations.single.status,
        ReservationStatus.cancelled);
    expect(find.text('Reservation cancelled.'), findsOneWidget);
  });

  testWidgets('browsing a FUTURE foreign reservation: the owner can '
      'cancel it but not check in', (tester) async {
    final now = kTestNow;
    final env = await pumpPlanWithRoster(
      tester,
      seedReservations: (repo) => repo.reservations.add(
        Reservation(
          id: 'res-foreign-future',
          workspaceId: 'ws-1',
          seatId: 'seat-4',
          memberId: 'member-2',
          startsAt: WorkspaceTime.at(now.year, now.month, now.day, 23),
          endsAt: WorkspaceTime.at(now.year, now.month, now.day, 23, 45),
          status: ReservationStatus.reserved,
        ),
      ),
    );

    await pickChipTime(tester, 'reserve-from-chip', hour: '23', minute: '00');
    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();

    expect(find.text('Check in Ana Lima'), findsNothing,
        reason: 'presence rule: nobody is standing there yet');
    await cancelFromSheet(tester);

    expect(env.reservations.reservations.single.status,
        ReservationStatus.cancelled);
  });

  testWidgets('a plain member is offered no cancel', (tester) async {
    final env = await pumpPlanWithRoster(
      tester,
      viewerIsOwner: false,
      seedReservations: (repo) => repo.reservations.add(foreignReservation()),
    );

    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reservation-cancel')), findsNothing);
    expect(env.reservations.reservations.single.status,
        ReservationStatus.reserved);
  });
}
