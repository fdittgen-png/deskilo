// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes of some days as they will be once the draft is published: what the calendar of classes draws, what a hand is
// judged by, and which changes of the draft are another class for who booked it.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../../core/time/workspace_calendar.dart';
import 'class_stays.dart';
import 'session_change_set.dart';
import 'session_date_statement.dart';
import 'session_leaders.dart';
import 'session_plan.dart';
import 'session_timetable.dart';

/// A class as the board has it, and the position in the draft of the change that made it so; null for one as published.
typedef ClassAhead = ({PlannedSession session, int? position});

/// What reading the draft takes: the timetable, the names of its classes and how many people each room holds, the days
/// read ([from] to [last], dates only), the business's calendar, and the instant it is [now], on its [today].
typedef PlanFacts = ({
  Map<String, TimetableEntry> entries,
  Map<String, String> services,
  Map<String, int> capacities,
  DateTime from,
  DateTime last,
  DateTime today,
  DateTime now,
  WorkspaceCalendar calendar,
});

/// [facts] for the day it is at [now] alone: what a change leaves of the classes of today is asked of that day, whichever
/// days are in sight.
PlanFacts factsOfToday(PlanFacts facts, DateTime now) {
  final today = facts.calendar.dateOf(now);
  return (
    entries: facts.entries,
    services: facts.services,
    capacities: facts.capacities,
    from: today,
    last: today,
    today: today,
    now: now,
    calendar: facts.calendar,
  );
}

/// [sessions] with every one of [changes] where it will stand: a class carried on is there at once, not after Publish.
/// What somebody booked and the draft leaves as it was stays where it is, and so does a class that has begun.
List<ClassAhead> classesAhead(List<PlannedSession> sessions, List<PlanChange> changes, PlanFacts facts) {
  var ahead = _published(sessions);
  for (final (position, change) in changes.indexed) {
    ahead = _with(ahead, change, position, changes.take(position), facts).ahead;
  }
  return ahead;
}

/// The classes each of [changes] leaves as they are because they have begun or their new hour is over, by the position of
/// the change in the draft.
Map<int, List<ClassStays>> classesStaying(List<PlannedSession> sessions, List<PlanChange> changes, PlanFacts facts) {
  final staying = <int, List<ClassStays>>{};
  var ahead = _published(sessions);
  for (final (position, change) in changes.indexed) {
    final next = _with(ahead, change, position, changes.take(position), facts);
    if (next.staying.isNotEmpty) staying[position] = next.staying;
    ahead = next.ahead;
  }
  return staying;
}

/// The positions of those of [changes] that make another class of one somebody booked: called off, at another time, in
/// another room or with another teacher. Other places, or other people beside the teacher, are no other class for them.
Set<int> changesTouchingBooked(List<PlannedSession> sessions, List<PlanChange> changes, PlanFacts facts) {
  final touching = <int>{};
  var ahead = _published(sessions);
  for (final (position, change) in changes.indexed) {
    final earlier = changes.take(position);
    final booked = {
      for (final (:session, position: _) in ahead)
        if (session.booked > 0 && !session.state.isOff) session.id: session,
    };
    final carried = change.withBooked(change.removes ? BookedAnswer.cancel : BookedAnswer.move);
    for (final (:session, position: _) in _with(ahead, carried, position, earlier, facts).ahead) {
      if (booked[session.id] case final before? when _isAnother(before, session)) touching.add(position);
    }
    ahead = _with(ahead, change, position, earlier, facts).ahead;
  }
  return touching;
}

bool _isAnother(PlannedSession before, PlannedSession after) =>
    after.state.isOff ||
    !after.startsAt.isAtSameMomentAs(before.startsAt) ||
    !after.endsAt.isAtSameMomentAs(before.endsAt) ||
    after.roomId != before.roomId ||
    after.practitionerId != before.practitionerId;

List<ClassAhead> _published(List<PlannedSession> sessions) => [
  for (final session in sessions) (session: session, position: null),
];

/// The classes once a change is made, and those it leaves as they are.
typedef _Changed = ({List<ClassAhead> ahead, List<ClassStays> staying});

bool _isOver(DateTime startsAt, PlanFacts facts) => !startsAt.isAfter(facts.now);

ClassStays _staying(PlannedSession session, StaysReason reason) =>
    (sessionId: session.id, serviceId: session.serviceId, startsAt: session.startsAt, reason: reason);

/// [ahead], which the [earlier] changes of the draft made, with [change] at [position] too.
_Changed _with(
  List<ClassAhead> ahead,
  PlanChange change,
  int position,
  Iterable<PlanChange> earlier,
  PlanFacts facts,
) {
  TimetableEntryDraft? before(DateTime on) => classOn(change.entryId, on, earlier, facts.entries);
  return switch (change) {
    DatePlanned() => _withDate(ahead, change, position, before(change.recurrenceDate), facts),
    EntryPlanned() => _withEntry(ahead, change, position, before, facts),
  };
}

/// Whether [ahead] can be changed: it is a date of the timetable's classes [entries], or of one only the draft has. A class
/// made by hand is neither, and of one put on the timetable meanwhile nothing is known until that is read again.
bool isDateOfTimetable(ClassAhead ahead, Map<String, TimetableEntry> entries) {
  final (:session, :position) = ahead;
  return session.recurrenceDate != null &&
      (session.entryId == null ? position != null : entries.containsKey(session.entryId));
}

/// The class [id] as the timetable has it once [changes] are made, on its date [on].
TimetableEntryDraft? classOn(
  String? id,
  DateTime on,
  Iterable<PlanChange> changes,
  Map<String, TimetableEntry> entries,
) =>
    changes
        .whereType<EntryPlanned>()
        .where((change) => id != null && change.entryId == id && !(change.from?.isAfter(on) ?? false))
        .lastOrNull
        ?.entry ??
    entries[id]?.draft;

_Changed _withDate(
  List<ClassAhead> ahead,
  DatePlanned change,
  int position,
  TimetableEntryDraft? usual,
  PlanFacts facts,
) {
  if (usual == null) return (ahead: ahead, staying: const []);
  final on = change.recurrenceDate, at = DateStand.of(usual, on, change.change);
  // calling a date off is judged by no hour; for any other change the class is still to come, now and then
  final over = change.change is! DateCancelled && _isOver(classInstantOf(at, facts.calendar), facts);
  final staying = <ClassStays>[];
  // given back to the timetable, a date has nothing of its own; a change that says nothing of it leaves what it has
  final own = change.change == null ? const DateOwn() : change.change?.own;
  final leaders = own == null ? null : own.leaders ?? _leadersOf(usual, change.entryId, facts);
  final places = own == null ? null : own.capacity ?? usual.capacity;
  bool isIt(PlannedSession session) => session.entryId == change.entryId && session.recurrenceDate == on;
  // other places and other people beside the teacher reach who booked too
  bool stays(PlannedSession session) =>
      _stays(session, change) &&
      dateTouchesPeople(change.change, entry: usual, recurrenceDate: on, now: standOf(session, facts.calendar));
  StaysReason? left(PlannedSession session) => switch (change.change) {
    DateCancelled() => null,
    _ when _isOver(session.startsAt, facts) => StaysReason.hasBegun,
    _ => over ? StaysReason.hourOver : null,
  };
  for (final (:session, position: _) in ahead) {
    if (isIt(session) && left(session) != null) staying.add(_staying(session, left(session)!));
  }
  // a date of another day, moved to an hour that is over
  if (over && !ahead.any((known) => isIt(known.session))) {
    final startsAt = classInstantOf(at, facts.calendar);
    staying.add((sessionId: null, serviceId: usual.serviceId, startsAt: startsAt, reason: StaysReason.hourOver));
  }
  final next = <ClassAhead>[
    for (final known in ahead)
      if (isIt(known.session) && left(known.session) == null && !stays(known.session))
        (
          session: change.change is DateCancelled
              ? _off(known.session)
              : _placed(known.session, at, facts, capacity: places, leaders: leaders),
          position: position,
        )
      else
        known,
    // a date brought into these days from a week that is not read
    if (change.change is DateMoved && !over && !ahead.any((known) => isIt(known.session)))
      (session: _made(change, usual, on, at, position, facts), position: position),
  ];
  return (ahead: next, staying: staying);
}

_Changed _withEntry(
  List<ClassAhead> ahead,
  EntryPlanned change,
  int position,
  TimetableEntryDraft? Function(DateTime on) before,
  PlanFacts facts,
) {
  final id = change.entryId, first = change.from ?? facts.today;
  final after = id == null
      ? beginningAt(change.entry, location: facts.calendar.location, now: facts.now)
      : change.entry;
  // a change that says nothing of the course leaves it as it is
  final course = after.course ?? facts.entries[id]?.course;
  bool isOne(PlannedSession session) =>
      id != null && session.entryId == id && !(session.recurrenceDate?.isBefore(first) ?? true);
  final begun = {
    for (final (:session, position: _) in ahead)
      if (isOne(session) && !session.state.isOff && _isOver(session.startsAt, facts)) session.recurrenceDate!,
  };
  final dates = [
    if (!after.retired)
      for (final on in _datesOf(after, facts, from: first, sessions: course?.occurrences))
        if (course == null || !courseHasGiven(after, on, begun)) on,
  ];
  // what a date had of its own it keeps; the one the change was made on keeps only its places
  PlannedSession placed(PlannedSession session, DateTime on) {
    final usual = before(on), begins = on == change.from;
    final at = DateStand.of(after, on, usual == null || begins ? null : _ownOf(session, usual, on, facts));
    return _placed(
      session,
      at,
      facts,
      length: Duration(minutes: after.durationMinutes),
      capacity: session.capacity == usual?.capacity ? after.capacity : session.capacity,
      leaders: after.leaders,
    );
  }

  final next = <ClassAhead>[], met = <DateTime>{}, staying = <ClassStays>[];
  for (final known in ahead) {
    final session = known.session, on = session.recurrenceDate;
    if (on == null || !isOne(session)) {
      next.add(known);
      continue;
    }
    final then = dates.contains(on) ? placed(session, on) : null;
    if (_isOver(session.startsAt, facts)) {
      if (!session.state.isOff && (then == null || _differs(session, then))) {
        staying.add(_staying(session, StaysReason.hasBegun));
      }
      next.add(known);
      met.add(on);
    } else if (then != null && _isOver(then.startsAt, facts)) {
      if (!session.state.isOff) staying.add(_staying(session, StaysReason.hourOver));
      next.add(known);
      met.add(on);
    } else if (_stays(session, change)) {
      next.add(known);
      met.add(on);
    } else if (then != null) {
      next.add((session: then, position: position));
      met.add(on);
    } else {
      next.add((session: _off(session), position: position));
    }
  }
  for (final on in dates.where((date) => !met.contains(date))) {
    final session = _made(change, after, on, DateStand.of(after, on, null), position, facts);
    if (!_isOver(session.startsAt, facts)) next.add((session: session, position: position));
  }
  if (id == null) staying.addAll(_neverMade(change.entry, facts));
  return (ahead: next, staying: staying);
}

/// The class of today that the new [entry] does not get, its hour being over.
List<ClassStays> _neverMade(TimetableEntryDraft entry, PlanFacts facts) => [
  for (final date in occurrencesOf(
    entry,
    location: facts.calendar.location,
    from: facts.today,
    until: facts.today,
    closed: {for (final closure in facts.calendar.closures) closure.day},
  ))
    if (_isOver(date.startsAt, facts))
      (sessionId: null, serviceId: entry.serviceId, startsAt: date.startsAt, reason: StaysReason.hourOver),
];

/// Whether [after] says anything else of [before] than it is.
bool _differs(PlannedSession before, PlannedSession after) =>
    _isAnother(before, after) ||
    after.capacity != before.capacity ||
    before.leaders.isNotEmpty && !sameLeaders(before.leaders, after.leaders);

/// What somebody booked and the draft does not touch.
bool _stays(PlannedSession session, PlanChange change) => session.booked > 0 && change.booked == BookedAnswer.keep;

/// The dates of [entry] in the days read, from [from] on; a course has so many [sessions], counted from its first.
List<DateTime> _datesOf(TimetableEntryDraft entry, PlanFacts facts, {required DateTime from, int? sessions}) => [
  for (final date in occurrencesOf(
    entry,
    location: facts.calendar.location,
    from: facts.from.isBefore(from) ? from : facts.from,
    until: facts.last,
    closed: {for (final closure in facts.calendar.closures) closure.day},
    courseSize: sessions,
  ))
    date.recurrenceDate,
];

/// What a date has of its own beside its class: another hour, a stand-in, another room.
DateChange? _ownOf(PlannedSession session, TimetableEntryDraft usual, DateTime on, PlanFacts facts) => dateStatement(
  entry: usual,
  recurrenceDate: on,
  now: DateStand.of(usual, on, null),
  asked: standOf(session, facts.calendar),
)?.change;

/// Who leads [entry], as far as it is known here: the timetable is read without the people beside the teacher.
List<SessionLeader> _leadersOf(TimetableEntryDraft entry, String? id, PlanFacts facts) =>
    entry.leaders ?? facts.entries[id]?.leaders ?? const [];

PlannedSession _off(PlannedSession session) => PlannedSession(
  id: session.id,
  serviceId: session.serviceId,
  serviceName: session.serviceName,
  practitionerId: session.practitionerId,
  startsAt: session.startsAt,
  endsAt: session.endsAt,
  capacity: session.capacity,
  roomId: session.roomId,
  state: PlannedSessionState.cancelled,
  revision: session.revision,
  entryId: session.entryId,
  recurrenceDate: session.recurrenceDate,
  booked: session.booked,
  leaders: session.leaders,
);

/// [session] where [at] says; what is not given stays as it was, the people behind another teacher too.
PlannedSession _placed(
  PlannedSession session,
  DateStand at,
  PlanFacts facts, {
  Duration? length,
  int? capacity,
  List<SessionLeader>? leaders,
}) {
  final startsAt = classInstantOf(at, facts.calendar);
  return PlannedSession(
    id: session.id,
    serviceId: session.serviceId,
    serviceName: session.serviceName,
    practitionerId: at.practitionerId,
    startsAt: startsAt,
    endsAt: startsAt.add(length ?? session.endsAt.difference(session.startsAt)),
    capacity: capacity ?? session.capacity,
    roomId: at.roomId,
    revision: session.revision,
    entryId: session.entryId,
    recurrenceDate: session.recurrenceDate,
    booked: session.booked,
    leaders: (leaders ?? session.leaders).ledBy(at.practitionerId),
  );
}

/// A class only the draft has so far: the date [on] of [entry], given as [at] by [change].
PlannedSession _made(
  PlanChange change,
  TimetableEntryDraft entry,
  DateTime on,
  DateStand at,
  int position,
  PlanFacts facts,
) {
  final startsAt = classInstantOf(at, facts.calendar), entryId = change.entryId;
  final own = switch (change) {
    DatePlanned(:final change) => change?.own,
    EntryPlanned() => null,
  };
  return PlannedSession(
    id: 'draft-$position-${isoDay(on)}',
    serviceId: entry.serviceId,
    serviceName: facts.services[entry.serviceId] ?? '',
    practitionerId: at.practitionerId,
    startsAt: startsAt,
    endsAt: startsAt.add(Duration(minutes: entry.durationMinutes)),
    capacity: own?.capacity ?? entry.capacity,
    roomId: at.roomId,
    state: PlannedSessionState.draft,
    entryId: entryId,
    recurrenceDate: on,
    leaders: (own?.leaders ?? _leadersOf(entry, entryId, facts)).ledBy(at.practitionerId),
  );
}

/// Where [session] stands.
DateStand standOf(PlannedSession session, WorkspaceCalendar calendar) {
  final wall = calendar.wall(session.startsAt);
  return DateStand(
    day: calendar.dateOf(session.startsAt),
    minute: wall.hour * Duration.minutesPerHour + wall.minute,
    practitionerId: session.practitionerId,
    roomId: session.roomId,
  );
}

/// When a class given as [at] begins.
DateTime classInstantOf(DateStand at, WorkspaceCalendar calendar) => calendar.at(
  at.day.year,
  at.day.month,
  at.day.day,
  at.minute ~/ Duration.minutesPerHour,
  at.minute % Duration.minutesPerHour,
);

/// The first date of the class [entry]; null for one that ends before it.
DateTime? firstDateOf(TimetableEntryDraft entry) {
  final from = entry.validFrom;
  final first = DateTime(from.year, from.month, from.day + (entry.weekday - from.weekday) % DateTime.daysPerWeek);
  return entry.validUntil?.isBefore(first) ?? false ? null : first;
}

/// Whether two drafts say the same.
bool samePlan(List<PlanChange> a, List<PlanChange> b) {
  String wire(List<PlanChange> changes) => jsonEncode([for (final change in changes) change.toItem()]);
  return wire(a) == wire(b);
}
