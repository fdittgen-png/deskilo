// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a change of a timetable kept in memory leaves as they are, as the server does (session_generate): one that has
// begun keeps its hour, its room and its people, one to come does not go to an hour that is over, and none is made for one.
// The timetable holds no sessions, so a date that stays is kept beside its entry as it stood.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:timezone/timezone.dart' as tz;

import '../domain/class_stays.dart';
import '../domain/session_change_set.dart';
import '../domain/session_date_statement.dart';
import '../domain/session_leaders.dart';
import '../domain/session_timetable.dart';
import 'in_memory_timetable_leaders.dart' show dateLeadersOf;

/// A date as its class stands: the entry it is given by, and what it has of its own.
typedef StandingDate = ({TimetableEntry entry, DateChange? change});

/// When the date [on] of [entry] begins with [change]; null for one called off.
DateTime? dateStartsAt(TimetableEntryDraft entry, DateTime on, DateChange? change, tz.Location location) => switch (change) {
  DateCancelled() => null,
  DateMoved(:final date, :final startMinute) =>
    tz.TZDateTime(location, date.year, date.month, date.day, 0, startMinute).toUtc(),
  DateRestaffed() || DatePlacesSet() || null => occurrencesOf(
    entry.copyWith(validFrom: on, validUntil: () => on),
    location: location,
    from: on,
    until: on,
  ).firstOrNull?.startsAt,
};

class InMemoryBegunClasses {
  InMemoryBegunClasses({required this._location, required this._now});

  final tz.Location Function() _location;

  /// The instant it is; null where no class ever begins.
  final DateTime Function()? _now;

  /// The dates that are not what their entry says, by entry and recurrence date; null for a date none was made on.
  final Map<String, Map<DateTime, StandingDate?>> _standing = {};

  Map<DateTime, StandingDate?> of(String entryId) => {...?_standing[entryId]};

  /// The date [on] of [entryId] follows its entry again.
  void release(String entryId, DateTime on) => _standing[entryId]?.remove(on);

  bool _isOver(DateTime? startsAt) => switch (_now) {
    final now? when startsAt != null => !startsAt.isAfter(now()),
    _ => false,
  };

  DateTime? _startOf(DateTime on, StandingDate? date) =>
      date == null ? null : dateStartsAt(date.entry.draft, on, date.change, _location());

  /// Whether the class of [on] has begun, [entry] and [change] saying what no kept date does.
  bool hasBegun(TimetableEntry entry, DateTime on, DateChange? change) =>
      _isOver(_startOf(on, of(entry.id).containsKey(on) ? of(entry.id)[on] : (entry: entry, change: change)));

  /// Why one date of [entry] cannot become [change]: its class has begun, or the hour it would be given at is over, [as]
  /// being the entry an earlier change of the same draft leaves. Calling a date off is judged by neither.
  String? dateRefusal(TimetableEntry entry, DateTime on, {required DateChange? now, required DateChange? change, TimetableEntryDraft? as}) =>
      switch (change) {
        DateCancelled() => null,
        _ when hasBegun(entry, on, now) => 'class_begun',
        _ => _isOver(dateStartsAt(as ?? entry.draft, on, change, _location())) ? 'hour_over' : null,
      };

  /// Keeps what a change of [before] into [after] leaves as it is, and names it; [before] is null for a new entry. [changes]
  /// are the dates with something of their own, [until] the last day sessions are made for.
  List<ClassStays> follow(
    TimetableEntry? before,
    TimetableEntry after, {
    required Map<DateTime, DateChange> changes,
    required DateTime until,
  }) {
    final now = _now?.call();
    if (now == null) return const [];
    final location = _location(), wall = tz.TZDateTime.from(now, location);
    final today = DateTime(wall.year, wall.month, wall.day);
    Set<DateTime> datesOf(TimetableEntry? entry) => {
      if (entry != null && !entry.retired)
        for (final o in occurrencesOf(
          entry.draft,
          location: location,
          // the days just behind are drawn from the entry too, and stay as they were given
          from: DateTime(today.year, today.month, today.day - DateTime.daysPerWeek),
          until: until,
          courseSize: entry.course?.occurrences,
        ))
          o.recurrenceDate,
    };
    final held = of(after.id), dates = datesOf(before), next = datesOf(after);
    StandingDate? standsOn(DateTime on) => held.containsKey(on)
        ? held[on]
        : (before != null && dates.contains(on) ? (entry: before, change: changes[on]) : null);
    final all = {...dates, ...next, ...held.keys}.toList()..sort();
    final begun = [
      for (final on in all)
        if (_isOver(_startOf(on, standsOn(on)))) on,
    ];
    final standing = _standing[after.id] = {}, staying = <ClassStays>[];
    void name(DateTime on, StandingDate? kept, DateTime startsAt, StaysReason reason) {
      if (on.isBefore(today)) return;
      staying.add((
        sessionId: kept == null ? null : '${after.id}@${isoDay(on)}',
        serviceId: (kept?.entry ?? after).serviceId,
        startsAt: startsAt,
        reason: reason,
      ));
    }

    for (final on in all) {
      final stands = standsOn(on), startsAt = _startOf(on, stands);
      final then = next.contains(on) && !(after.course != null && courseHasGiven(after.draft, on, begun))
          ? (entry: after, change: changes[on])
          : null;
      final thenAt = _startOf(on, then);
      if (startsAt != null && _isOver(startsAt)) {
        standing[on] = stands;
        if (then == null || _differs(on, stands!, then)) name(on, stands, startsAt, StaysReason.hasBegun);
      } else if (then == null) {
        // the course had its session of that week on another day
        if (next.contains(on)) standing[on] = null;
      } else if (thenAt != null && _isOver(thenAt)) {
        standing[on] = startsAt == null ? null : stands;
        if (startsAt != null) {
          name(on, stands, startsAt, StaysReason.hourOver);
        } else if (before == null) {
          name(on, null, thenAt, StaysReason.hourOver);
        }
      }
    }
    return staying;
  }

  static bool _differs(DateTime on, StandingDate a, StandingDate b) {
    final x = dateLeadersOf(a.entry, a.change, booked: 0), y = dateLeadersOf(b.entry, b.change, booked: 0);
    return DateStand.of(a.entry.draft, on, a.change) != DateStand.of(b.entry.draft, on, b.change) ||
        a.entry.serviceId != b.entry.serviceId ||
        a.entry.durationMinutes != b.entry.durationMinutes ||
        x.capacity != y.capacity ||
        !sameLeaders(x.leaders, y.leaders);
  }
}
