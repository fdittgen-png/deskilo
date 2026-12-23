// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever runs the desk cancels, moves and changes the time of somebody's booking from the calendar, the member's page and
// the plan, on a phone, a tablet and a desk window: the same booking keeps its id, and the reader is back where the
// booking was opened.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/demo/data/calendar_repository.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/plan/domain/half_day_windows.dart';
import 'package:deskilo/features/plan/presentation/widgets/plan_canvas.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/desk_calendar.dart' show goTo;

/// Half past six on the day of the booking: its morning is still to come.
DateTime get _clock => WorkspaceTime.at(2026, 5, 13, 6, 30);
final _day = DateTime(2026, 5, 13);

const _widths = [390.0, 768.0, 1440.0];

/// Where a booking is opened.
enum _From { calendar, member, plan }

Finder _key(String key) => find.byKey(ValueKey(key));

/// The app at [width] with Ana's booking of this morning, read by an administrator, or by a member when [desk] is false.
/// The booking [waits] for a decision, or is one of the [afternoon].
Future<FakeReservationRepository> _pump(
  WidgetTester tester,
  double width, {
  bool desk = true,
  bool waits = false,
  bool afternoon = false,
}) async {
  WorkspaceTime.install('Europe/Berlin');
  addTearDown(WorkspaceTime.reset);
  tester.view.physicalSize = Size(width, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final booked = afternoon ? HalfDayWindows.afternoon(_day) : HalfDayWindows.morning(_day);
  final reservations = FakeReservationRepository()
    ..now = (() => _clock)
    ..reservations.add(
      Reservation(
        id: 'res-ana',
        workspaceId: 'ws-1',
        seatId: 'seat-4',
        memberId: 'member-2',
        startsAt: booked.start,
        endsAt: booked.end,
        status: ReservationStatus.reserved,
      ),
    );
  final plan = FakeFloorPlanRepository()..seedSmallPlan();
  plan.seats.add(plan.seats.single.copyWith(id: 'seat-free', name: 'A2', x: 10));
  final workspace = FakeWorkspaceRepository.withWorkspace()
    ..otherMembers.add(
      const Member(
        id: 'member-2',
        workspaceId: 'ws-1',
        userId: 'user-2',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
      ),
    )
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana Lima'}
    ..bookingGranularities['ws-1'] = BookingGranularity.halfDay
    ..openWeekdays['ws-1'] = const [1, 2, 3, 4, 5, 6, 7];
  if (!desk) workspace.myMember = workspace.myMember.copyWith(isAdmin: false, isOwner: false);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        clock: FixedClock(_clock),
        floorPlan: plan,
        reservations: reservations,
        workspace: workspace,
        events: FakeEventRepository()
          ..events.addAll([
            if (waits)
              WorkspaceEvent(
                id: 'event-ana',
                workspaceId: 'ws-1',
                type: EventType.reservation,
                action: EventAction.created,
                actorMemberId: 'member-1',
                subjectMemberId: 'member-2',
                reservationId: 'res-ana',
                payload: const {},
                status: EventStatus.pending,
                createdAt: _clock,
              ),
          ]),
        calendar: FakeCalendarRepository()
          ..items.add(
            CalendarItem(
              kind: CalendarKind.reservation,
              id: 'ana',
              at: booked.start,
              memberId: 'member-2',
              title: 'A1',
              status: 'reserved',
              link: const ReservationLink('res-ana'),
            ),
          ),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return reservations;
}

/// The centre of the seat that starts at column [x] of the plan [canvas], whatever its scale.
Offset _seat(WidgetTester tester, String canvas, int x) {
  final topLeft = tester.getTopLeft(_key(canvas));
  final scale =
      (tester.getTopRight(_key(canvas)).dx - topLeft.dx) / (PlanCanvasMetrics.cells * PlanCanvasMetrics.cellSize);
  return topLeft + Offset((x + 3) * PlanCanvasMetrics.cellSize, 4 * PlanCanvasMetrics.cellSize) * scale;
}

/// Opens Ana's booking [from] the surface a reader has at this width.
Future<void> _open(WidgetTester tester, _From from, double width) async {
  switch (from) {
    case _From.calendar when width >= 1200:
      await goTo(tester, '/calendar?view=week&day=2026-05-13&res=res-ana');
    case _From.calendar:
      await goTo(tester, '/calendar');
      await tester.tap(_key('calendar-item-ana'));
    case _From.member:
      await goTo(tester, '/members/member-2');
      await tester.ensureVisible(_key('member-page-now-line'));
      await tester.tap(_key('member-page-now-line'));
    case _From.plan:
      await goTo(tester, '/reserve?view=plan');
      await tester.tap(_key('reserve-am-chip'));
      await tester.pumpAndSettle();
      await tester.tapAt(_seat(tester, 'reserve-plan-canvas', 2));
  }
  await tester.pumpAndSettle();
}

/// Taps the act [name] of the booking, in its sheet or in the pane beside the desk calendar.
Future<void> _act(WidgetTester tester, String name) async {
  final inPane = _key('desk-pane-$name').evaluate().isNotEmpty;
  final act = _key(inPane ? 'desk-pane-$name' : 'reservation-$name');
  await tester.ensureVisible(act);
  expect(tester.getSize(act).height, greaterThanOrEqualTo(48));
  await tester.tap(act);
  await tester.pumpAndSettle();
}

void main() {
  for (final from in _From.values) {
    for (final width in _widths) {
      final at = '${from.name}, ${width.toInt()} px';

      testWidgets('the desk cancels from the $at', (tester) async {
        final bookings = await _pump(tester, width);
        await _open(tester, from, width);
        expect(find.textContaining('Ana Lima'), findsWidgets);
        await _act(tester, 'cancel');
        expect(
          find.text('Cancel Ana Lima, Wed, May 13, 08:00–12:00, A1?'),
          findsOneWidget,
        );
        await tester.tap(_key('reservation-detail-sheet-plan-cancel-reservation-button'));
        await tester.pumpAndSettle();

        expect(bookings.reservations.single.status, ReservationStatus.cancelled);
        expect(_key('reservation-cancel'), findsNothing, reason: 'back where it was opened');
        expect(tester.takeException(), isNull);
      });

      testWidgets('the desk moves from the $at', (tester) async {
        final bookings = await _pump(tester, width);
        await _open(tester, from, width);
        await _act(tester, 'change-place');
        await tester.tapAt(_seat(tester, 'reservation-move-plan-canvas', 10));
        await tester.pumpAndSettle();

        final moved = bookings.reservations.single;
        expect((moved.id, moved.seatId, moved.memberId), ('res-ana', 'seat-free', 'member-2'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('the desk gives new times from the $at', (tester) async {
        final bookings = await _pump(tester, width);
        await _open(tester, from, width);
        await _act(tester, 'edit');
        await tester.tap(_key('edit-window-pm'));
        await tester.pumpAndSettle();

        final changed = bookings.reservations.single;
        final afternoon = HalfDayWindows.afternoon(_day);
        expect((changed.id, changed.memberId), ('res-ana', 'member-2'));
        expect((changed.startsAt.toUtc(), changed.endsAt.toUtc()), (afternoon.start.toUtc(), afternoon.end.toUtc()));
        expect(_key('edit-repeat-none'), findsNothing, reason: 'a repeat is its own member\'s to ask for');
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final from in [_From.calendar, _From.member]) {
    testWidgets('a booking that waits says so in the ${from.name}, keeps its place and times, and can be cancelled', (
      tester,
    ) async {
      final bookings = await _pump(tester, 390, waits: true);
      await goTo(tester, from == _From.calendar ? '/calendar' : '/members/member-2');
      final row = _key(from == _From.calendar ? 'calendar-item-ana' : 'member-page-now-line');
      expect(find.descendant(of: row, matching: find.textContaining('Waiting for a decision')), findsOneWidget);

      await _open(tester, from, 390);
      expect(_key('reservation-held'), findsOneWidget);
      expect(_key('reservation-edit'), findsNothing);
      expect(_key('reservation-change-place'), findsNothing);
      await _act(tester, 'cancel');
      await tester.tap(_key('reservation-detail-sheet-plan-cancel-reservation-button'));
      await tester.pumpAndSettle();
      expect(bookings.reservations.single.status, ReservationStatus.cancelled);
    });
  }

  testWidgets('the sheet of a free half names the next booking, which opens its own', (tester) async {
    await _pump(tester, 390, afternoon: true);
    await _open(tester, _From.plan, 390);
    final next = _key('booking-sheet-next-booking');
    await tester.ensureVisible(next);
    expect(find.descendant(of: next, matching: find.textContaining(': Ana Lima')), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();

    expect(next, findsNothing);
    expect(find.descendant(of: _key('reservation-holder'), matching: find.textContaining('Ana Lima')), findsOneWidget);
    expect(_key('reservation-cancel'), findsOneWidget);
  });

  testWidgets('a member who does not run the desk is offered nothing on the booking of another', (tester) async {
    await _pump(tester, 390, desk: false);
    await _open(tester, _From.calendar, 390);
    for (final act in ['cancel', 'change-place', 'edit']) {
      expect(_key('reservation-$act'), findsNothing);
    }
  });
}
