// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One date of a class in hand, and what each thing done with it writes into the draft: given elsewhere, on this date or on
// every one from it, called off or ended. A hand on the board and the form of a date use the same functions; the form also
// knows who leads the date beside its teacher and how many places it has, which a hand leaves as they are.
import 'dart:convert';

import 'class_plan.dart';
import 'session_change_set.dart';
import 'session_date_statement.dart';
import 'session_leaders.dart';
import 'session_plan.dart';
import 'session_timetable.dart';

/// Who leads a class on a date that has nobody of its own ([usual]), what the date has of its own [now] and once the draft
/// is published ([ahead]), and whether it was [moved] already.
typedef DateLed = ({List<SessionLeader> usual, DateOwn now, DateOwn ahead, bool moved});

/// What the form of a date asks for: the people and places of its [own], where the server [read] who leads it.
typedef DateAsked = ({EntryLeaders read, DateOwn own});

/// One date of a class, and the draft each thing done with it leaves.
final class ClassInHand {
  const ClassInHand(this.ahead, {required this.published, required this.held, required this.facts});

  /// The class as the board has it.
  final ClassAhead ahead;

  /// The same date as the server has it; null for one only the draft has.
  final PlannedSession? published;

  /// The draft as it stands.
  final List<PlanChange> held;
  final PlanFacts facts;

  PlannedSession get session => ahead.session;

  /// Where it stands.
  DateStand get at => standOf(session, facts.calendar);

  DateTime get _on => session.recurrenceDate!;
  TimetableEntry? get _entry => facts.entries[session.entryId];

  /// A new class of the draft: nobody knows it yet, so it is changed where it is planned, all its dates together.
  EntryPlanned? get _new => switch (ahead.position) {
    final position? when session.entryId == null => held[position] as EntryPlanned,
    _ => null,
  };

  bool get isNew => _new != null;

  /// The class of this date as the draft leaves it.
  TimetableEntryDraft get usual => _new?.entry ?? classOn(session.entryId, _on, held, facts.entries)!;

  bool get canChange => isDateOfTimetable(ahead, facts.entries);

  /// Who leads a class only the draft has, and its places, as the server says them of one it knows; [max] people may lead
  /// one.
  EntryLeaders newlyLed({required int max}) {
    final leaders = usual.leaders ?? [SessionLeader(usual.practitionerId)], places = usual.capacity;
    final date = DateLeaders(leaders: leaders, capacity: places);
    return EntryLeaders(leaders: leaders, capacity: places, maxLeaders: max, date: date);
  }

  /// Who leads the class and this date once the draft is published, [read] being what the server says of both.
  DateLed led(EntryLeaders read) {
    final date = read.date, usual = (this.usual.leaders ?? read.leaders).ledBy(this.usual.practitionerId);
    var own = DateOwn(
      leaders: date != null && date.ownLeaders ? date.leaders : null,
      capacity: date != null && date.ownCapacity ? date.capacity : null,
    );
    var moved = date?.kind == 'moved';
    // the class changed from this very date on takes what the date had of its own, all but its places
    if (held.any((change) => change is EntryPlanned && change.entryId == session.entryId && change.from == _on)) {
      own = DateOwn(capacity: own.capacity);
      moved = false;
    }
    final change = held.whereType<DatePlanned>().where(_isOfDate).lastOrNull;
    return (usual: usual, now: own, ahead: change == null ? own : _ownAfter(change.change, own, usual), moved: moved);
  }

  /// What a date that has [own] has once [change] is made, as the server keeps it.
  static DateOwn _ownAfter(DateChange? change, DateOwn own, List<SessionLeader> usual) {
    if (change == null || change is DateCancelled) return const DateOwn();
    if (change.own case final given?) return given;
    final lead = switch (change) {
      DateMoved(:final practitionerId) || DateRestaffed(:final practitionerId) => practitionerId,
      _ => null,
    };
    // a teacher named alone takes the place of the one before, and the others stay
    return lead == null ? own : DateOwn(leaders: (own.leaders ?? usual).ledBy(lead), capacity: own.capacity);
  }

  /// The draft with this date, and no other, given as [at], with the people and places [asked] for; without, those it has
  /// stay. Who booked it moves along; for them, other places or other people beside the teacher are no change.
  List<PlanChange> once(DateStand at, {DateAsked? asked}) {
    if (_new case EntryPlanned(:final entry)) {
      final begins = _later(entry.validFrom, at);
      final next = _carried(entry, at, begins: begins, leaders: asked?.own.leaders);
      return [...held]..[ahead.position!] = EntryPlanned(next.copyWith(capacity: asked?.own.capacity));
    }
    final others = _withoutDate(), now = _givenBy(others), led = asked == null ? null : this.led(asked.read);
    final statement =
        dateStatement(
          entry: usual,
          recurrenceDate: _on,
          now: now ?? _usually,
          asked: at,
          own: led == null ? null : (now: led.now, asked: asked!.own),
          movedNow: led?.moved ?? false,
        ) ??
        // called off, or only brought here by the draft: as on the timetable is a change too
        (now == null ? const DateStatement(null) : null);
    if (statement == null) return others;
    final moves = dateTouchesPeople(statement.change, entry: usual, recurrenceDate: _on, now: now ?? _usually);
    return [
      ...others,
      _date(statement.change, booked: session.booked > 0 && moves ? BookedAnswer.move : BookedAnswer.keep),
    ];
  }

  /// The draft with the class given as [at] on every date from this one on, the dates before staying as they are. Null
  /// where there is only this date; where it would not be one class going on, carried by a week or more, or a course put
  /// on another weekday, whose dates are counted from its first; and in a room only one date may have ([_roomForOneDate]).
  ///
  /// On its weekday the class stays the class it is, and who booked a later date moves along. Another weekday makes other
  /// dates: the class ends and one of its own begins, and what was booked stays as it was. Places are changed for one date
  /// here, and for every week on the timetable.
  List<PlanChange>? weekly(DateStand at, {DateAsked? asked}) {
    final entry = _entry, by = _daysTo(at.day);
    if (entry == null || _isOneDate || by.abs() >= DateTime.daysPerWeek || _roomForOneDate(at.roomId)) return null;
    final usual = this.usual, leaders = asked?.own.leaders;
    if (by == 0) {
      return _onItsWeekday(entry, _carried(usual, at, begins: usual.validFrom, leaders: leaders), at, asked);
    }
    if (usual.courseSeriesId != null) return null;
    final begun = _carried(usual, at, begins: at.day, leaders: leaders);
    if (_isFirst) {
      return [..._withoutLater(whole: true), EntryPlanned(begun, entryId: entry.id, expectedRevision: entry.revision)];
    }
    // a class of its own names everybody who leads it: there is no class before it to take the others from
    final known = asked == null ? session.leaders : led(asked.read).usual;
    final all = (begun.leaders ?? known).ledBy(at.practitionerId);
    return [
      ..._withoutLater(whole: true),
      _ended(entry),
      EntryPlanned(all.length > 1 ? begun.copyWith(leaders: all) : begun),
    ];
  }

  /// The draft with this date called off. Who booked it is let go and paid back.
  List<PlanChange> off() => isNew
      ? ([...held]..removeAt(ahead.position!))
      : [
          ..._withoutDate(),
          _date(const DateCancelled(), booked: session.booked > 0 ? BookedAnswer.cancel : BookedAnswer.keep),
        ];

  /// The draft with the class given for the last time before this date; what was booked stays as it was. Null where there
  /// is only this date.
  List<PlanChange>? ended() => switch (_entry) {
    final entry? when !_isOneDate => [..._withoutLater(whole: true), _ended(entry)],
    _ => null,
  };

  /// Whether the class given as [at], on this date or [weekly] from it, is another for who booked it than the one the
  /// server has: at another time, in another room or with another teacher.
  bool moves(DateStand at, {required bool weekly}) =>
      !isNew && at != (weekly ? DateStand.of(_entry!.draft, _on, null) : _givenBy(_withoutDate()) ?? _usually);

  /// Where the timetable has this date.
  DateStand get _usually => DateStand.of(usual, _on, null);

  /// Where this date stands with [others], which leave it out; null where it is not given then.
  DateStand? _givenBy(List<PlanChange> others) => [
    for (final (:session, position: _) in classesAhead([?published], others, facts))
      if (session.entryId == this.session.entryId && session.recurrenceDate == _on && !session.state.isOff)
        standOf(session, facts.calendar),
  ].firstOrNull;

  List<PlanChange> _onItsWeekday(TimetableEntry entry, TimetableEntryDraft changed, DateStand at, DateAsked? asked) {
    final others = _withoutLater(whole: false);
    final asBefore =
        jsonEncode(changed.toPayload()) == jsonEncode(entry.draft.toPayload()) &&
        !others.any((change) => change is EntryPlanned && change.entryId == entry.id);
    return asBefore
        ? ClassInHand(ahead, published: published, held: others, facts: facts).once(at, asked: asked)
        : [
            ...others,
            EntryPlanned(
              changed,
              entryId: entry.id,
              expectedRevision: entry.revision,
              from: _on,
              booked: BookedAnswer.move,
            ),
          ];
  }

  /// The class without this date and those after it; taken off the timetable where none came before.
  EntryPlanned _ended(TimetableEntry entry) => EntryPlanned(
    _isFirst
        ? usual.copyWith(retired: true)
        : usual.copyWith(validUntil: () => DateTime(_on.year, _on.month, _on.day - 1)),
    entryId: entry.id,
    expectedRevision: entry.revision,
  );

  /// Whether [room] is one the timetable does not take: with fewer places than the class, or any room for a class that is
  /// online, since the dates before could not stay so.
  bool _roomForOneDate(String? room) {
    if (room == null || room == usual.roomId) return false;
    return usual.roomId == null || (facts.capacities[room] ?? usual.capacity) < usual.capacity;
  }

  /// Whether no date to come lies before this one.
  bool get _isFirst {
    final before = DateTime(_on.year, _on.month, _on.day - DateTime.daysPerWeek);
    return before.isBefore(facts.today) || before.isBefore(usual.validFrom);
  }

  bool get _isOneDate {
    final before = DateTime(_on.year, _on.month, _on.day - DateTime.daysPerWeek);
    final after = DateTime(_on.year, _on.month, _on.day + DateTime.daysPerWeek);
    return before.isBefore(usual.validFrom) && (usual.validUntil?.isBefore(after) ?? false);
  }

  int _daysTo(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(_on.year, _on.month, _on.day)).inDays;

  /// [day] as many days later as [at] lies after this date.
  DateTime _later(DateTime day, DateStand at) => DateTime(day.year, day.month, day.day + _daysTo(at.day));

  /// [entry] as [at] says, its first day being [begins]; on another weekday it ends as many days later as it is carried.
  TimetableEntryDraft _carried(
    TimetableEntryDraft entry,
    DateStand at, {
    required DateTime begins,
    List<SessionLeader>? leaders,
  }) => entry.copyWith(
    slot: (
      weekday: at.day.weekday,
      startMinute: at.minute,
      durationMinutes: entry.durationMinutes,
      practitionerId: at.practitionerId,
      roomId: at.roomId,
    ),
    leaders: leaders,
    validFrom: begins,
    validUntil: () => switch (entry.validUntil) {
      final until? => _later(until, at),
      null => null,
    },
  );

  DatePlanned _date(DateChange? change, {required BookedAnswer booked}) => DatePlanned(
    entryId: _entry!.id,
    expectedRevision: _entry!.revision,
    recurrenceDate: _on,
    change: change,
    booked: booked,
  );

  /// Whether [change] is what the draft says of this very date.
  bool _isOfDate(PlanChange change) =>
      change is DatePlanned && change.entryId == session.entryId && change.recurrenceDate == _on;

  /// The server keeps one change for a date, so the draft holds one.
  List<PlanChange> _withoutDate() => [
    for (final change in held)
      if (!_isOfDate(change)) change,
  ];

  /// The draft without what a change of the class from this date on replaces: the changes of the class made from this date
  /// or a later one, and what this date had of its own; with [whole], on another weekday, also what later dates had.
  List<PlanChange> _withoutLater({required bool whole}) => [
    for (final change in held)
      if (!switch (change) {
        _ when change.entryId != session.entryId => false,
        EntryPlanned(from: null) => whole,
        EntryPlanned(:final from?) => !from.isBefore(_on),
        DatePlanned(:final recurrenceDate) => recurrenceDate == _on || whole && recurrenceDate.isAfter(_on),
      })
        change,
  ];
}
