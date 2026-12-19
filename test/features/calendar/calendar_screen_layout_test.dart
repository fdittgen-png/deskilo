// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 -- the classic calendar on the page standard: at the desk the month and its controls stand beside the chosen
// day, on a phone above it; a booking's cancel is the kit's row menu, and a refused cancel says so and can be tried
// again.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';

/// Refuses a cancel while [refuse] is on.
class _RefusingCancels extends FakeReservationRepository {
  bool refuse = false;

  @override
  Future<void> cancel(String reservationId) async {
    if (refuse) throw StateError('the cancel was refused (test)');
    return super.cancel(reservationId);
  }
}

Reservation _today() {
  final start = WorkspaceTime.at(kTestNow.year, kTestNow.month, kTestNow.day, 9);
  return Reservation(
    id: 'res-1',
    workspaceId: 'ws-1',
    seatId: 'seat-4',
    memberId: 'member-1',
    startsAt: start,
    endsAt: start.add(const Duration(hours: 2)),
    status: ReservationStatus.reserved,
  );
}

Future<_RefusingCancels> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _RefusingCancels()..reservations.add(_today());
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        reservations: repo,
        // The classic calendar: the hub and the desk's grids have their own files.
        workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: const {'calendarHub': false}),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(navDestination(Icons.calendar_month_outlined));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  setUpAll(() => WorkspaceTime.install('Europe/Berlin'));
  tearDownAll(WorkspaceTime.reset);

  const beside = ValueKey('calendar-beside');

  testWidgets('at the desk the month stands beside the chosen day', (tester) async {
    await _pump(tester, const Size(1440, 900));
    expect(find.byKey(beside), findsOneWidget);
    final month = tester.getRect(find.text('May 2026'));
    final booking = tester.getRect(find.textContaining('09:00'));
    expect(booking.left, greaterThan(month.right));
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone the month stands above the chosen day', (tester) async {
    await _pump(tester, const Size(400, 860));
    expect(find.byKey(beside), findsNothing);
    final month = tester.getRect(find.text('May 2026'));
    final booking = tester.getRect(find.textContaining('09:00'));
    expect(booking.top, greaterThan(month.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a refused cancel says so and keeps the booking; tried again, it is cancelled', (tester) async {
    final repo = await _pump(tester, const Size(1440, 900));
    final menu = find.byKey(const ValueKey('calendar-reservation-actions'));
    final cancel = find.byKey(const ValueKey('calendar-plan-cancel-reservation-button'));
    bool cancelled() => repo.reservations.single.status == ReservationStatus.cancelled;

    repo.refuse = true;
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(cancel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    expect(cancelled(), isFalse);

    repo.refuse = false;
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(cancel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(cancelled(), isTrue);
  });
}
