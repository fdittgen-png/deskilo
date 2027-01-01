// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the timetable: a weekly entry (a service given by a practitioner in a room on a weekday at a local time,
// for its duration, with its capacity, from a day and until one) makes the sessions of the coming weeks. The server makes
// them (1074, session_generate) and decides every rule; this file says what an entry is, what a person writes of one, the
// problems the form can see before saving, and the sessions an entry makes -- the same walk as the server's, for the form's
// preview: closure days make none, a course makes as many as its series holds, and a wall time the clock skips or repeats
// takes the offset the entry's policy names.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show JsonReader, clockFromMinutes, isoDay;
import 'package:meta/meta.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/time/wall_instant.dart';
import 'class_stays.dart';
import 'first_class.dart';
import 'session_leaders.dart';
import 'timetable_course.dart';

/// Which offset a wall time the clock skips or repeats takes: the one in force before the change, or after it.
enum DstPolicy {
  earlier('earlier'),
  later('later');

  const DstPolicy(this.wire);
  final String wire;

  static DstPolicy of(String? wire) => wire == later.wire ? later : earlier;
}

/// #3636 -- the session an entry of one date was copied from: its entry and the date it recurred on.
typedef CopiedFrom = ({String entryId, DateTime date});

/// [r]'s copied-from pair (an entry row or a draft's payload).
CopiedFrom? copiedFromOf(JsonReader r) => switch ((r.stringOrNull('copied_from_entry_id'), r.stringOrNull('copied_from_date'))) {
  (final id?, final d?) => (entryId: id, date: DateTime.parse(d)),
  _ => null,
};

/// The wire of [from] in session_entry_save's p_entry.
Map<String, Object?> _copiedFromPayload(CopiedFrom? from) => {
  'copied_from_entry_id': from?.entryId,
  'copied_from_date': switch (from) {
    final f? => isoDay(f.date),
    null => null,
  },
};

/// Whether a session's wall time fell in a clock change.
enum WallNote { gap, fold }

/// One weekly entry of the timetable.
@immutable
class TimetableEntry {
  const TimetableEntry({
    required this.id,
    required this.serviceId,
    required this.practitionerId,
    required this.weekday,
    required this.startMinute,
    required this.durationMinutes,
    required this.capacity,
    required this.validFrom,
    this.roomId,
    this.courseSeriesId,
    this.bufferBeforeMinutes = 0,
    this.bufferAfterMinutes = 0,
    this.validUntil,
    this.dstPolicy = DstPolicy.earlier,
    this.retired = false,
    this.revision = 1,
    this.copiedFrom,
    this.course,
    this.leaders = const [],
  });

  factory TimetableEntry.fromRow(Map<String, Object?> row) {
    final r = JsonReader.of(row, context: 'session_timetable_entries');
    return TimetableEntry(
      id: r.string('id'),
      serviceId: r.string('service_id'),
      practitionerId: r.string('practitioner_id'),
      roomId: r.stringOrNull('room_id'),
      courseSeriesId: r.stringOrNull('course_series_id'),
      weekday: r.integer('weekday'),
      startMinute: _minuteOfClock(r.string('starts_local')),
      durationMinutes: r.integer('duration_minutes'),
      bufferBeforeMinutes: r.intOrNull('buffer_before_minutes') ?? 0,
      bufferAfterMinutes: r.intOrNull('buffer_after_minutes') ?? 0,
      capacity: r.integer('capacity'),
      validFrom: _day(r.string('valid_from')),
      validUntil: switch (r.stringOrNull('valid_until')) {
        final d? => _day(d),
        null => null,
      },
      dstPolicy: DstPolicy.of(r.stringOrNull('dst_policy')),
      retired: r.stringOrNull('retired_at') != null,
      revision: r.intOrNull('revision') ?? 1,
      copiedFrom: copiedFromOf(r),
      course: switch (r.raw('session_course_series')) {
        null => null,
        final course => TimetableCourse.fromRow(course),
      },
    );
  }

  final String id;
  final String serviceId;
  final String practitionerId;

  /// null: an online service.
  final String? roomId;

  /// A course's series: the entry makes as many sessions as the series holds.
  final String? courseSeriesId;

  /// 1 Monday .. 7 Sunday.
  final int weekday;

  /// Minutes after midnight, on the business's clock.
  final int startMinute;
  final int durationMinutes;
  final int bufferBeforeMinutes;
  final int bufferAfterMinutes;
  final int capacity;

  /// Dates only.
  final DateTime validFrom;
  final DateTime? validUntil;
  final DstPolicy dstPolicy;
  final bool retired;

  /// The revision the server holds; a change is sent with the one read.
  final int revision;

  /// The session this entry of one date was copied from (1095); null for an entry written.
  final CopiedFrom? copiedFrom;

  /// The course the entry gives, as it is set up; null for an entry of a class.
  final TimetableCourse? course;

  /// Who leads the entry, the lead first; empty where the entry was read without them.
  final List<SessionLeader> leaders;

  TimetableEntryDraft get draft => TimetableEntryDraft(
    serviceId: serviceId,
    practitionerId: practitionerId,
    roomId: roomId,
    courseSeriesId: courseSeriesId,
    weekday: weekday,
    startMinute: startMinute,
    durationMinutes: durationMinutes,
    bufferBeforeMinutes: bufferBeforeMinutes,
    bufferAfterMinutes: bufferAfterMinutes,
    capacity: capacity,
    validFrom: validFrom,
    validUntil: validUntil,
    dstPolicy: dstPolicy,
    copiedFrom: copiedFrom,
  );
}

/// Where an entry stands in its week: when, for how long, given by whom and in which room; no room for one held online.
typedef TimetableSlot = ({int weekday, int startMinute, int durationMinutes, String practitionerId, String? roomId});

/// What a person writes of an entry.
@immutable
class TimetableEntryDraft {
  const TimetableEntryDraft({
    required this.serviceId,
    required this.practitionerId,
    required this.weekday,
    required this.startMinute,
    required this.durationMinutes,
    required this.capacity,
    required this.validFrom,
    this.roomId,
    this.courseSeriesId,
    this.bufferBeforeMinutes = 0,
    this.bufferAfterMinutes = 0,
    this.validUntil,
    this.dstPolicy = DstPolicy.earlier,
    this.retired = false,
    this.copiedFrom,
    this.course,
    this.leaders,
  });

  final String serviceId;
  final String practitionerId;
  final String? roomId;
  final String? courseSeriesId;
  final int weekday;
  final int startMinute;
  final int durationMinutes;
  final int bufferBeforeMinutes;
  final int bufferAfterMinutes;
  final int capacity;
  final DateTime validFrom;
  final DateTime? validUntil;
  final DstPolicy dstPolicy;
  final bool retired;

  /// A copy names the session it copies; the server keeps it when the entry changes.
  final CopiedFrom? copiedFrom;

  /// What the entry says of its course; null leaves the course as it is, or for a class.
  final TimetableCourse? course;

  /// Who leads the entry, the practitioner first; null names the practitioner alone and keeps the others.
  final List<SessionLeader>? leaders;

  /// The same entry, retired or brought back.
  TimetableEntryDraft retiredAs({required bool retired}) => copyWith(retired: retired);

  /// The same entry at another place of the week, for other people or other dates. [validUntil] comes as a function, since
  /// null is one of its values. The practitioner of a [slot] given without [leaders] takes the place of the lead.
  TimetableEntryDraft copyWith({
    TimetableSlot? slot,
    List<SessionLeader>? leaders,
    int? capacity,
    DateTime? validFrom,
    DateTime? Function()? validUntil,
    bool? retired,
  }) => TimetableEntryDraft(
    serviceId: serviceId,
    practitionerId: slot?.practitionerId ?? practitionerId,
    roomId: slot == null ? roomId : slot.roomId,
    courseSeriesId: courseSeriesId,
    weekday: slot?.weekday ?? weekday,
    startMinute: slot?.startMinute ?? startMinute,
    durationMinutes: slot?.durationMinutes ?? durationMinutes,
    bufferBeforeMinutes: bufferBeforeMinutes,
    bufferAfterMinutes: bufferAfterMinutes,
    capacity: capacity ?? this.capacity,
    validFrom: validFrom ?? this.validFrom,
    validUntil: validUntil == null ? this.validUntil : validUntil(),
    dstPolicy: dstPolicy,
    retired: retired ?? this.retired,
    copiedFrom: copiedFrom,
    course: course,
    leaders: leaders ?? (slot == null ? this.leaders : this.leaders?.ledBy(slot.practitionerId)),
  );

  /// What the server's command reads (session_entry_save's p_entry).
  Map<String, Object?> toPayload() => {
    'service_id': serviceId,
    'practitioner_id': practitionerId,
    if (leaders case final l?) 'leaders': [for (final leader in l) leader.toPayload()],
    'room_id': roomId,
    'course_series_id': courseSeriesId,
    'weekday': weekday,
    'starts_local': clockFromMinutes(startMinute),
    'duration_minutes': durationMinutes,
    'buffer_before_minutes': bufferBeforeMinutes,
    'buffer_after_minutes': bufferAfterMinutes,
    'capacity': capacity,
    'valid_from': isoDay(validFrom),
    'valid_until': switch (validUntil) {
      final d? => isoDay(d),
      null => null,
    },
    'dst_policy': dstPolicy.wire,
    if (course case final c?) 'course': c.toPayload(),
    'retired': retired,
    ..._copiedFromPayload(copiedFrom),
  };
}

/// What the form can see is wrong before it saves; the server keeps every rule.
enum TimetableProblem {
  serviceMissing,
  practitionerMissing,
  roomMissing,
  untilBeforeFrom,
  capacityOutOfRange,
  durationOutOfRange,

  /// #4804 -- more places than the room holds (the server refuses it too, 1179).
  capacityAboveRoom,
}

/// The bounds the server checks (1074).
abstract final class TimetableLimits {
  /// #4803 -- how many weeks ahead the sessions are made (session_timetable_settings.generate_weeks_ahead).
  static const int minWeeksAhead = 1;
  static const int maxWeeksAhead = 52;

  static const int maxCapacity = 1000;
  static const int minDurationMinutes = 5;
  static const int maxDurationMinutes = 1440;
}

/// The problems of [draft]; [roomNeeded] is whether its service is given on site.
Set<TimetableProblem> timetableProblems(
  TimetableEntryDraft draft, {
  required bool roomNeeded,
  int? roomCapacity,
}) => {
  if (draft.serviceId.isEmpty) TimetableProblem.serviceMissing,
  if (draft.practitionerId.isEmpty) TimetableProblem.practitionerMissing,
  if (roomNeeded && (draft.roomId ?? '').isEmpty) TimetableProblem.roomMissing,
  if (draft.validUntil case final until? when until.isBefore(draft.validFrom))
    TimetableProblem.untilBeforeFrom,
  if (draft.capacity < 1 || draft.capacity > TimetableLimits.maxCapacity)
    TimetableProblem.capacityOutOfRange,
  if (draft.durationMinutes < TimetableLimits.minDurationMinutes ||
      draft.durationMinutes > TimetableLimits.maxDurationMinutes)
    TimetableProblem.durationOutOfRange,
  if (roomNeeded && roomCapacity != null && draft.capacity > roomCapacity)
    TimetableProblem.capacityAboveRoom,
};

/// #4804 -- whether a practitioner's weekly [hours] hold a class on [weekday] from [startMinute] for [durationMinutes]:
/// one span covers it whole. A practitioner with no weekly hours holds none.
bool weeklyHoursHold(
  Iterable<({int weekday, int startMinute, int endMinute})> hours, {
  required int weekday,
  required int startMinute,
  required int durationMinutes,
}) => hours.any(
  (h) => h.weekday == weekday && h.startMinute <= startMinute && startMinute + durationMinutes <= h.endMinute,
);

/// One session an entry makes: the date it recurs on and the instants it runs between.
@immutable
class TimetableOccurrence {
  const TimetableOccurrence({
    required this.recurrenceDate,
    required this.startsAt,
    required this.endsAt,
    this.note,
  });

  final DateTime recurrenceDate;
  final DateTime startsAt;
  final DateTime endsAt;
  final WallNote? note;
}

/// The sessions [draft] makes from [from] to [until] (dates) in [location]: none on a day of [closed], at most [courseSize]
/// for a course (counted from its first day), each wall time resolved by the draft's policy.
List<TimetableOccurrence> occurrencesOf(
  TimetableEntryDraft draft, {
  required tz.Location location,
  required DateTime from,
  required DateTime until,
  Set<DateTime> closed = const {},
  int? courseSize,
}) {
  final last = switch (draft.validUntil) {
    final u? when u.isBefore(until) => u,
    _ => until,
  };
  final closedDays = {for (final d in closed) _dateOnly(d)};
  final start = courseSize == null && draft.validFrom.isBefore(from)
      ? _dateOnly(from)
      : _dateOnly(draft.validFrom);
  var day = DateTime(
    start.year,
    start.month,
    start.day + (draft.weekday - start.weekday + 7) % 7,
  );
  var counted = 0;
  final out = <TimetableOccurrence>[];
  while (!day.isAfter(last)) {
    final isClosed = closedDays.contains(day);
    if (!isClosed) counted++;
    if (courseSize != null && counted > courseSize) break;
    if (!isClosed && !day.isBefore(_dateOnly(from))) {
      final (instant, note) = _wallInstant(
        location,
        day,
        draft.startMinute,
        draft.dstPolicy,
      );
      out.add(
        TimetableOccurrence(
          recurrenceDate: day,
          startsAt: instant,
          endsAt: instant.add(Duration(minutes: draft.durationMinutes)),
          note: note,
        ),
      );
    }
    day = DateTime(day.year, day.month, day.day + 7);
  }
  return out;
}

/// [draft] as a new entry begins at [now]: a course whose first hour is over begins a week later, its sessions being
/// counted from the first it gives. Anything else begins as it says.
TimetableEntryDraft beginningAt(TimetableEntryDraft draft, {required tz.Location location, required DateTime now}) {
  if (draft.course == null) return draft;
  final wall = tz.TZDateTime.from(now, location), today = DateTime(wall.year, wall.month, wall.day);
  final over = occurrencesOf(
    draft,
    location: location,
    from: today,
    until: today,
  ).where((o) => !o.startsAt.isAfter(now)).firstOrNull?.recurrenceDate;
  if (over == null) return draft;
  final next = DateTime(over.year, over.month, over.day + DateTime.daysPerWeek);
  final isFirst = DateTime(over.year, over.month, over.day - DateTime.daysPerWeek).isBefore(_dateOnly(draft.validFrom));
  return !isFirst || (draft.validUntil?.isBefore(next) ?? false) ? draft : draft.copyWith(validFrom: next);
}

/// Whether the course [draft], counted from its first day, has its session of the week of [date] already: one of [given],
/// given on another weekday before the course came to this one.
bool courseHasGiven(TimetableEntryDraft draft, DateTime date, Iterable<DateTime> given) {
  int week(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day)
          .difference(DateTime.utc(draft.validFrom.year, draft.validFrom.month, draft.validFrom.day))
          .inDays ~/
      DateTime.daysPerWeek;
  return given.any((day) => day != date && !day.isBefore(_dateOnly(draft.validFrom)) && week(day) == week(date));
}

/// The instant of [minute] past midnight on [day] in [location], by [policy] when the clock skips or repeats it.
(DateTime, WallNote?) _wallInstant(
  tz.Location location,
  DateTime day,
  int minute,
  DstPolicy policy,
) => switch (resolveWallTime(
  location,
  day.year,
  day.month,
  day.day,
  minute ~/ 60,
  minute % 60,
)) {
  WallExact(:final instant) => (instant.toUtc(), null),
  WallGap(:final forward, :final backward) => (
    (policy == DstPolicy.earlier ? forward : backward).toUtc(),
    WallNote.gap,
  ),
  WallFold(:final first, :final second) => (
    (policy == DstPolicy.earlier ? first : second).toUtc(),
    WallNote.fold,
  ),
};

/// `HH:MM[:SS]` as minutes after midnight.
int _minuteOfClock(String clock) {
  final parts = clock.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

DateTime _day(String iso) => _dateOnly(DateTime.parse(iso));

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// What the server answers to a saved entry: its id and revision, and what became of its sessions.
@immutable
class TimetableSaved {
  const TimetableSaved({
    required this.entryId,
    required this.revision,
    this.made = 0,
    this.changed = 0,
    this.cancelled = 0,
    this.affected = 0,
    this.skipped = const [],
    this.staying = const [],
  });

  factory TimetableSaved.fromJson(Map<String, Object?> json) {
    final r = JsonReader.of(json, context: 'session_entry_save');
    final sessions = JsonReader.of(
      r.objectOrEmpty('sessions'),
      context: 'session_entry_save.sessions',
    );
    return TimetableSaved(
      entryId: r.string('entry_id'),
      revision: r.integer('revision'),
      made: sessions.intOrNull('made') ?? 0,
      changed: sessions.intOrNull('changed') ?? 0,
      cancelled: sessions.intOrNull('cancelled') ?? 0,
      affected: sessions.list('affected').length,
      staying: classesStayingIn(sessions),
      // #4690 -- the occurrences the run did not make: their room's place is booked then
      skipped: [
        for (final s in sessions.list('skipped'))
          ?(s is Map<String, Object?> ? DateTime.tryParse(JsonReader.of(s, context: 'skipped').stringOr('date')) : null),
      ],
    );
  }

  final String entryId;
  final int revision;
  final int made;
  final int changed;
  final int cancelled;

  /// Booked sessions the change would have touched, kept as they are.
  final int affected;

  /// #4690 -- the days whose session was not made because a booking holds the room's place then.
  final List<DateTime> skipped;

  /// The classes that stay as they are, having begun or their new hour being over.
  final List<ClassStays> staying;
}

/// The port the timetable's screens use. A refusal is the server's (DKO01, DKO02, DKO05, DKO06, DKN01).
abstract interface class SessionTimetableRepository {
  /// The entries of [workspaceId], retired ones included.
  Future<List<TimetableEntry>> entries(String workspaceId);

  /// A new entry (no [id]) or the change of [id] from the revision read; its sessions are made with it.
  Future<TimetableSaved> saveEntry(
    String workspaceId,
    TimetableEntryDraft draft, {
    String? id,
    int? expectedRevision,
  });

  /// A class with its weekly entries in one write, or nothing of it; the same [requestId] again answers what was made.
  Future<TimetableSaved> saveFirstClass(String workspaceId, FirstClass draft, {required String requestId});

  /// Who leads [entryId], and with [on] that date of it with its places; null from a server that knows the lead only.
  Future<EntryLeaders?> leadersOf(String workspaceId, String entryId, {DateTime? on});

  /// How many weeks ahead the sessions are made.
  Future<int> weeksAhead(String workspaceId);

  /// How many sessions of [entryId] starting from [from] on somebody booked: a change to the entry keeps them as they are.
  Future<int> bookedAhead(String workspaceId, String entryId, DateTime from);

  Future<void> setWeeksAhead(String workspaceId, int weeks);
}
