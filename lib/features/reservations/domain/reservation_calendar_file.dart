// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1643 -- one owned reservation as an event of a calendar file.
//
// The file never carries an amount, an attendee, an address, a member's name, a note, a link or a request to answer:
// there is nobody to invite, and a file travels. Its status says what the booking is: a cancelled one is never a live
// one. Its instants are the reservation's own, so a clock change in the reader's calendar moves nothing.
//
// Pure Dart: the CLI and the tests import it without Flutter.
import 'package:schedule_board_core/schedule_board_core.dart';

import '../../../core/calendar/calendar_uid.dart';
import 'reservation.dart';

/// What the booking [reservationId] is called in every calendar file. [installation] keeps the same id on two servers apart
/// in a calendar that imported both.
String reservationUid(String installation, String reservationId) => calendarUid('$installation␟$reservationId');

/// The event of [reservation] on [installation]: [spaceName] is the resolved name of what was booked (or the audit's when
/// it is gone), [workspaceName] the venue.
ICalEvent calendarEventOf(
  Reservation reservation, {
  required String installation,
  required String spaceName,
  required String workspaceName,
}) {
  final resource = spaceName.trim();
  return ICalEvent(
    uid: reservationUid(installation, reservation.id),
    start: reservation.startsAt,
    end: reservation.endsAt,
    title: resource.isEmpty ? workspaceName.trim() : resource,
    place: workspaceName.trim(),
    status: switch (reservation.status) {
      ReservationStatus.reserved || ReservationStatus.checkedIn || ReservationStatus.completed => ICalStatus.confirmed,
      ReservationStatus.cancelled || ReservationStatus.released => ICalStatus.cancelled,
    },
  );
}
