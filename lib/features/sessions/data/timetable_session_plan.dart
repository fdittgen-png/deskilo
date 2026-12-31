// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's week made from a timetable kept in memory (the Demo's, and the tests'): the sessions
// its entries make, walked as the server makes them (occurrencesOf, as session_generate in 1074), so the planner, the
// timetable's preview and the classes agree on one week; a date moved, restaffed or cancelled is drawn as it was changed.
import 'package:timezone/timezone.dart' as tz;

import '../domain/session_change_set.dart';
import '../domain/session_leaders.dart';
import '../domain/session_plan.dart';
import '../domain/session_timetable.dart';
import 'in_memory_timetable_leaders.dart' show dateLeadersOf;

/// A week: how far a date may be moved into the one drawn.
const _week = Duration(days: DateTime.daysPerWeek);

class TimetableSessionPlan implements SessionPlanReader {
  /// [timetable] holds the entries; [location] is the business's zone; [serviceName] names a service by its id.
  TimetableSessionPlan({
    required this.timetable,
    required this.location,
    required this.serviceName,
    this.dateChanges,
    this.bookedDates,
    this.placesTakenOn,
  });

  final SessionTimetableRepository timetable;
  final tz.Location Function() location;
  final Future<String> Function(String workspaceId, String serviceId) serviceName;

  /// What became of the dates of an entry, by recurrence date (the timetable's exceptions).
  final Map<DateTime, DateChange> Function(String entryId)? dateChanges;

  /// #3636 -- the dates of an entry somebody booked (one person each, in memory).
  final Set<DateTime> Function(String entryId)? bookedDates;

  /// How many places of a date of an entry are taken; null counts one for a booked date.
  final int Function(String entryId, DateTime date)? placesTakenOn;

  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async {
    final zone = location();
    DateTime dateOf(DateTime instant) {
      final wall = tz.TZDateTime.from(instant, zone);
      return DateTime(wall.year, wall.month, wall.day);
    }

    final first = dateOf(from);
    final last = dateOf(to.subtract(const Duration(microseconds: 1)));
    final names = <String, String>{};
    final out = <PlannedSession>[];
    for (final entry in await timetable.entries(workspaceId)) {
      if (entry.retired) continue;
      final name = names[entry.serviceId] ??= await serviceName(workspaceId, entry.serviceId);
      final changed = dateChanges?.call(entry.id) ?? const <DateTime, DateChange>{};
      // a week earlier and later too: a date moved into this week from another one
      final walked = occurrencesOf(
        entry.draft,
        location: zone,
        from: first.subtract(_week),
        until: last.add(_week),
        // a course ends with its last session, counted from its first day
        courseSize: entry.course?.occurrences,
      );
      for (final o in walked) {
        var startsAt = o.startsAt;
        var practitionerId = entry.practitionerId;
        var roomId = entry.roomId;
        final change = changed[o.recurrenceDate];
        switch (change) {
          case DateCancelled():
            continue;
          case DateMoved(:final date, :final startMinute, practitionerId: final p, roomId: final r):
            startsAt = tz.TZDateTime(
              zone,
              date.year,
              date.month,
              date.day,
              startMinute ~/ Duration.minutesPerHour,
              startMinute % Duration.minutesPerHour,
            ).toUtc();
            practitionerId = p ?? practitionerId;
            roomId = r ?? roomId;
          case DateRestaffed(practitionerId: final p, roomId: final r):
            practitionerId = p ?? practitionerId;
            roomId = r ?? roomId;
          case DatePlacesSet() || null:
            break;
        }
        if (startsAt.isBefore(from) || !startsAt.isBefore(to)) continue;
        out.add(
          PlannedSession(
            id: '${entry.id}@${o.recurrenceDate.toIso8601String().substring(0, 10)}',
            serviceId: entry.serviceId,
            serviceName: name,
            practitionerId: change?.own?.leaders?.leadId ?? practitionerId,
            roomId: roomId,
            startsAt: startsAt,
            endsAt: startsAt.add(Duration(minutes: entry.durationMinutes)),
            capacity: change?.own?.capacity ?? entry.capacity,
            entryId: entry.id,
            recurrenceDate: o.recurrenceDate,
            leaders: dateLeadersOf(entry, change, booked: 0).leaders,
            placesTaken: placesTakenOn?.call(entry.id, o.recurrenceDate),
            booked: (bookedDates?.call(entry.id) ?? const <DateTime>{}).contains(o.recurrenceDate) ? 1 : 0,
          ),
        );
      }
    }
    return out..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }
}
