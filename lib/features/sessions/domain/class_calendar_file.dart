// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- "Add to my calendar" for a booked class: the same calendar file a place booking writes
// (reservation_calendar_file.dart, one writer): one event, its instants in UTC, the class as its title
// and the business as its place, nothing about the person. Only a class the person is booked into has one: a waiting
// place, a place offered, a cancelled booking or a state this app does not know never becomes a calendar entry.
// Pure Dart.
import 'package:schedule_board_core/schedule_board_core.dart';

import '../../../core/calendar/calendar_uid.dart';
import 'class_feed.dart';
import 'session_booking.dart';

/// What the class [booking] of [workspace] is called in every calendar file: by the booking of whoever holds a place in it,
/// else by the class.
String classUid(String workspace, String booking) => calendarUid('deskilo-class␟$workspace␟$booking');

/// A calendar file ready to be handed out.
typedef ClassCalendarFile = ({String fileName, String text});

/// The file of [row] stamped at [now], or null when the person is not booked into it.
ClassCalendarFile? classCalendarFile(ClassListing row, {required DateTime now}) {
  final booking = row.booking;
  if (row.state != SessionBookingState.booked || booking == null) return null;
  final uid = classUid(row.workspace, booking);
  final event = ICalEvent(uid: uid, start: row.start, end: row.end, title: row.service, place: row.name?.trim() ?? '');
  return (
    fileName: calendarFileName(row.start, uid),
    text: writeICalendar([event], productId: calendarProductId, stamp: now),
  );
}
