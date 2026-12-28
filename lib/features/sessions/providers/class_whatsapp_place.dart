// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place on the page of a class for its WhatsApp groups. The groups belong to the members; the app puts them here.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/routes.dart';
import '../domain/session_booking.dart';
import '../domain/session_timetable.dart';

/// What a WhatsApp group is told of a class: the class and its course, [when] in the time of the business, the room when it has one,
/// the page of the class, and whether it no longer takes place. Who takes part, and how many, is no part of it.
typedef ClassForWhatsapp = ({String serviceId, String? courseId, String when, String roomId, String roomName, String page, bool gone});

/// What the app puts there, the groups of a class and the way to send word of it; nothing where no app gives it.
final classWhatsappPlaceProvider = Provider<Widget Function(ClassForWhatsapp of)>((ref) => (_) => const SizedBox.shrink(), name: 'classWhatsappPlaceProvider');

/// The class [session], which stands at [when]; [gone] once it is no longer among the classes.
ClassForWhatsapp sessionForWhatsapp(BookableSession session, {required String when, required bool gone}) => (
  serviceId: session.serviceId,
  courseId: session.courseSeriesId,
  when: when,
  roomId: '',
  roomName: session.roomName,
  page: Uri(path: Routes.sessionBooking, queryParameters: {'session': session.id}).toString(),
  gone: gone,
);

/// The weekly class [entry], which is next at [when].
ClassForWhatsapp entryForWhatsapp(TimetableEntry entry, {required String when, required bool gone}) => (
  serviceId: entry.serviceId,
  courseId: entry.courseSeriesId,
  when: when,
  roomId: entry.roomId ?? '',
  roomName: '',
  page: Routes.sessionBooking,
  gone: gone,
);

/// The first day from [today] on which [entry] is given; the last one it was given on when there is none any more.
DateTime nextDayOf(TimetableEntry entry, DateTime today) {
  DateTime day(DateTime of, [int later = 0]) => DateTime.utc(of.year, of.month, of.day + later);
  final first = day(entry.validFrom), now = day(today), from = first.isAfter(now) ? first : now;
  final next = day(from, (entry.weekday - from.weekday) % 7);
  final until = entry.validUntil;
  if (until == null || !next.isAfter(day(until))) return next;
  return day(until, -((until.weekday - entry.weekday) % 7));
}
