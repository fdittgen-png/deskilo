// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timetable as a week that stands for every week: which of its entries belong there, and which of them need the same
// teacher or the same room at the same hour.
import 'package:meta/meta.dart';

import 'class_plan.dart' show firstDateOf;
import 'session_resources.dart';
import 'session_timetable.dart';
import 'timetable_course.dart';

/// The entries of a timetable with those they name.
@immutable
class Timetable {
  const Timetable({
    required this.entries,
    required this.services,
    required this.practitioners,
    required this.rooms,
    this.onlineServices = const {},
  });

  /// Retired ones and classes of a single date included.
  final List<TimetableEntry> entries;

  /// The name of each service by its id.
  final Map<String, String> services;

  /// The services given online: a class of one of them needs no room, any other without one still waits for it.
  final Set<String> onlineServices;
  final List<SessionPractitioner> practitioners;
  final List<SessionRoom> rooms;

  String service(String id) => services[id] ?? '';

  SessionPractitioner? teacher(String id) => practitioners.where((known) => known.id == id).firstOrNull;

  SessionRoom? room(String? id) => rooms.where((known) => known.id == id).firstOrNull;
}

extension WeeklyClass on TimetableEntry {
  /// Whether it is given in more than one week. A class of a single date stands in the calendar alone.
  bool get isWeekly {
    final first = firstDateOf(draft), last = lastDay();
    return first != null && (last == null || !last.isBefore(_weekAfter(first)));
  }

  /// The last day it may be given on, null without an end; a course ends with its last session, which the [closed] days put
  /// off.
  DateTime? lastDay({Set<DateTime> closed = const {}}) => _lastDay(draft, course, closed);

  /// Whether nothing of it is to come on [today] and after.
  bool isOverOn(DateTime today, {Set<DateTime> closed = const {}}) =>
      retired || (lastDay(closed: closed)?.isBefore(today) ?? false);
}

DateTime _weekAfter(DateTime day) => DateTime(day.year, day.month, day.day + DateTime.daysPerWeek);

DateTime? _lastDay(TimetableEntryDraft entry, TimetableCourse? course, Set<DateTime> closed) {
  final until = entry.validUntil;
  var day = firstDateOf(entry);
  if (course == null || day == null) return until;
  for (var given = closed.contains(day) ? 0 : 1; given < course.occurrences;) {
    day = _weekAfter(day!);
    if (!closed.contains(day)) given++;
  }
  return until != null && until.isBefore(day!) ? until : day;
}

/// The class of [entries] that stands in the way of [draft] from [today] on: in a week both are given, at the same hour, by
/// the same teacher or in the same room. [id] is the class that [draft] changes, [closed] the days the business is closed.
TimetableEntry? entryInTheWay(
  TimetableEntryDraft draft,
  List<TimetableEntry> entries, {
  required String id,
  required DateTime today,
  Set<DateTime> closed = const {},
}) {
  final course = draft.course ?? entries.where((entry) => entry.id == id).firstOrNull?.course;
  final last = _lastDay(draft, course, closed);
  bool endsBefore(DateTime? last, DateTime day) => last?.isBefore(day) ?? false;
  if (endsBefore(last, today)) return null;
  for (final entry in entries) {
    if (entry.id == id || entry.weekday != draft.weekday || entry.isOverOn(today, closed: closed)) continue;
    final sameRoom = draft.roomId != null && entry.roomId == draft.roomId;
    if (!sameRoom && entry.practitionerId != draft.practitionerId) continue;
    final sameWeeks = !endsBefore(last, entry.validFrom) && !endsBefore(entry.lastDay(closed: closed), draft.validFrom);
    if (sameWeeks && _sameHours(draft, entry.draft)) return entry;
  }
  return null;
}

/// With the time each needs before and after.
bool _sameHours(TimetableEntryDraft a, TimetableEntryDraft b) {
  int begins(TimetableEntryDraft entry) => entry.startMinute - entry.bufferBeforeMinutes;
  int ends(TimetableEntryDraft entry) => entry.startMinute + entry.durationMinutes + entry.bufferAfterMinutes;
  return begins(a) < ends(b) && begins(b) < ends(a);
}
