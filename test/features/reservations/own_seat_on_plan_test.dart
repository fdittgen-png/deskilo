// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with their own seat on the plan: a cancellation is asked about with the seat and the day, and is
// confirmed; arriving and leaving are said; a seat that was left early is free from that moment, on the plan and in the
// form.
import 'package:deskilo/features/plan/presentation/widgets/plan_canvas.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/domain/seat_state_logic.dart';
import 'package:deskilo/features/reservations/presentation/widgets/cancel_question.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/plan_screen.dart' show pumpPlan, seatCenter;
import '../../helpers/test_clock.dart';

/// A booking of the person on the seat of the plan, two hours around now.
Reservation _mine({ReservationStatus status = ReservationStatus.reserved, DateTime? left, String? series}) => Reservation(
  id: 'res-1',
  workspaceId: 'ws-1',
  seatId: 'seat-4',
  memberId: 'member-1',
  startsAt: kTestNow.subtract(const Duration(hours: 1)),
  endsAt: kTestNow.add(const Duration(hours: 1)),
  status: status,
  checkedOutAt: left,
  seriesId: series,
);

final _question = find.descendant(
  of: find.byType(CancelScopeQuestion),
  matching: find.byKey(const ValueKey('reservation-cancel-question')),
);

/// Opens the sheet of the seat on the plan.
Future<void> _tapSeat(WidgetTester tester) async {
  await tester.tapAt(seatCenter(tester));
  await tester.pumpAndSettle();
}

/// Taps the row of the sheet with [icon].
Future<void> _tapRow(WidgetTester tester, IconData icon) async {
  await tester.tap(find.byIcon(icon));
  await tester.pumpAndSettle();
}

PlanCanvas _plan(WidgetTester tester) => tester.widget<PlanCanvas>(find.byType(PlanCanvas).first);

void main() {
  testWidgets('a cancellation asks with the seat and the day, and is confirmed', (tester) async {
    final env = await pumpPlan(tester, seedReservations: (repo) => repo.reservations.add(_mine()));
    ReservationStatus status() => env.reservations.reservations.singleWhere((r) => r.id == 'res-1').status;
    await _tapSeat(tester);
    await _tapRow(tester, Icons.cancel_outlined);
    expect(_question, findsOneWidget);
    final asked = tester.widget<Text>(_question).data!;
    expect(asked, allOf(contains('${kTestNow.day}'), contains('–'), contains(_plan(tester).plan.seats.first.name)));
    expect(status(), ReservationStatus.reserved);

    Navigator.of(tester.element(_question)).pop();
    await tester.pumpAndSettle();
    expect(status(), ReservationStatus.reserved, reason: 'whoever closes the question cancels nothing');

    await _tapSeat(tester);
    await _tapRow(tester, Icons.cancel_outlined);
    await _tapRow(tester, Icons.event_busy_outlined);
    expect(status(), ReservationStatus.cancelled);
    expect(find.text('Reservation cancelled.'), findsOneWidget);
  });

  testWidgets('a repeated booking offers the dates after it too', (tester) async {
    await pumpPlan(tester, seedReservations: (repo) => repo.reservations.add(_mine(series: 'series-1')));
    await _tapSeat(tester);
    await _tapRow(tester, Icons.cancel_outlined);
    expect(find.byKey(const ValueKey('reservation-detail-sheet-calendar-cancel-following')), findsOneWidget);
  });

  testWidgets('arriving and leaving are said, and the seat of a present person is marked', (tester) async {
    await pumpPlan(tester, seedReservations: (repo) => repo.reservations.add(_mine()));
    expect(_plan(tester).presentSeatIds, isEmpty);
    await _tapSeat(tester);
    await _tapRow(tester, Icons.login);
    expect(
      find.descendant(of: find.byType(SnackBar), matching: find.textContaining('Checked in')),
      findsOneWidget,
    );
    expect(_plan(tester).presentSeatIds, {'seat-4'});

    await _tapSeat(tester);
    await _tapRow(tester, Icons.logout);
    expect(find.textContaining('free again'), findsOneWidget);
    expect(_plan(tester).presentSeatIds, isEmpty);
    expect(_plan(tester).seatStates['seat-4'], SeatState.free);
  });

  testWidgets('a seat left early is free on the plan, and a tap on it books it', (tester) async {
    final left = kTestNow.subtract(const Duration(minutes: 5));
    await pumpPlan(
      tester,
      seedReservations: (repo) => repo.reservations.add(_mine(status: ReservationStatus.completed, left: left)),
    );
    expect(_plan(tester).seatStates['seat-4'], SeatState.free);
    expect(_plan(tester).seatLabels['seat-4'] ?? '', isEmpty);
    await _tapSeat(tester);
    expect(find.byKey(const ValueKey('booking-confirm')), findsOneWidget);
    expect(find.byKey(const ValueKey('booking-overlap')), findsNothing);
  });

  test('a completed stay stays a past presence in a window that is over', () {
    final left = kTestNow.subtract(const Duration(minutes: 30));
    final stay = _mine(status: ReservationStatus.completed, left: left);
    bool held(DateTime from, DateTime to) => withoutStaysLeft([stay], from: from, to: to, now: kTestNow).isNotEmpty;
    expect(held(kTestNow.subtract(const Duration(hours: 1)), kTestNow.add(const Duration(hours: 1))), isFalse);
    expect(held(kTestNow.subtract(const Duration(hours: 1)), kTestNow.subtract(const Duration(minutes: 10))), isTrue);
  });
}
