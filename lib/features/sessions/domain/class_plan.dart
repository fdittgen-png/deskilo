// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes of some days as they will be once the draft is published: what the calendar of classes draws, what a hand is
// judged by, and which changes of the draft are another class for who booked it.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../../core/time/workspace_calendar.dart';
import 'class_begun.dart';
import 'session_change_set.dart';
import 'session_date_statement.dart';
import 'session_leaders.dart';
import 'session_plan.dart';
import 'session_timetable.dart';

/// A class as the board has it, and the position in the draft of the change that made it so; null for one as published.
typedef ClassAhead = ({PlannedSession session, int? position});

/// What reading the draft takes: the timetable, the names of its classes and how many people each room holds, the days
/// read ([from] to [last], dates only), the instant it is ([now]) and the business's calendar.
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

/// [sessions] with every one of [changes] where it will stand: a class carried on is there at once, not after Publish.
/// What has begun stays where it is, and so does what somebody booked and the draft leaves as it was.
List<ClassAhead> classesAhead(List<PlannedSession> sessions, List<PlanChange> changes, PlanFacts facts) {
  var ahead = _published(sessions);
  for (final (position, change) in changes.indexed) {
    ahead = _with(ahead, change, position, changes.take(position), facts);
  }
  return ahead;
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
    for (final (:session, position: _) in _with(ahead, carried, position, earlier, facts)) {
      if (booked[session.id] case final before? when _isAnother(before, session)) touching.add(position);
    }
    ahead = _with(ahead, change, position, earlier, facts);
  }
  return touching;
}

/// A class of today that a draft would change and that stays as it is, and why.
typedef ClassStays = ({PlannedSession session, BegunReason reason});

/// [facts] as they are at [now].
PlanFacts factsAt(PlanFacts facts, DateTime now) => (
  entries: facts.entries,
  services: facts.services,
  capacities: facts.capacities,
  from: facts.from,
  last: facts.last,
  today: facts.today,
  now: now,
  calendar: facts.calendar,
);

/// The classes of today that [changes] would make others and that stay as they are, in the order they start: they have
/// begun, or their new hour is over. A class the changes leave the same is not among them, nor one they call off by hand.
List<ClassStays> classesStaying(List<PlannedSession> sessions, List<PlanChange> changes, PlanFacts facts) {
  final staying = <String, ClassStays>{};
  // as if nothing had begun: what each change would make of the classes by itself
  final before = factsAt(facts, DateTime.utc(0));
  var ahead = _published(sessions);
  for (final (position, change) in changes.indexed) {
    final earlier = changes.take(position);
    final carried = change.withBooked(change.removes ? BookedAnswer.cancel : BookedAnswer.move);
    final asked = {for (final (:session, position: _) in _with(ahead, carried, position, earlier, before)) session.id: session};
    for (final (:session, position: _) in ahead) {
      final wanted = asked[session.id];
      if (wanted == null || session.state != PlannedSessionState.scheduled || !_isChanged(session, wanted)) continue;
      if (facts.calendar.dateOf(session.startsAt) != facts.today) continue;
      if (hasBegun(session.startsAt, facts.now)) {
        staying[session.id] = (session: session, reason: BegunReason.hasBegun);
      } else if (!wanted.state.isOff && hasBegun(wanted.startsAt, facts.now)) {
        staying[session.id] = (session: session, reason: BegunReason.hourOver);
      }
    }
    ahead = _with(ahead, change, position, earlier, facts);
  }
  final off = {for (final (:session, position: _) in ahead) if (session.state.isOff) session.id};
  return [
    for (final stays in staying.values)
      if (!off.contains(stays.session.id)) stays,
  ]..sort((a, b) => a.session.startsAt.compareTo(b.session.startsAt));
}

/// Whether [after] is not all that [before] was, its places and everybody who leads it among it.
bool _isChanged(PlannedSession before, PlannedSession after) =>
    _isAnother(before, after) || after.capacity != before.capacity ||
    // read without them, a class is led by its teacher alone
    !sameLeaders(after.leaders.ledBy(after.practitionerId), before.leaders.ledBy(before.practitionerId));

/// What is said of the new class [entries] (one draft for each of its days) when its hour today is over: the first day it
/// is given, null where none follows. Null as a whole while today's hour is to come, or today is none of its days.
({DateTime? first})? hourOverToday(List<TimetableEntryDraft> entries, PlanFacts facts) {
  // a year holds a later date of every class that has one, over all closed days
  final until = DateTime(facts.today.year + 1, facts.today.month, facts.today.day);
  final given = [
    for (final entry in entries)
      ...occurrencesOf(
        entry,
        location: facts.calendar.location,
        from: facts.today,
        until: until,
        closed: {for (final closure in facts.calendar.closures) closure.day},
        courseSize: entry.course?.occurrences,
      ),
  ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  if (!given.any((date) => date.recurrenceDate == facts.today && hasBegun(date.startsAt, facts.now))) return null;
  return (first: given.where((date) => !hasBegun(date.startsAt, facts.now)).firstOrNull?.recurrenceDate);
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

/// [ahead], which the [earlier] changes of the draft made, with [change] at [position] too.
List<ClassAhead> _with(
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

List<ClassAhead> _withDate(
  List<ClassAhead> ahead,
  DatePlanned change,
  int position,
  TimetableEntryDraft? usual,
  PlanFacts facts,
) {
  if (usual == null) return ahead;
  final on = change.recurrenceDate, at = DateStand.of(usual, on, change.change);
  // given back to the timetable, a date has nothing of its own; a change that says nothing of it leaves what it has
  final own = change.change == null ? const DateOwn() : change.change?.own;
  final leaders = own == null ? null : own.leaders ?? _leadersOf(usual, change.entryId, facts);
  final places = own == null ? null : own.capacity ?? usual.capacity;
  bool isIt(PlannedSession session) => session.entryId == change.entryId && session.recurrenceDate == on;
  final isOver = hasBegun(classInstantOf(at, facts.calendar), facts.now);
  // what has begun goes only when this date is called off by hand; other places and other people beside the teacher reach
  // who booked too
  bool stays(PlannedSession session) =>
      change.change is! DateCancelled && (isOver || hasBegun(session.startsAt, facts.now)) ||
      _stays(session, change) &&
      dateTouchesPeople(change.change, entry: usual, recurrenceDate: on, now: standOf(session, facts.calendar));
  return [
    for (final known in ahead)
      if (isIt(known.session) && !stays(known.session))
        (
          session: change.change is DateCancelled
              ? _off(known.session)
              : _placed(known.session, at, facts, capacity: places, leaders: leaders),
          position: position,
        )
      else
        known,
    // a date brought into these days from a week that is not read
    if (change.change is DateMoved && !isOver && !ahead.any((known) => isIt(known.session)))
      (session: _made(change, usual, on, at, position, facts), position: position),
  ];
}

List<ClassAhead> _withEntry(
  List<ClassAhead> ahead,
  EntryPlanned change,
  int position,
  TimetableEntryDraft? Function(DateTime on) before,
  PlanFacts facts,
) {
  final id = change.entryId, after = change.entry, first = change.from ?? facts.today;
  // a change that says nothing of the course leaves it as it is
  final course = after.course ?? facts.entries[id]?.course;
  // a class given before its day was closed is one of its course all the same
  final given = {
    for (final (:session, position: _) in ahead)
      if (id != null && session.entryId == id && !session.state.isOff && hasBegun(session.startsAt, facts.now))
        ?session.recurrenceDate,
  };
  final dates = after.retired
      ? const <DateTime>[]
      : _datesOf(after, facts, from: first, given: given, sessions: course?.occurrences);
  final next = <ClassAhead>[], met = <DateTime>{};
  for (final known in ahead) {
    final session = known.session, on = session.recurrenceDate;
    if (id == null || session.entryId != id || on == null || on.isBefore(first)) {
      next.add(known);
    } else if (hasBegun(session.startsAt, facts.now) || _stays(session, change)) {
      next.add(known);
      met.add(on);
    } else if (dates.contains(on)) {
      // what a date had of its own it keeps; the one the change was made on keeps only its places
      final usual = before(on), begins = on == change.from;
      final at = DateStand.of(after, on, usual == null || begins ? null : _ownOf(session, usual, on, facts));
      met.add(on);
      if (hasBegun(classInstantOf(at, facts.calendar), facts.now)) {
        next.add(known);
        continue;
      }
      next.add((
        session: _placed(
          session,
          at,
          facts,
          length: Duration(minutes: after.durationMinutes),
          capacity: session.capacity == usual?.capacity ? after.capacity : session.capacity,
          leaders: after.leaders,
        ),
        position: position,
      ));
    } else {
      next.add((session: _off(session), position: position));
    }
  }
  for (final on in dates.where((date) => !met.contains(date))) {
    final at = DateStand.of(after, on, null);
    if (hasBegun(classInstantOf(at, facts.calendar), facts.now)) continue;
    next.add((session: _made(change, after, on, at, position, facts), position: position));
  }
  return next;
}

/// What somebody booked and the draft does not touch.
bool _stays(PlannedSession session, PlanChange change) => session.booked > 0 && change.booked == BookedAnswer.keep;

/// The dates of [entry] in the days read, from [from] on, none on a closed day but those [given] already; a course has so
/// many [sessions], counted from its first.
List<DateTime> _datesOf(
  TimetableEntryDraft entry,
  PlanFacts facts, {
  required DateTime from,
  required Set<DateTime> given,
  int? sessions,
}) => [
  for (final date in occurrencesOf(
    entry,
    location: facts.calendar.location,
    from: facts.from.isBefore(from) ? from : facts.from,
    until: facts.last,
    closed: {
      for (final closure in facts.calendar.closures)
        if (!given.contains(closure.day)) closure.day,
    },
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
