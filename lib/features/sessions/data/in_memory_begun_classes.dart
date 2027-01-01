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
  final DateTime? Function() _now;

  /// The dates that are not what their entry says, by entry and recurrence date; null for a date none was made on.
  final Map<String, Map<DateTime, StandingDate?>> _standing = {};

  Map<DateTime, StandingDate?> of(String entryId) => {...?_standing[entryId]};

  /// The date [on] of [entryId] follows its entry again.
  void release(String entryId, DateTime on) => _standing[entryId]?.remove(on);

  bool _isOver(DateTime? startsAt) => switch (_now()) {
    final now? when startsAt != null => !startsAt.isAfter(now),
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
    final now = _now();
    if (now == null) return const [];
    final wall = tz.TZDateTime.from(now, _location());
    final today = DateTime(wall.year, wall.month, wall.day);
    final held = of(after.id), dates = _datesOf(before, today, until), next = _datesOf(after, today, until);
    StandingDate? standsOn(DateTime on) => held.containsKey(on)
        ? held[on]
        : (before != null && dates.contains(on) ? (entry: before, change: changes[on]) : null);
    final all = {...dates, ...next, ...held.keys}.toList()..sort();
    final begun = [
      for (final on in all)
        if (_isOver(_startOf(on, standsOn(on)))) on,
    ];
    final standing = _standing[after.id] = {}, staying = <ClassStays>[];
    for (final on in all) {
      final stands = standsOn(on);
      final then = next.contains(on) && !(after.course != null && courseHasGiven(after.draft, on, begun))
          ? (entry: after, change: changes[on])
          : null;
      final reason = _heldBy(on, stands, then);
      if (reason != null) {
        standing[on] = _startOf(on, stands) == null ? null : stands;
        if (!on.isBefore(today)) staying.addAll([?_named(after, on, stands, then, reason, isNew: before == null)]);
      } else if (then == null && next.contains(on)) {
        // the course had its session of that week on another day
        standing[on] = null;
      }
    }
    return staying;
  }

  /// The dates [entry] is given on up to [until]. The days just behind [today] are drawn from it too, and stay as they were
  /// given.
  Set<DateTime> _datesOf(TimetableEntry? entry, DateTime today, DateTime until) => {
    if (entry != null && !entry.retired)
      for (final o in occurrencesOf(
        entry.draft,
        location: _location(),
        from: DateTime(today.year, today.month, today.day - DateTime.daysPerWeek),
        until: until,
        courseSize: entry.course?.occurrences,
      ))
        o.recurrenceDate,
  };

  /// Why the class of [on] does not follow from [stands] to [then]; null where it does.
  StaysReason? _heldBy(DateTime on, StandingDate? stands, StandingDate? then) {
    if (_isOver(_startOf(on, stands))) return StaysReason.hasBegun;
    return _isOver(_startOf(on, then)) ? StaysReason.hourOver : null;
  }

  /// The class of [on] that stays as it [stands] for [reason]; null where the timetable says nothing else of it, and where
  /// none was made, unless the entry [after] is new.
  ClassStays? _named(TimetableEntry after, DateTime on, StandingDate? stands, StandingDate? then, StaysReason reason,
      {required bool isNew}) {
    final startsAt = _startOf(on, stands);
    if (startsAt == null) {
      final never = isNew ? _startOf(on, then) : null;
      return never == null ? null : (sessionId: null, serviceId: after.serviceId, startsAt: never, reason: reason);
    }
    if (reason == StaysReason.hasBegun && then != null && !_differs(on, stands!, then)) return null;
    return (
      sessionId: '${after.id}@${isoDay(on)}',
      serviceId: stands!.entry.serviceId,
      startsAt: startsAt,
      reason: reason,
    );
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
