// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Deleting a PAST or CHECKED-IN reservation is a REQUEST (#492): the
// member never deletes directly — the button says so, the dialog says
// who decides (and what the question is: forgotten check-in vs unused),
// and the pending event lands on the events spine for an owner/admin.

import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_event_repository.dart';
import '../../helpers/screens/reservation_detail_sheet.dart' show pumpCalendarApp, reservationAt;
import '../../helpers/test_clock.dart';

void main() {
  setUpAll(() => WorkspaceTime.install('Europe/Berlin'));
  tearDownAll(WorkspaceTime.reset);

  Reservation pastReservation({ReservationStatus? status}) {
    final now = kTestNow;
    // Yesterday 09:00 — safely past.
    return reservationAt(
      WorkspaceTime.at(now.year, now.month, now.day - 1, 9),
      seatId: 'seat-4',
    ).copyWith(status: status ?? ReservationStatus.reserved);
  }

  Future<void> openSheet(WidgetTester tester, DateTime start) async {
    // Select yesterday in the month grid, then open the reservation.
    await tester.tap(find.text('${start.day}'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('09:00'));
    await tester.pumpAndSettle();
  }

  testWidgets('#4814 an owner, who decides such requests, cancels a started booking of their own directly',
      (tester) async {
    final reservation = pastReservation();
    await pumpCalendarApp(tester, seed: [reservation]);
    await openSheet(tester, reservation.startsAt);
    expect(find.byKey(const ValueKey('reservation-delete-request')), findsNothing,
        reason: 'a request to themself would reach nobody');
    expect(find.byKey(const ValueKey('reservation-edit')), findsNothing, reason: 'a started booking is not edited');
    final cancel = find.byKey(const ValueKey('reservation-cancel'));
    await tester.ensureVisible(cancel);
    expect(cancel, findsOneWidget);
  });

  testWidgets(
      'a PAST un-checked-in reservation offers "Request cancellation" — '
      'never a direct cancel — and files the pending event with the '
      'reason (#492)', (tester) async {
    final reservation = pastReservation();
    await pumpCalendarApp(tester, decides: false, seed: [reservation]);
    await openSheet(tester, reservation.startsAt);

    // The direct actions are gone; the REQUEST wording is there.
    expect(find.byKey(const ValueKey('reservation-cancel')), findsNothing);
    expect(find.byKey(const ValueKey('reservation-edit')), findsNothing);
    final requestButton =
        find.byKey(const ValueKey('reservation-delete-request'));
    await tester.ensureVisible(requestButton);
    expect(requestButton, findsOneWidget);
    expect(find.text('Request cancellation'), findsOneWidget);

    await tester.tap(requestButton);
    await tester.pumpAndSettle();
    // The dialog explains the decision an owner/admin will make.
    expect(find.textContaining('forgotten'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('reservation-delete-reason')),
      'Could not come that day',
    );
    await tester
        .tap(find.byKey(const ValueKey('reservation-delete-submit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('Cancellation requested'), findsOneWidget);
  });

  testWidgets(
      'a CHECKED-IN reservation gets the request path too (#492)',
      (tester) async {
    final reservation =
        pastReservation(status: ReservationStatus.checkedIn);
    await pumpCalendarApp(tester, decides: false, seed: [reservation]);
    await openSheet(tester, reservation.startsAt);

    expect(find.byKey(const ValueKey('reservation-cancel')), findsNothing);
    expect(find.byKey(const ValueKey('reservation-delete-request')),
        findsOneWidget);
  });

  testWidgets(
      'a FUTURE reserved booking keeps the direct cancel — no request '
      'wording (#492)', (tester) async {
    final now = kTestNow;
    final reservation = reservationAt(
      WorkspaceTime.at(now.year, now.month, now.day, 23),
      seatId: 'seat-4',
    );
    await pumpCalendarApp(tester, decides: false, seed: [reservation]);
    await tester.tap(find.textContaining('23:00'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reservation-cancel')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('reservation-delete-request')),
        findsNothing);
  });

  test('the deletion event needs ANOTHER person to decide (#492)', () {
    final event = WorkspaceEvent(
      id: 'e1',
      workspaceId: 'ws-1',
      type: EventType.reservationDelete,
      action: EventAction.submitted,
      actorMemberId: 'member-1',
      subjectMemberId: 'member-1',
      payload: const {'reservation_id': 'res-1'},
      status: EventStatus.pending,
      createdAt: kTestNow,
    );
    expect(event.needsAdminDecider, isTrue);
  });

  testWidgets(
      'RE-REQUESTING supersedes (#562): the second demand expires the '
      'pending event and files a fresh one — no error', (tester) async {
    final reservation = pastReservation();
    final events = FakeEventRepository();
    await pumpCalendarApp(tester, decides: false, seed: [reservation], events: events);

    Future<void> request(String reason) async {
      await openSheet(tester, reservation.startsAt);
      final requestButton =
          find.byKey(const ValueKey('reservation-delete-request'));
      await tester.ensureVisible(requestButton);
      await tester.tap(requestButton);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('reservation-delete-reason')),
        reason,
      );
      await tester
          .tap(find.byKey(const ValueKey('reservation-delete-submit')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cancellation requested'), findsOneWidget);
      // The sheet popped on submit; let the snack expire so it never
      // occludes the next round's request button.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    await request('first try');
    await request('second try — nobody reacted');

    final deleteEvents = events.events
        .where((e) => e.type == EventType.reservationDelete)
        .toList();
    expect(deleteEvents, hasLength(2));
    expect(
        deleteEvents.where((e) => e.status == EventStatus.pending).single
            .payload['reason'],
        'second try — nobody reacted');
    expect(deleteEvents.where((e) => e.status == EventStatus.expired),
        hasLength(1));
  });

  testWidgets('#4814 an upcoming booking says its place is changed by booking anew; a past one does not',
      (tester) async {
    const note = ValueKey('reservation-place-change-note');
    const sentence = 'The place of a booking can\'t be changed. To use another place, book it, then cancel this booking.';
    final past = pastReservation();
    final now = kTestNow;
    final upcoming = reservationAt(WorkspaceTime.at(now.year, now.month, now.day + 1, 9), seatId: 'seat-4')
        .copyWith(id: 'res-2');
    await pumpCalendarApp(tester, seed: [past, upcoming]);

    await openSheet(tester, upcoming.startsAt);
    expect(find.byKey(const ValueKey('reservation-edit')), findsOneWidget);
    expect(find.byKey(note), findsOneWidget);
    expect(find.text(sentence), findsOneWidget);
    expect(find.textContaining('Rebook'), findsNothing, reason: 'no cancel + rebook button');
    Navigator.of(tester.element(find.byKey(note))).pop();
    await tester.pumpAndSettle();

    await openSheet(tester, past.startsAt);
    expect(find.byKey(const ValueKey('reservation-cancel')), findsOneWidget, reason: 'the owner still cancels it');
    expect(find.byKey(const ValueKey('reservation-edit')), findsNothing);
    expect(find.byKey(note), findsNothing, reason: 'a past booking cannot be changed at all');
    expect(find.text(sentence), findsNothing);
  });
}
