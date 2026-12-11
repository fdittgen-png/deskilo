// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4815 -- a booking's details tell its day and hours on the business's clock, as the calendar draws it: a member whose
// own preference (or a personal surface) reads the device's zone never sees a morning moved to 23:00 of the day before.
// The business keeps New York time here, so the device zone of any machine running this differs from it.
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_accessory_repository.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  setUpAll(() => WorkspaceTime.install('America/New_York'));
  tearDownAll(WorkspaceTime.reset);

  testWidgets('a morning reads 08:00 – 12:00 on its own day, whatever zone the device or the member reads', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final start = WorkspaceTime.at(2026, 12, 7, 8);
    final reservation = Reservation(
      id: 'res-morning',
      workspaceId: 'ws-1',
      seatId: 'seat-4',
      memberId: 'member-2',
      startsAt: start,
      endsAt: start.add(const Duration(hours: 4)),
      status: ReservationStatus.completed,
    );
    await pumpApp(
      tester,
      Scaffold(body: ReservationDetailSheet(reservation: reservation)),
      overrides: standardTestOverrides(
        floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        reservations: FakeReservationRepository(),
        accessories: FakeAccessoryRepository(),
        // the member reads the device's zone (as a personal surface does)
        timeZoneMode: TimeZoneMode.device,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('08:00 – 12:00'), findsOneWidget);
    expect(find.textContaining('Dec 7'), findsWidgets);
  });
}
