// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- "Add to my calendar" for a booked class: the same calendar file a place booking writes
// (reservation_calendar_file.dart, one definition of the format): one event, its instants in UTC, the class as its title
// and the business as its place, nothing about the person. Only a class the person is booked into has one: a waiting
// place, a place offered, a cancelled booking or a state this app does not know never becomes a calendar entry.
// Pure Dart.
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../reservations/domain/reservation_calendar_file.dart';
import 'class_feed.dart';
import 'session_booking.dart';

/// A calendar file ready to be handed out.
typedef ClassCalendarFile = ({String fileName, String text});

/// The file of [row] stamped at [now], or null when the person is not booked into it.
ClassCalendarFile? classCalendarFile(ClassListing row, {required DateTime now}) {
  final booking = row.booking;
  if (row.state != SessionBookingState.booked || booking == null) return null;
  // the business and the booking, digested: a reimport lands on the same event, and the file names neither
  final uid = '${sha256.convert(utf8.encode('deskilo-class␟${row.workspace}␟$booking'))}@deskilo.app';
  final snapshot = CalendarSnapshot(
    uid: uid,
    stampUtc: now.toUtc(),
    startUtc: row.start.toUtc(),
    endUtc: row.end.toUtc(),
    summary: row.service,
    location: row.name?.trim() ?? '',
    status: CalendarEventStatus.confirmed,
  );
  final day = formatCalendarInstant(snapshot.startUtc).substring(0, 8);
  return (fileName: 'deskilo-$day-${uid.substring(0, 8)}.ics', text: serializeCalendarFile(snapshot));
}
