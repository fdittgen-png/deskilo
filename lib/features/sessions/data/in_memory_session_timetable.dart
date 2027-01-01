// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the timetable kept in memory (the Demo's, and the tests'): entries and their revision, under the
// rules the server applies (1074) that a fake can hold -- a change from an old revision is refused (DKO05), the bounds of
// the table are checked; the sessions it would make are counted with the same walk the form previews. #3636 -- and the
// dates of an entry moved, restaffed or cancelled (session_exception_save), each raising the entry's revision; a date
// somebody booked is kept as it was by a change (1074's affected), and named (1131). A class that has begun stays as it is.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../domain/class_stays.dart';
import '../domain/first_class.dart';
import '../domain/session_change_set.dart';
import '../domain/session_date_statement.dart';
import '../domain/session_leader_refusal.dart';
import '../domain/session_leaders.dart';
import '../domain/session_places.dart';
import '../domain/session_resources.dart' show SessionPractitioner;
import '../domain/session_timetable.dart';
import '../domain/timetable_course.dart';
import 'in_memory_begun_classes.dart';
import 'in_memory_first_class.dart';
import 'in_memory_timetable_clash.dart';
import 'in_memory_timetable_course.dart';
import 'in_memory_timetable_leaders.dart';

/// Who gives a class and in which room.
typedef _Stand = ({String practitionerId, String? roomId});

class InMemorySessionTimetable implements SessionTimetableRepository {
  /// [today] is the business's day the sessions are made from; [location] its zone; [entries] those each business starts
  /// with (the Demo's), by business. [now] is the instant a class is judged by; without it none has begun.
  InMemorySessionTimetable({
    required this.today,
    required this.location,
    Map<String, List<TimetableEntry>> entries = const {},
    this.productWeeksAhead = 8,
    Map<String, Set<DateTime>> booked = const {},
    Map<String, Map<DateTime, DateChange>> dates = const {},
    DateTime Function()? now,
  }) : _entries = {
         for (final e in entries.entries) e.key: [...e.value],
       },
       _begun = InMemoryBegunClasses(location: location, now: now),
       _now = now,
       booked = {for (final e in booked.entries) e.key: {...e.value}} {
    for (final e in dates.entries) {
      _dates[e.key] = {...e.value};
    }
  }

  /// Whether a service is offered as a course; null offers every service as a class.
  Future<bool> Function(String workspaceId, String serviceId)? isCourse;

  /// Told of every course set up or changed with its entry, so that who books it finds it as it is now.
  Future<void> Function(String workspaceId, TimetableEntry entry)? onCourseSaved;

  /// The practitioners of a business, whom its classes may be led by; null asks nothing of them.
  Future<List<SessionPractitioner>> Function(String workspaceId)? practitioners;

  /// The rooms and the teachers of an activity and the rooms of an engagement; null asks nothing of them.
  SessionPlaces? places;

  /// The most people who may lead one class of a business.
  int Function(String workspaceId) maxLeaders = (_) => SettingDefaults.sessionsMaxLeaders;

  /// How many places of a booked date are taken; null counts one.
  int Function(String entryId, DateTime date)? placesBooked;

  /// Makes the class and the practitioner that a first class still lacks; null answers as a server that does not know a class
  /// in one write.
  InMemoryFirstClass? firstClass;

  /// What each request for a first class said, and what it is answered; one that was refused is not kept.
  final Map<String, ({String said, Future<TimetableSaved> saved})> _firstClasses = {};

  final DateTime Function() today;
  final tz.Location Function() location;

  final DateTime Function()? _now;
  final InMemoryBegunClasses _begun;

  /// The dates of [entryId] that stay as they were whatever the entry says by now; null for one no class was made on.
  Map<DateTime, StandingDate?> standingOf(String entryId) => _begun.of(entryId);

  /// Why one date of [entry] cannot become [change], in the server's words; null when it can.
  String? dateRefusal(TimetableEntry entry, DateTime on, DateChange? change, {TimetableEntryDraft? as}) =>
      _begun.dateRefusal(entry, on, now: _dates[entry.id]?[on], change: change, as: as);

  /// The weeks ahead a business that never set them gets.
  final int productWeeksAhead;
  final Map<String, List<TimetableEntry>> _entries;
  final Map<String, int> _weeks = {};

  /// The dates somebody booked, by entry id; a date whose class was cancelled for its people leaves it (#3636).
  final Map<String, Set<DateTime>> booked;

  /// #3636 -- the people of the booked session [sessionId] (as [bookedOf] names it: `<entry>@<date>`) let go, the
  /// planner's cancel.
  void letGo(String sessionId) {
    final at = sessionId.lastIndexOf('@');
    if (at < 0) return;
    booked[sessionId.substring(0, at)]?.remove(DateTime.parse(sessionId.substring(at + 1)));
  }

  /// What becomes of a date of an entry, by entry id and recurrence date.
  final Map<String, Map<DateTime, DateChange>> _dates = {};
  int _next = 0;

  PostgrestException _check(String what) => PostgrestException(
    message: 'check: $what',
    code: PgCode.checkViolation,
    details: what,
  );

  @override
  Future<List<TimetableEntry>> entries(String workspaceId) async =>
      [...(_entries[workspaceId] ?? const [])]..sort(
        (a, b) => a.weekday != b.weekday
            ? a.weekday.compareTo(b.weekday)
            : a.startMinute.compareTo(b.startMinute),
      );

  /// The entry [id] as [draft] makes it, in the place of [before]; its series is the one [held] with the same service, or a
  /// new one when it gives a [course].
  static TimetableEntry _entryOf(
    TimetableEntryDraft draft, {
    required String id,
    required TimetableEntry? before,
    required TimetableEntry? held,
    required TimetableCourse? course,
    required List<SessionLeader> leaders,
  }) => TimetableEntry(
    id: id,
    serviceId: draft.serviceId,
    practitionerId: draft.practitionerId,
    roomId: draft.roomId,
    courseSeriesId: draft.courseSeriesId ?? held?.courseSeriesId ?? (course == null ? null : 'course-$id'),
    weekday: draft.weekday,
    startMinute: draft.startMinute,
    durationMinutes: draft.durationMinutes,
    bufferBeforeMinutes: draft.bufferBeforeMinutes,
    bufferAfterMinutes: draft.bufferAfterMinutes,
    capacity: draft.capacity,
    validFrom: draft.validFrom,
    validUntil: draft.validUntil,
    dstPolicy: draft.dstPolicy,
    retired: draft.retired,
    revision: (before?.revision ?? 0) + 1,
    copiedFrom: before == null ? draft.copiedFrom : before.copiedFrom,
    course: course,
    leaders: leaders,
  );

  /// Who leads the entry [draft] makes of [before]: those it names, or the practitioner before the others who were there.
  Future<List<SessionLeader>> _leadersOf(String workspaceId, TimetableEntryDraft draft, TimetableEntry? before) async =>
      judgedLeaders(
        draft.leaders ??
            (before == null ? const <SessionLeader>[] : leadersOfEntry(before)).ledBy(draft.practitionerId),
        practitioners: draft.leaders == null && (before?.leaders.length ?? 0) < 2 ? null : await practitioners?.call(workspaceId),
        serviceId: draft.serviceId,
        max: maxLeaders(workspaceId),
        lead: draft.practitionerId,
      );

  /// Refuses [draft] where its activity or the engagement of who gives it does not allow it; the teachers a class has
  /// already are not asked again.
  void _refuseElsewhere(String workspaceId, TimetableEntryDraft draft, TimetableEntry? before) {
    if (draft.retired) return;
    _refusePlace(
      workspaceId,
      serviceId: draft.serviceId,
      day: draft.validFrom.isAfter(today()) ? draft.validFrom : today(),
      to: (practitionerId: draft.practitionerId, roomId: draft.roomId),
      from: before?.serviceId == draft.serviceId ? _standOf(before!, null) : null,
      leaders: draft.leaders ?? const [],
    );
  }

  /// Refuses what [kept] makes of the date [day] of [entry], where [before] stood; [leaders] are those named for it.
  void _refuseDate(String workspaceId, TimetableEntry entry, DateTime day,
      {required DateChange? kept, required DateChange? before, required List<SessionLeader>? leaders}) {
    if (kept == null || kept is DateCancelled) return;
    _refusePlace(
      workspaceId,
      serviceId: entry.serviceId,
      day: kept is DateMoved ? kept.date : day,
      to: _standOf(entry, kept),
      from: _standOf(entry, before),
      leaders: leaders ?? const [],
    );
  }

  /// Who gives a date of [entry] and where, with the [change] it has.
  static _Stand _standOf(TimetableEntry entry, DateChange? change) => switch (change) {
    DateMoved(:final practitionerId, :final roomId) => (
      practitionerId: practitionerId ?? entry.practitionerId,
      roomId: roomId ?? entry.roomId,
    ),
    _ => (practitionerId: entry.practitionerId, roomId: entry.roomId),
  };

  /// Refuses a class of [serviceId] given as [to] says from [day] on: a teacher beside the lead first, then who gives it
  /// and the room. What stands as [from] says already is not asked again.
  void _refusePlace(
    String workspaceId, {
    required String serviceId,
    required DateTime day,
    required _Stand to,
    required _Stand? from,
    required List<SessionLeader> leaders,
  }) {
    final places = this.places;
    if (places == null) return;
    String? refusal(String practitionerId, String? roomId) =>
        places.refusal(workspaceId, serviceId: serviceId, practitionerId: practitionerId, roomId: roomId, day: day);
    for (final helper in leaders.where((l) => l.teaches && l.practitionerId != to.practitionerId)) {
      if (refusal(helper.practitionerId, null) != null) {
        throw leaderRefused(const SessionLeaderRefusal(SessionLeaderRefusalReason.activity));
      }
    }
    if (to == from) return;
    if (refusal(to.practitionerId, to.roomId) case final detail?) {
      throw PostgrestException(message: 'not given there', code: DkCode.dko02, details: detail, hint: isoDay(day));
    }
  }

  @override
  Future<EntryLeaders?> leadersOf(String workspaceId, String entryId, {DateTime? on}) async {
    final entry = (_entries[workspaceId] ?? const <TimetableEntry>[]).where((e) => e.id == entryId).firstOrNull;
    if (entry == null) {
      throw const PostgrestException(message: 'no such timetable entry', code: DkCode.dko01, details: 'entry_unknown');
    }
    return EntryLeaders(
      leaders: leadersOfEntry(entry),
      capacity: entry.capacity,
      maxLeaders: maxLeaders(workspaceId),
      date: on == null ? null : dateLeadersOf(entry, _dates[entryId]?[on], booked: placesTaken(entryId, on)),
    );
  }

  /// How many places of [date] are taken.
  int placesTaken(String entryId, DateTime date) =>
      (booked[entryId] ?? const <DateTime>{}).contains(date) ? placesBooked?.call(entryId, date) ?? 1 : 0;

  @override
  Future<TimetableSaved> saveFirstClass(String workspaceId, FirstClass draft, {required String requestId}) async {
    final maker = firstClass;
    if (maker == null) {
      throw const PostgrestException(message: 'session_first_class_v1', code: PgCode.pgrstFunctionNotFound);
    }
    await maker.judge(draft);
    final said = jsonEncode(draft.toPayload());
    if (_firstClasses[requestId] case final known?) {
      if (known.said == said) return known.saved;
      throw const PostgrestException(message: 'the request was another one', code: DkCode.dkg07);
    }
    // kept before it is done, so that the same request sent twice at once makes one class
    final saving = _writeFirstClass(maker, workspaceId, draft);
    _firstClasses[requestId] = (said: said, saved: saving);
    try {
      return await saving;
    } on Object {
      _firstClasses.remove(requestId);
      rethrow;
    }
  }

  /// The class, its teachers and an entry for each of its days, or nothing of them.
  Future<TimetableSaved> _writeFirstClass(InMemoryFirstClass maker, String workspaceId, FirstClass draft) async {
    final before = [...?_entries[workspaceId]];
    final parts = await maker.make(workspaceId, draft);
    final saved = <TimetableSaved>[];
    try {
      final day = today(), from = tz.TZDateTime(location(), day.year, day.month, day.day);
      final until = from.add(Duration(days: DateTime.daysPerWeek * await weeksAhead(workspaceId) + 1));
      for (final weekday in draft.weekdays.toList()..sort()) {
        final one = await saveEntry(workspaceId, draft.entry.onDay(weekday, serviceId: parts.serviceId, me: parts.me));
        await refuseTimetableClash(
          this,
          workspaceId,
          one.entryId,
          location: location,
          dateChanges: dateChangesOf,
          window: (from: from, until: until),
        );
        saved.add(one);
      }
    } on Object {
      // a day that is refused leaves nothing of the days before it, nor of the class and its teacher
      _entries[workspaceId] = before;
      parts.undo();
      rethrow;
    }
    return TimetableSaved(
      entryId: saved.first.entryId,
      revision: saved.first.revision,
      made: saved.fold(0, (sum, one) => sum + one.made),
      skipped: [for (final one in saved) ...one.skipped],
      staying: [for (final one in saved) ...one.staying],
    );
  }

  @override
  Future<TimetableSaved> saveEntry(
    String workspaceId,
    TimetableEntryDraft draft, {
    String? id,
    int? expectedRevision,
  }) async {
    if (timetableProblems(draft, roomNeeded: false).isNotEmpty) {
      throw _check('timetable_entry');
    }
    final all = _entries.putIfAbsent(workspaceId, () => []);
    final at = id == null ? -1 : all.indexWhere((e) => e.id == id);
    final before = at >= 0 ? all[at] : null;
    // #3636 -- one session is copied into one date once (1095)
    if (id == null && draft.copiedFrom != null &&
        all.any((e) => !e.retired && e.copiedFrom == draft.copiedFrom && e.validFrom == draft.validFrom)) {
      throw PostgrestException(
        message: 'this session was already copied into that date',
        code: DkCode.dko01,
        details: 'already_copied',
        hint: isoDay(draft.validFrom),
      );
    }
    if (before != null && before.revision != expectedRevision) {
      throw PostgrestException(
        message: 'the entry changed',
        code: DkCode.dko05,
        details: '${before.revision}',
      );
    }
    final held = before != null && before.serviceId == draft.serviceId ? before : null;
    final course = checkedTimetableCourse(
      draft,
      held: held,
      offered: await isCourse?.call(workspaceId, draft.serviceId) ?? false,
      booked: held == null ? 0 : (booked[held.id] ?? const <DateTime>{}).length,
    );
    final entryId = before?.id ?? '$workspaceId-entry-${_next++}';
    final leaders = await _leadersOf(workspaceId, draft, before);
    _refuseElsewhere(workspaceId, draft, before);
    final now = _now?.call();
    final begins = before != null || now == null ? draft : beginningAt(draft, location: location(), now: now);
    final entry = _entryOf(begins, id: entryId, before: before, held: held, course: course, leaders: leaders);
    if (at >= 0) {
      all[at] = entry;
    } else {
      all.add(entry);
    }
    if (course != null) await onCourseSaved?.call(workspaceId, entry);
    final day = today(), until = day.add(Duration(days: 7 * await weeksAhead(workspaceId)));
    final staying = [
      if (begins.validFrom != draft.validFrom) ?_neverBegun(draft, begins.validFrom),
      ..._begun.follow(before, entry, changes: dateChangesOf(entryId), until: until),
    ];
    final made = draft.retired
        ? 0
        : occurrencesOf(
            draft,
            location: location(),
            from: day,
            until: until,
            courseSize: course?.occurrences,
          ).length;
    return TimetableSaved(
      entryId: entry.id,
      revision: entry.revision,
      made: before == null ? made : 0,
      changed: before == null ? 0 : made,
      staying: staying,
    );
  }

  /// The first session the new course [draft] does not get, now that it begins on [from] only.
  ClassStays? _neverBegun(TimetableEntryDraft draft, DateTime from) {
    final on = DateTime(from.year, from.month, from.day - DateTime.daysPerWeek);
    return switch (dateStartsAt(draft, on, null, location())) {
      final startsAt? => (sessionId: null, serviceId: draft.serviceId, startsAt: startsAt, reason: StaysReason.hourOver),
      null => null,
    };
  }

  @override
  Future<int> weeksAhead(String workspaceId) async =>
      _weeks[workspaceId] ?? productWeeksAhead;

  @override
  Future<void> setWeeksAhead(String workspaceId, int weeks) async {
    if (weeks < 1 || weeks > 52) throw _check('generate_weeks_ahead');
    _weeks[workspaceId] = weeks;
  }

  @override
  Future<int> bookedAhead(String workspaceId, String entryId, DateTime from) async =>
      (await bookedOf(workspaceId, entryId)).length;

  /// The booked sessions of [entryId] a change would keep as they are, as the entry stands now, in the order they start:
  /// its booked dates from today or from [from] whose class has not begun, or only [on].
  Future<List<KeptSession>> bookedOf(String workspaceId, String entryId, {DateTime? on, DateTime? from}) async {
    final entry = (_entries[workspaceId] ?? const <TimetableEntry>[]).where((e) => e.id == entryId).firstOrNull;
    if (entry == null) return const [];
    final day = today(), first = from ?? DateTime(day.year, day.month, day.day);
    final dates = [
      for (final d in booked[entryId] ?? const <DateTime>{})
        if (on == null ? !d.isBefore(first) && !_begun.hasBegun(entry, d, _dates[entryId]?[d]) : d == on) d,
    ]..sort();
    return [
      for (final d in dates)
        (
          sessionId: '$entryId@${isoDay(d)}',
          // an instant, as the server answers it
          startsAt: DateTime.fromMillisecondsSinceEpoch(
            tz.TZDateTime(location(), d.year, d.month, d.day, 0, entry.startMinute).millisecondsSinceEpoch,
            isUtc: true,
          ),
          serviceId: entry.serviceId,
        ),
    ];
  }

  /// The dates of [entryId] that changed, by recurrence date.
  Map<DateTime, DateChange> dateChangesOf(String entryId) => {...?_dates[entryId]};

  /// The dates of [entryId] before [from] keep what they are when the entry changes (session_entry_hold): each gets a
  /// change of its own that names all of it, the people who lead it too. [from] itself follows the entry again, but for
  /// places of its own.
  void holdBefore(String workspaceId, String entryId, DateTime from) {
    final entry = _entries[workspaceId]!.firstWhere((e) => e.id == entryId), day = today();
    final dates = _dates.putIfAbsent(entryId, () => {});
    for (final occurrence in occurrencesOf(
      entry.draft,
      location: location(),
      from: DateTime(day.year, day.month, day.day),
      until: DateTime(from.year, from.month, from.day - 1),
    )) {
      final on = occurrence.recurrenceDate, held = dates[on];
      if (held is DateCancelled) continue;
      final at = DateStand.of(entry.draft, on, held);
      dates[on] = DateMoved(
        date: at.day,
        startMinute: at.minute,
        practitionerId: at.practitionerId,
        roomId: at.roomId,
        own: DateOwn(leaders: dateLeadersOf(entry, held, booked: 0).leaders, capacity: held?.own?.capacity),
      );
    }
    final places = dates.remove(from)?.own?.capacity;
    if (places != null) dates[from] = DatePlacesSet(places);
  }

  /// One date of [entryId] changed ([change]) or given back ([change] null), from [expectedRevision]; the entry's
  /// revision rises (session_exception_save).
  Future<int> saveDate(
    String workspaceId,
    String entryId, {
    required int expectedRevision,
    required DateTime recurrenceDate,
    required DateChange? change,
  }) async {
    final all = _entries[workspaceId] ?? const <TimetableEntry>[];
    final at = all.indexWhere((e) => e.id == entryId);
    if (at < 0) {
      throw const PostgrestException(message: 'no such timetable entry', code: DkCode.dko01, details: 'entry_unknown');
    }
    final entry = all[at];
    if (entry.revision != expectedRevision) {
      throw PostgrestException(message: 'the entry changed', code: DkCode.dko05, details: '${entry.revision}');
    }
    if (recurrenceDate.weekday != entry.weekday) {
      throw const PostgrestException(message: 'the entry has no session that day', code: DkCode.dko01, details: 'not_a_recurrence');
    }
    if (dateRefusal(entry, recurrenceDate, change) case final detail?) {
      throw PostgrestException(message: 'the hour is over', code: DkCode.dko01, details: detail);
    }
    final dates = _dates.putIfAbsent(entryId, () => {});
    final kept = change == null ? null : dateChangeKept(change, dates[recurrenceDate]);
    if (change?.own?.leaders case final given?) {
      judgedLeaders(
        given,
        practitioners: await practitioners?.call(workspaceId),
        serviceId: entry.serviceId,
        max: maxLeaders(workspaceId),
      );
    }
    // the places of a date are never fewer than those taken; a date called off has none
    final taken = placesTaken(entryId, recurrenceDate);
    if (kept is! DateCancelled && (kept?.own?.capacity ?? entry.capacity) < taken) {
      throw leaderRefused(SessionLeaderRefusal(SessionLeaderRefusalReason.placesBooked, taken));
    }
    _refuseDate(workspaceId, entry, recurrenceDate,
        kept: kept, before: dates[recurrenceDate], leaders: change?.own?.leaders);
    _begun.release(entryId, recurrenceDate);
    if (kept == null) {
      dates.remove(recurrenceDate);
    } else {
      dates[recurrenceDate] = kept;
    }
    all[at] = _withRevision(entry, entry.revision + 1);
    return entry.revision + 1;
  }
}

TimetableEntry _withRevision(TimetableEntry e, int revision) => TimetableEntry(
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
