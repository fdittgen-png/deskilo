// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Today says "Checked in" for a class only when the person was checked in, "In progress" for one that has begun, and
// offers the check-in of every class it is open for, also beside another booking of the same hour.
import 'package:deskilo/core/data/host_composition.dart';
import 'package:deskilo/features/me/application/personal_commitments.dart';
import 'package:deskilo/features/me/application/personal_overview.dart';
import 'package:deskilo/features/me/domain/personal_commitment.dart';
import 'package:deskilo/features/me/presentation/commitment_words.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/my_reservations_composition.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 5, 13, 9);
const _a = MyReservationsSource(installationId: 'inst-a', workspaceIds: ['ws-studio'], labels: ['Studio']);

/// A class of one hour that begins [minutes] from now.
MySessionItem _class(String id, int minutes, {SessionBookingState state = SessionBookingState.booked, bool checkIn = false, bool appointment = false}) =>
    MySessionItem(
      id: id,
      workspaceId: 'ws-studio',
      workspaceName: 'Studio',
      sessionId: 'session-$id',
      serviceId: 'service-yoga',
      serviceName: 'Yoga Flow',
      practitionerName: 'Dalia Okafor',
      roomName: 'Studio A',
      startsAt: _now.add(Duration(minutes: minutes)),
      endsAt: _now.add(Duration(minutes: minutes + 60)),
      state: state,
      stateWire: state.wire,
      canCheckIn: checkIn,
      appointment: appointment,
    );

/// A desk held from [minutes] from now for two hours.
MyReservationItem _desk(int minutes) => MyReservationItem(
  id: 'desk',
  workspaceId: 'ws-studio',
  workspaceName: 'Studio',
  placeKind: MyReservationPlaceKind.desk,
  placeId: 'desk-1',
  placeLabel: 'Desk 1',
  startsAt: _now.add(Duration(minutes: minutes)),
  endsAt: _now.add(Duration(minutes: minutes + 120)),
  status: ReservationStatus.reserved,
  checkedInAt: null,
  checkedOutAt: null,
);

/// What Next up holds for these bookings.
NextCommitment _next(List<MySessionItem> classes, {List<MyReservationItem> places = const []}) => nextCommitmentOf(
  MyReservationsComposition([
    MyReservationsSlot.firstPage(_a, MyReservationsPage(source: 'inst-a', items: places, next: null, hasMore: false)),
  ]),
  _now,
  sessions: MySessionsComposition([
    HostSlot.firstPage(_a, MySessionsPage(items: classes, next: null, hasMore: false)),
  ]),
);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  for (final appointment in [false, true]) {
    test('${appointment ? 'an appointment' : 'a class'} says where it stands, with and without a check-in', () {
      String at(int minutes, SessionBookingState state) {
        final c = commitmentOfSession(_class('c', minutes, state: state, checkIn: true, appointment: appointment), now: _now)!;
        return '${commitmentStateWords(en, c.state, kind: c.kind)}, ${c.canCheckIn ? 'check-in' : 'none'}, ${c.stands ? 'stands' : 'over'}';
      }

      expect(at(10, SessionBookingState.booked), 'Booked, check-in, stands');
      expect(at(10, SessionBookingState.attended), 'Checked in, none, stands');
      expect(at(0, SessionBookingState.booked), 'In progress, check-in, stands');
      expect(at(-30, SessionBookingState.booked), 'In progress, check-in, stands');
      expect(at(-30, SessionBookingState.attended), 'Checked in, none, stands');
      expect(at(-60, SessionBookingState.booked), 'Completed, check-in, over');
      expect(at(-60, SessionBookingState.attended), 'Completed, none, over');
    });
  }

  test('a place a person is checked in to keeps "Checked in"', () {
    expect(commitmentStateWords(en, CommitmentState.ongoing), 'Checked in');
  });

  test('a class whose check-in is open is offered beside the booking that comes first', () {
    final next = _next([_class('later', 20, checkIn: true), _class('soon', 10, checkIn: true), _class('closed', 15)], places: [_desk(0)]);
    expect(next.commitment?.id, 'desk');
    expect([for (final c in next.alsoOpen) c.id], ['soon', 'later'], reason: 'the soonest first, and only where the check-in is open');
  });

  test('the class that comes first is not offered twice, and one attended or over is not offered', () {
    final next = _next([
      _class('first', 0, checkIn: true),
      _class('been', 5, checkIn: true, state: SessionBookingState.attended),
      _class('over', -60, checkIn: true),
    ]);
    expect(next.commitment?.id, 'first');
    expect(next.alsoOpen, isEmpty);
  });
}
