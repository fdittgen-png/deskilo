// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in reservation_detail_sheet_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/widgets.dart' show Axis, Scrollable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

import '../board_finders.dart';
import '../fake_accessory_repository.dart';
import '../fake_calendar_repository.dart';
import '../fake_event_repository.dart';
import '../fake_floor_plan_repository.dart';
import '../fake_reservation_repository.dart';
import '../in_memory_default_level_store.dart';
import '../mock_providers.dart';

/// A 2-hour reservation of member-1 starting at [start] — on the seeded
/// seat ('seat-4' = A1) or, when [officeId] is set instead, on the office.
Reservation reservationAt(DateTime start, {String? seatId, String? officeId}) {
  return Reservation(
    id: 'res-1',
    workspaceId: 'ws-1',
    seatId: seatId,
    officeId: officeId,
    memberId: 'member-1',
    startsAt: start,
    endsAt: start.add(const Duration(hours: 2)),
    status: ReservationStatus.reserved,
  );
}

final _owner = FakeWorkspaceRepository.withWorkspace().myMember;

/// Opens [booking] from the calendar on screen, whose day it goes to first.
Future<void> openFromCalendar(WidgetTester tester, Reservation booking) async {
  tester
      .widget<ScheduleBoard<Object?>>(find.byWidgetPredicate((widget) => widget is ScheduleBoard))
      .controller
      .goTo(Day.fromDate(booking.startsAt));
  await tester.pumpAndSettle();
  final entry = boardItem('${CalendarKind.reservation.wire}-${booking.id}');
  // an hour out of sight is not drawn: the hours are scrolled until it is
  final hours = find.descendant(
    of: find.byWidgetPredicate((widget) => widget is ScheduleBoard),
    matching: find.byWidgetPredicate((widget) => widget is Scrollable && widget.axis == Axis.vertical),
  );
  await tester.scrollUntilVisible(entry, 120, scrollable: hours.first);
  await tester.pumpAndSettle();
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

/// Pumps the app with the small seeded plan (level-1 'Ground floor',
/// office-2 'Main room', desk-3 'Window desk', seat-4 'A1') and switches
/// to the Calendar tab.

Future<InMemoryDefaultLevelStore> pumpCalendarApp(
  WidgetTester tester, {
  required List<Reservation> seed,
  FakeAccessoryRepository? accessories,
  FakeEventRepository? events,
  bool twoLevels = false,
  String? storedLevelId,
  // #4814 -- false: the booking's own member does not decide requests (no manageReservations)
  bool decides = true,
}) async {
  final plans = FakeFloorPlanRepository()..seedSmallPlan();
  if (twoLevels) {
    plans.levels.add(
      const Level(
        id: 'level-upper',
        workspaceId: 'ws-1',
        name: 'First floor',
        sortOrder: 1,
      ),
    );
  }
  final store = InMemoryDefaultLevelStore();
  if (storedLevelId != null) store.values['ws-1'] = storedLevelId;
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace()
          ..myMember = decides ? _owner : _owner.copyWith(isAdmin: false, isOwner: false),
        // the calendar's rows are the server's, which knows the same bookings
        calendar: FakeCalendarRepository()
          ..items.addAll([
            for (final booking in seed)
              CalendarItem(
                kind: CalendarKind.reservation,
                id: booking.id,
                at: booking.startsAt,
                until: booking.endsAt,
                memberId: booking.memberId,
                title: booking.spaceLabel ?? '',
                status: booking.status.name,
                link: ReservationLink(booking.id),
              ),
          ]),
        floorPlan: plans,
        reservations: FakeReservationRepository()..reservations.addAll(seed),
        accessories: accessories ?? FakeAccessoryRepository(),
        events: events,
        defaultLevel: store,
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Calendar'));
  await tester.pumpAndSettle();
  return store;
}
