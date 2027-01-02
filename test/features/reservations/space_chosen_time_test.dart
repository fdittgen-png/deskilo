// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet of a whole room opened from a chosen time: the time it says, the state it shows and the
// booking it makes are all for that time.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/domain/space_code.dart';
import 'package:deskilo/features/reservations/presentation/widgets/space_scan.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Half past eight in the morning on the clock of the business, on a Monday.
final DateTime _now = WorkspaceTime.at(2026, 6, 15, 8, 30);

/// 17:45 to 19:45 of the same day.
final _evening = (start: WorkspaceTime.at(2026, 6, 15, 17, 45), end: WorkspaceTime.at(2026, 6, 15, 19, 45));

/// Opens the sheet of the small plan's office at [_now], from the time [chosen], with [taken] booked by somebody else.
Future<FakeReservationRepository> _open(
  WidgetTester tester, {
  required ({DateTime start, DateTime end}) chosen,
  ({DateTime start, DateTime end})? taken,
  Size size = const Size(800, 1400),
  double textScale = 1,
  int priceCents = 0,
}) async {
  final plans = FakeFloorPlanRepository()..seedSmallPlan();
  plans.offices[0] = plans.offices[0].copyWith(bookableAsWhole: true, priceCents: priceCents);
  final reservations = FakeReservationRepository()..now = (() => _now);
  if (taken != null) {
    reservations.reservations.add(
      Reservation(
        id: 'res-other',
        workspaceId: 'ws-1',
        officeId: plans.offices.first.id,
        memberId: 'member-2',
        startsAt: taken.start,
        endsAt: taken.end,
        status: ReservationStatus.reserved,
      ),
    );
  }
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'levelBooking': true})
    ..openWeekdays['ws-1'] = [1, 2, 3, 4, 5, 6, 7];
  workspace.myMember = workspace.myMember.copyWith(canReserveLevel: true);
  await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showSpaceSheet(
            context,
            kind: SpaceKind.office,
            space: (level: plans.levels.first, office: plans.offices.first, desk: null, seat: null, plan: null),
            initialWindow: chosen,
          ),
          child: const Text('open'),
        ),
      ),
    ),
    locale: const Locale('fr'),
    size: size,
    textScale: textScale,
    overrides: standardTestOverrides(
      floorPlan: plans,
      reservations: reservations,
      workspace: workspace,
      clock: FixedClock(_now),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return reservations;
}

void main() {
  testWidgets('the sheet of a room says the chosen time', (tester) async {
    await _open(tester, chosen: _evening);
    expect(find.textContaining('17:45'), findsOneWidget);
    expect(find.textContaining('19:45'), findsOneWidget);
    expect(find.textContaining('08:30'), findsNothing);
  });

  testWidgets('a room that is taken in the chosen time says so', (tester) async {
    await _open(tester, chosen: _evening, taken: _evening);
    expect(find.byKey(const ValueKey('space-conflict')), findsOneWidget);
  });

  testWidgets('a room that is taken only now is free in the chosen time', (tester) async {
    await _open(tester, chosen: _evening, taken: (start: _now, end: _now.add(const Duration(hours: 1))));
    expect(find.byKey(const ValueKey('space-conflict')), findsNothing);
    expect(find.byKey(const ValueKey('space-reserve')), findsOneWidget);
  });

  testWidgets('a time that is still to come offers the booking and no check-in', (tester) async {
    await _open(tester, chosen: _evening);
    expect(find.byKey(const ValueKey('space-reserve')), findsOneWidget);
    expect(find.byKey(const ValueKey('space-checkin')), findsNothing);
  });

  testWidgets('a check-in during the chosen time books that time', (tester) async {
    final chosen = (start: _now.subtract(const Duration(minutes: 30)), end: _now.add(const Duration(hours: 1)));
    final reservations = await _open(tester, chosen: chosen);
    await tester.tap(find.byKey(const ValueKey('space-checkin')));
    await tester.pumpAndSettle();
    final made = reservations.reservations.single;
    expect((made.startsAt, made.endsAt), (chosen.start, chosen.end));
    expect(made.status, ReservationStatus.checkedIn);
  });

  testWidgets('the booking of a room is confirmed with the room, the day, the hours and the price', (tester) async {
    await _open(tester, chosen: _evening, priceCents: 4000);
    final price = find.textContaining('demi-journée');
    expect(price, findsOneWidget);
    expect(tester.widget<Text>(price).data, allOf(contains('€'), isNot(contains('EUR'))));
    await tester.tap(find.byKey(const ValueKey('space-reserve')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('booking-confirm')));
    await tester.tap(find.byKey(const ValueKey('booking-confirm')));
    await tester.pumpAndSettle();
    final said = tester
        .widgetList<Text>(find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)))
        .map((text) => text.data)
        .join();
    expect(said, allOf(contains('Ground floor'), contains('15'), contains('17:45–19:45'), contains('€')));
  });

  testWidgets('a chosen time that is over gives way to the time from now on', (tester) async {
    await _open(
      tester,
      chosen: (start: _now.subtract(const Duration(hours: 3)), end: _now.subtract(const Duration(hours: 1))),
    );
    expect(find.textContaining('08:30'), findsOneWidget);
    expect(find.byKey(const ValueKey('space-checkin')), findsOneWidget);
  });

  for (final width in const [360.0, 1440.0]) {
    testWidgets('the sheet fits a page of ${width.toInt()} px with text twice as large', (tester) async {
      await _open(tester, chosen: _evening, taken: _evening, size: Size(width, 900), textScale: 2);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('17:45'), findsOneWidget);
    });
  }
}
