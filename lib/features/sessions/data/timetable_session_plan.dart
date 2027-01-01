// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's week made from a timetable kept in memory (the Demo's, and the tests'): the sessions
// its entries make, walked as the server makes them (occurrencesOf, as session_generate in 1074), so the planner, the
// timetable's preview and the classes agree on one week; a date moved, restaffed or cancelled is drawn as it was changed, and a
// class that had begun when its entry changed as it was given.
import 'package:timezone/timezone.dart' as tz;

import '../domain/session_change_set.dart';
import '../domain/session_date_statement.dart';
import '../domain/session_plan.dart';
import '../domain/session_timetable.dart';
import 'in_memory_begun_classes.dart';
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
    this.standing,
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

  /// The dates of an entry that stay as they were whatever it says by now; null for one no class was made on.
  final Map<DateTime, StandingDate?> Function(String entryId)? standing;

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
      final changed = dateChanges?.call(entry.id) ?? const <DateTime, DateChange>{};
      final standing = this.standing?.call(entry.id) ?? const <DateTime, StandingDate?>{};
      // a week earlier and later too: a date moved into this week from another one
      final walked = entry.retired
          ? const <TimetableOccurrence>[]
          : occurrencesOf(
              entry.draft,
              location: zone,
              from: first.subtract(_week),
              until: last.add(_week),
              // a course ends with its last session, counted from its first day
              courseSize: entry.course?.occurrences,
            );
      final dates = <DateTime, StandingDate>{
        for (final o in walked)
          if (!standing.containsKey(o.recurrenceDate)) o.recurrenceDate: (entry: entry, change: changed[o.recurrenceDate]),
        for (final MapEntry(:key, :value) in standing.entries) key: ?value,
      };
      for (final MapEntry(key: on, value: (entry: given, :change)) in dates.entries) {
        final startsAt = dateStartsAt(given.draft, on, change, zone);
        if (startsAt == null || startsAt.isBefore(from) || !startsAt.isBefore(to)) continue;
        final at = DateStand.of(given.draft, on, change);
        out.add(
          PlannedSession(
            id: '${entry.id}@${on.toIso8601String().substring(0, 10)}',
            serviceId: given.serviceId,
            serviceName: names[given.serviceId] ??= await serviceName(workspaceId, given.serviceId),
            practitionerId: at.practitionerId,
            roomId: at.roomId,
            startsAt: startsAt,
            endsAt: startsAt.add(Duration(minutes: given.durationMinutes)),
            capacity: change?.own?.capacity ?? given.capacity,
            entryId: entry.id,
            recurrenceDate: on,
            leaders: dateLeadersOf(given, change, booked: 0).leaders,
            placesTaken: placesTakenOn?.call(entry.id, on),
            booked: (bookedDates?.call(entry.id) ?? const <DateTime>{}).contains(on) ? 1 : 0,
          ),
        );
      }
    }
    return out..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }
}
