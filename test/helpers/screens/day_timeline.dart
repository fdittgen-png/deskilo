// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in day_timeline_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/calendar/presentation/widgets/day_timeline.dart';
import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_floor_plan_repository.dart';
import '../mock_providers.dart';
import '../pump_app.dart';

/// A reservation today from [startHour] to [startHour]+2 on the seeded
/// seat ('seat-4' = A1) unless [seatId]/[officeId] say otherwise.
Reservation todayReservation({
  String id = 'res-1',
  String memberId = 'member-1',
  String? seatId = 'seat-4',
  String? officeId,
  int startHour = 9,
}) {
  final now = kTestNow;
  final start = WorkspaceTime.at(now.year, now.month, now.day, startHour);
  return Reservation(
    id: id,
    workspaceId: 'ws-1',
    seatId: seatId,
    officeId: officeId,
    memberId: memberId,
    startsAt: start,
    endsAt: start.add(const Duration(hours: 2)),
    status: ReservationStatus.reserved,
  );
}

/// Adds a second level ('First floor') with office/desk and seat 'B1'
/// (id 'seat-9') to the seeded small plan.
void addSecondLevel(FakeFloorPlanRepository plans) {
  plans.levels.add(
    const Level(
      id: 'level-9',
      workspaceId: 'ws-1',
      name: 'First floor',
      sortOrder: 1,
    ),
  );
  plans.offices.add(
    const Office(
      id: 'office-9',
      workspaceId: 'ws-1',
      levelId: 'level-9',
      name: 'Quiet room',
      color: 1,
      bookableAsWhole: false,
      rect: GridRect(x: 0, y: 0, w: 30, h: 20),
    ),
  );
  plans.desks.add(
    const Desk(
      id: 'desk-9',
      workspaceId: 'ws-1',
      officeId: 'office-9',
      name: 'Corner desk',
      rect: GridRect(x: 2, y: 2, w: 12, h: 4),
    ),
  );
  plans.seats.add(
    const Seat(
      id: 'seat-9',
      workspaceId: 'ws-1',
      deskId: 'desk-9',
      name: 'B1',
      x: 2,
      y: 2,
      orientation: SeatOrientation.n,
      chair: 'standard',
      amenities: [],
    ),
  );
}

/// Shows the day's timeline as Reserve does, for member-1. [mutatePlans] tweaks the seeded plan before (e.g. an extra
/// level without seats, #221). Gives back what was asked for: a booking by its id, a free hour as `seat hour`.
Future<List<String>> pumpTimeline(
  WidgetTester tester, {
  List<Reservation> seed = const [],
  bool twoLevels = false,
  void Function(FakeFloorPlanRepository plans)? mutatePlans,
}) async {
  final plans = FakeFloorPlanRepository()..seedSmallPlan(), asked = <String>[];
  if (twoLevels) addSecondLevel(plans);
  mutatePlans?.call(plans);
  await pumpApp(
    tester,
    Scaffold(
      body: DayTimeline(
        day: kTestNow,
        reservations: seed,
        myMemberId: 'member-1',
        onReservationTap: (reservation) => asked.add(reservation.id),
        onFreeSeatTapAt: (seat, at) => asked.add('${seat.id} ${WorkspaceTime.wall(at).hour}'),
      ),
    ),
    overrides: standardTestOverrides(
      floorPlan: plans,
      workspace: FakeWorkspaceRepository.withWorkspace()..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'},
    ),
    size: const Size(800, 1400),
  );
  await tester.pumpAndSettle();
  return asked;
}
