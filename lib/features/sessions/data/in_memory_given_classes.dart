// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dates on which the timetable in memory leaves a class as it was although its entry says something else by now, as
// the server does: the class has begun, or its new hour is over. The sessions of the timetable are read from its entries,
// so what such a date was is kept here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/codes/dk_code.dart';
import '../domain/class_begun.dart';
import '../domain/session_change_set.dart';
import '../domain/session_date_statement.dart';
import '../domain/session_leaders.dart';
import '../domain/session_timetable.dart';
import 'in_memory_timetable_leaders.dart' show dateLeadersOf;

/// A class as it was given on one date: its entry then, and what the date had of its own.
typedef GivenDate = ({TimetableEntry entry, DateChange? change});

/// The dates left as they were, by entry and recurrence date; null for one on which no class was made.
class GivenClasses {
  GivenClasses({required this.now, required this.location});

  /// The instant it is, and the zone of the business.
  final DateTime Function() now;
  final tz.Location Function() location;

  final _left = <String, Map<DateTime, GivenDate?>>{};

  /// What the last change of an entry left as it was, or did not make.
  List<BegunClass> last = const [];

  /// The dates of [entryId] that do not follow it.
  Map<DateTime, GivenDate?> of(String entryId) => {...?_left[entryId]};

  /// Every date as it is kept now; calling what this answers puts them back.
  void Function() memory() {
    final held = {for (final e in _left.entries) e.key: {...e.value}};
    return () => _left
      ..clear()
      ..addAll(held);
  }

  DateTime get _today {
    final wall = tz.TZDateTime.from(now(), location());
    return DateTime(wall.year, wall.month, wall.day);
  }

  /// When the date [on] of [entry] begins with [change].
  DateTime startOf(TimetableEntryDraft entry, DateTime on, DateChange? change) {
    final at = DateStand.of(entry, on, change);
    const hour = Duration.minutesPerHour;
    final start = tz.TZDateTime(location(), at.day.year, at.day.month, at.day.day, at.minute ~/ hour, at.minute % hour);
    return DateTime.fromMillisecondsSinceEpoch(start.millisecondsSinceEpoch, isUtc: true);
  }

  bool _isOver(GivenDate given, DateTime on) => hasBegun(startOf(given.entry.draft, on, given.change), now());

  /// The class of [entry] on [on] by its timetable and [changes]; null where none is given.
  GivenDate? _planned(TimetableEntry entry, DateTime on, Map<DateTime, DateChange> changes) {
    final gives = !entry.retired &&
        changes[on] is! DateCancelled &&
        occurrencesOf(
          entry.draft,
          location: location(),
          from: on,
          until: on,
          courseSize: entry.course?.occurrences,
        ).isNotEmpty;
    return gives ? (entry: entry, change: changes[on]) : null;
  }

  GivenDate? _stands(TimetableEntry entry, DateTime on, Map<DateTime, DateChange> changes) {
    final left = _left[entry.id];
    return left != null && left.containsKey(on) ? left[on] : _planned(entry, on, changes);
  }

  /// When the class of [entry] on [on] starts, as it stands.
  DateTime startsAt(TimetableEntry entry, DateTime on, Map<DateTime, DateChange> changes) =>
      switch (_stands(entry, on, changes)) {
        (entry: final given, :final change) => startOf(given.draft, on, change),
        null => startOf(entry.draft, on, null),
      };

  /// Whether the class of [entry] on [on] stays when [after] takes its place: it has begun, or its new hour is over.
  bool stays(TimetableEntry entry, TimetableEntryDraft after, DateTime on, Map<DateTime, DateChange> changes) =>
      hasBegun(startsAt(entry, on, changes), now()) ||
      !after.retired && after.weekday == on.weekday && hasBegun(startOf(after, on, changes[on]), now());

  /// [after] takes the place of [before] (null for a new entry): the dates that stay as they were are kept, and told in
  /// [last] where the timetable says something else now.
  void follow(TimetableEntry? before, TimetableEntry after, Map<DateTime, DateChange> changes) {
    final today = _today, left = _left.putIfAbsent(after.id, () => {}), told = <BegunClass>[];
    for (final on in {today, ...changes.keys, ...left.keys}) {
      if (on.isBefore(today)) continue;
      final was = before == null ? null : _stands(before, on, changes), will = _planned(after, on, changes);
      final begun = was != null && _isOver(was, on);
      if (!begun && (will == null || !_isOver(will, on))) {
        left.remove(on);
        continue;
      }
      left[on] = was;
      if (was == null ? before != null : will != null && _isSame(was, will, on)) continue;
      final (entry: given, :change) = was ?? will!;
      told.add((
        sessionId: was == null ? null : '${after.id}@${isoDay(on)}',
        serviceId: given.serviceId,
        startsAt: startOf(given.draft, on, change),
        reason: begun ? BegunReason.hasBegun : BegunReason.hourOver,
      ));
    }
    last = told..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  /// Whether two classes of the date [on] are the same in time, place, people and places.
  static bool _isSame(GivenDate a, GivenDate b, DateTime on) {
    (DateTime, int, String, String?, String, int, int, int, int) said(GivenDate given) {
      final (:entry, :change) = given;
      final at = DateStand.of(entry.draft, on, change);
      return (
        at.day,
        at.minute,
        at.practitionerId,
        at.roomId,
        entry.serviceId,
        entry.durationMinutes,
        change?.own?.capacity ?? entry.capacity,
        entry.bufferBeforeMinutes,
        entry.bufferAfterMinutes,
      );
    }

    return said(a) == said(b) &&
        sameLeaders(
          dateLeadersOf(a.entry, a.change, booked: 0).leaders,
          dateLeadersOf(b.entry, b.change, booked: 0).leaders,
        );
  }

  /// The class of [entry] on a date that has begun keeps what the date has of its own, before [changes] lose it.
  void hold(TimetableEntry entry, Map<DateTime, DateChange> changes) {
    final today = _today, left = _left.putIfAbsent(entry.id, () => {});
    for (final on in {today, ...changes.keys}) {
      if (on.isBefore(today) || left.containsKey(on)) continue;
      if (_planned(entry, on, changes) case final given? when _isOver(given, on)) left[on] = given;
    }
  }

  /// Refuses the date [on] of [entry] changed to [change], or given back, once its class has begun or where its new hour is
  /// over. A date called off is judged by neither, and goes.
  void judgeDate(TimetableEntry entry, DateTime on, DateChange? change, Map<DateTime, DateChange> changes) {
    if (change is! DateCancelled) {
      final left = _left[entry.id], none = left != null && left.containsKey(on) && left[on] == null;
      if (!none && hasBegun(startsAt(entry, on, changes), now())) {
        throw const PostgrestException(message: 'the class has begun', code: DkCode.dko01, details: 'class_begun');
      }
      if (hasBegun(startOf(entry.draft, on, change), now())) {
        throw const PostgrestException(message: 'that hour is over', code: DkCode.dko01, details: 'hour_over');
      }
    }
  }

  /// The date [on] of [entryId] follows the timetable again.
  void release(String entryId, DateTime on) => _left[entryId]?.remove(on);
}

/// [e] at [revision].
TimetableEntry withRevision(TimetableEntry e, int revision) => TimetableEntry(
  id: e.id,
  serviceId: e.serviceId,
  practitionerId: e.practitionerId,
  roomId: e.roomId,
  courseSeriesId: e.courseSeriesId,
  weekday: e.weekday,
  startMinute: e.startMinute,
  durationMinutes: e.durationMinutes,
  bufferBeforeMinutes: e.bufferBeforeMinutes,
  bufferAfterMinutes: e.bufferAfterMinutes,
  capacity: e.capacity,
  validFrom: e.validFrom,
  validUntil: e.validUntil,
  dstPolicy: e.dstPolicy,
  retired: e.retired,
  revision: revision,
  copiedFrom: e.copiedFrom,
  course: e.course,
  leaders: e.leaders,
);
