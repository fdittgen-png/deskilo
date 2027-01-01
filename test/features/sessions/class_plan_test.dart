// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a class carried to another time, room or teacher writes into the draft, and how the draft is drawn over the classes
// as published: one date, every week from a date on, another weekday, called off, ended; what somebody booked; new classes
// of the draft; taken back to where it stood, nothing is left of the change. And what the form of a date knows more than a
// hand: who leads the date beside its teacher, and its places.
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/sessions/domain/class_in_hand.dart';
import 'package:deskilo/features/sessions/domain/class_plan.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_date_statement.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/domain/timetable_course.dart';
import 'package:flutter_test/flutter_test.dart';

final _calendar = WorkspaceCalendar(
  timezone: 'Europe/Paris',
  openWeekdays: const [1, 2, 3, 4, 5, 6],
  workHours: WorkHours.defaults,
  closures: [CalendarClosure(id: 'closed', day: DateTime(2026, 5, 26), reason: 'Works')],
);

/// Yoga, every Tuesday at 10:00 from 5 May 2026: an hour with Ana in the studio, for twelve people.
const _yoga = 'yoga';

TimetableEntry _entry({DateTime? from, DateTime? until, String? course, int? sessions, String? room = 'studio'}) =>
    TimetableEntry(
      id: _yoga,
      serviceId: 'service-yoga',
      practitionerId: 'ana',
      roomId: room,
      courseSeriesId: course,
      weekday: DateTime.tuesday,
      startMinute: 600,
      durationMinutes: 60,
      capacity: 12,
      validFrom: from ?? DateTime(2026, 5, 5),
      validUntil: until,
      revision: 4,
      course: sessions == null ? null : TimetableCourse(title: 'Beginners', occurrences: sessions),
    );

/// The Tuesdays of May after the 12th; the 26th is a closed day.
final _may19 = DateTime(2026, 5, 19), _june2 = DateTime(2026, 6, 2);

PlannedSession _session(
  DateTime on, {
  int booked = 0,
  int hour = 10,
  String teacher = 'ana',
  String? room = 'studio',
  int places = 12,
  List<SessionLeader> leaders = const [],
}) => PlannedSession(
  id: 'session-${on.month}-${on.day}',
  serviceId: 'service-yoga',
  serviceName: 'Yoga',
  practitionerId: teacher,
  startsAt: _calendar.at(on.year, on.month, on.day, hour),
  endsAt: _calendar.at(on.year, on.month, on.day, hour + 1),
  capacity: places,
  roomId: room,
  entryId: _yoga,
  recurrenceDate: on,
  booked: booked,
  leaders: leaders,
);

const _ana = SessionLeader('ana'), _ben = SessionLeader('ben');
const _tom = SessionLeader('tom', role: LeaderRole.organiser);

/// What the server says of a class Ana leads with Tom, and of one date of it; [own] and [places] are the date's own.
EntryLeaders _read({List<SessionLeader>? own, int? places, String? kind}) => EntryLeaders(
  leaders: const [_ana, _tom],
  capacity: 12,
  maxLeaders: 4,
  date: DateLeaders(
    leaders: own ?? const [_ana, _tom],
    capacity: places ?? 12,
    kind: kind ?? (own != null ? 'restaffed' : (places != null ? 'places' : null)),
    ownLeaders: own != null,
    ownCapacity: places != null,
  ),
);

/// Wednesday 13 May 2026, the weeks from Monday 11 May to Sunday 14 June in sight.
PlanFacts _facts({TimetableEntry? entry, DateTime? from, DateTime? last, DateTime? now}) => (
  entries: {_yoga: entry ?? _entry()},
  services: const {'service-yoga': 'Yoga', 'service-pilates': 'Pilates'},
  capacities: const {'studio': 14, 'hall': 40, 'cabin': 1},
  from: from ?? DateTime(2026, 5, 11),
  last: last ?? DateTime(2026, 6, 14),
  today: DateTime(2026, 5, 13),
  now: now ?? DateTime.utc(2026, 5, 13),
  calendar: _calendar,
);

final _published = [
  _session(DateTime(2026, 5, 12)),
  _session(_may19),
  _session(_june2),
  _session(DateTime(2026, 6, 9)),
];

/// The class of [on] in hand, once [held] is planned.
ClassInHand _hand(DateTime on, {List<PlannedSession>? published, List<PlanChange> held = const [], PlanFacts? facts}) {
  final given = published ?? _published, known = facts ?? _facts();
  return ClassInHand(
    classesAhead(given, held, known).singleWhere((ahead) => ahead.session.recurrenceDate == on),
    published: given.where((session) => session.recurrenceDate == on).firstOrNull,
    held: held,
    facts: known,
  );
}

DateStand _at(DateTime day, {int minute = 600, String? room = 'studio', String teacher = 'ana'}) =>
    DateStand(day: day, minute: minute, roomId: room, practitionerId: teacher);

/// How the classes stand once [changes] are published: day, hour, teacher, room, and an x where one is off.
List<String> _drawn(List<PlanChange> changes, {List<PlannedSession>? published, PlanFacts? facts}) => [
  for (final (:session, position: _) in classesAhead(published ?? _published, changes, facts ?? _facts()))
    '${session.state.isOff ? 'x' : ''}${_wall(session)} ${session.practitionerId} ${session.roomId ?? 'online'}',
];

String _wall(PlannedSession session) {
  final wall = _calendar.wall(session.startsAt);
  return '${wall.day}/${wall.month} ${wall.hour}:${'${wall.minute}'.padLeft(2, '0')}';
}

void main() {
  group('one date', () {
    test('carried to another hour it is a change of that date, and the others stay', () {
      final next = _hand(_may19).once(_at(_may19, minute: 1080));
      expect(_drawn(next), [
        '12/5 10:00 ana studio',
        '19/5 18:00 ana studio',
        '2/6 10:00 ana studio',
        '9/6 10:00 ana studio',
      ]);
      final DatePlanned(:entryId, :expectedRevision, :recurrenceDate, :change, :booked) = next.single as DatePlanned;
      expect((entryId, expectedRevision, recurrenceDate, booked), (_yoga, 4, _may19, BookedAnswer.keep));
      expect((change! as DateMoved).practitionerId, isNull, reason: 'the server reads it from the timetable');
    });

    test('who booked it moves along; called off, they are paid back', () {
      final hand = _hand(_may19, published: [_session(_may19, booked: 2)]);
      expect(hand.once(_at(_may19, minute: 1080)).single.booked, BookedAnswer.move);
      expect(hand.off().single.booked, BookedAnswer.cancel);
      expect((hand.off().single as DatePlanned).change, isA<DateCancelled>());
    });

    test('a second change of the date takes the place of the first, and keeps the stand-in', () {
      final first = _hand(_may19).once(_at(_may19, teacher: 'ben'));
      expect((first.single as DatePlanned).change, isA<DateRestaffed>());
      final hand = _hand(_may19, held: first),
          second = hand.once(_at(_may19, minute: 1080, teacher: hand.at.practitionerId));
      expect(_drawn(second)[1], '19/5 18:00 ben studio');
      expect(second, hasLength(1));
    });

    test('taken back to where it stood, nothing is left of the change', () {
      final moved = _hand(_may19).once(_at(_may19, minute: 1080));
      expect(_hand(_may19, held: moved).once(_at(_may19)), isEmpty);
    });

    test('a date published with a change of its own is given back to the timetable as a change', () {
      final published = [_session(_may19, hour: 18)], hand = _hand(_may19, published: published);
      final back = hand.once(_at(_may19)).single as DatePlanned;
      expect(back.change, isA<DateMoved>(), reason: 'a hand does not see what else the date has, and leaves it');
      expect(_drawn([back], published: published), ['19/5 10:00 ana studio']);
      final known = hand.once(_at(_may19), asked: (read: _read(kind: 'moved'), own: const DateOwn()));
      expect((known.single as DatePlanned).change, isNull, reason: 'the form does, and there is nothing');
      expect(_drawn(known, published: published), ['19/5 10:00 ana studio']);
    });

    test('a class carried into the weeks in sight from another week is drawn there', () {
      final change = DatePlanned(
        entryId: _yoga,
        expectedRevision: 4,
        recurrenceDate: DateTime(2026, 6, 16),
        change: DateMoved(date: DateTime(2026, 6, 12), startMinute: 600),
      );
      expect(_drawn([change]).last, '12/6 10:00 ana studio');
    });
  });

  group('who leads one date and its places, which the form of a date knows', () {
    final given = [
      _session(_may19, booked: 2, leaders: const [_ana, _tom]),
      _session(_june2, leaders: const [_ana, _tom]),
    ];
    List<PlanChange> ask(DateOwn own, {EntryLeaders? read, List<PlanChange> held = const [], DateStand? at}) =>
        _hand(_may19, published: given, held: held).once(at ?? _at(_may19), asked: (read: read ?? _read(), own: own));
    ({List<SessionLeader> leaders, int places}) stands(List<PlanChange> changes) {
      final session = classesAhead(given, changes, _facts()).first.session;
      return (leaders: session.leaders, places: session.capacity);
    }

    test('are written with the date, and are no other class for who booked it', () {
      final next = ask(const DateOwn(leaders: [_ana, _ben, _tom], capacity: 8));
      final DatePlanned(:change, :booked) = next.single as DatePlanned;
      expect((change! as DateRestaffed).own!.leaders, const [_ana, _ben, _tom]);
      expect(booked, BookedAnswer.keep);
      expect(changesTouchingBooked(given, next, _facts()), isEmpty);
      final drawn = stands(next);
      expect((drawn.leaders, drawn.places), (const [_ana, _ben, _tom], 8));
    });

    test('another teacher is another class for them, and the others stay beside the new one', () {
      final next = _hand(_may19, published: given).once(_at(_may19, teacher: 'ben'));
      expect(next.single.booked, BookedAnswer.move);
      expect(changesTouchingBooked(given, next, _facts()), {0});
      expect(stands(next).leaders, const [_ben, _tom]);
    });

    test('given back, the date has what the timetable says again', () {
      final own = _read(own: const [_ben], places: 8);
      final back = ask(const DateOwn(), read: own);
      expect((back.single as DatePlanned).change, isNull);
      final places = ask(const DateOwn(capacity: 8), read: own).single as DatePlanned;
      expect(places.change, isA<DatePlacesSet>());
    });

    test('nothing changed leaves no change, and a hand after the form keeps what the form wrote', () {
      expect(ask(const DateOwn(leaders: [_ana, _ben])), hasLength(1));
      expect(
        ask(
          const DateOwn(leaders: [_ben]),
          read: _read(own: const [_ben]),
          at: _at(_may19),
        ),
        isEmpty,
      );
      final held = ask(const DateOwn(capacity: 8)), hand = _hand(_may19, published: given, held: held);
      expect(hand.led(_read()).ahead.capacity, 8, reason: 'the form opens on the date as the draft leaves it');
    });

    test('every week from a date, the people go with the class and one of its own names them all', () {
      final asked = (read: _read(), own: const DateOwn(leaders: [_ana, _ben, _tom]));
      final same = _hand(_june2, published: given).weekly(_at(_june2), asked: asked)!.single as EntryPlanned;
      expect((same.entry.leaders, same.from), (const [_ana, _ben, _tom], _june2));
      final other = _hand(
        _june2,
        published: given,
      ).weekly(_at(DateTime(2026, 6, 4)), asked: (read: _read(), own: const DateOwn()))!;
      expect((other.last as EntryPlanned).entry.leaders, const [_ana, _tom], reason: 'no class before it names them');
    });

    test('a class changed from this very date on takes what the date had of its own, but for its places', () {
      final held = _hand(_may19, published: given).weekly(_at(_may19, minute: 1080))!;
      final led = _hand(_may19, published: given, held: held).led(_read(own: const [_ben], places: 8, kind: 'moved'));
      expect((led.now.leaders, led.now.capacity, led.moved), (null, 8, false));
      expect(led.usual, const [_ana, _tom]);
    });

    test('a class only the draft has is led and has its places where it is planned', () {
      final planned = EntryPlanned(
        TimetableEntryDraft(
          serviceId: 'service-pilates',
          practitionerId: 'ben',
          leaders: const [_ben, _tom],
          roomId: 'hall',
          weekday: DateTime.friday,
          startMinute: 540,
          durationMinutes: 45,
          capacity: 8,
          validFrom: DateTime(2026, 5, 15),
        ),
      );
      final hand = _hand(DateTime(2026, 5, 22), held: [planned]), read = hand.newlyLed(max: 4);
      expect((read.date!.leaders, read.capacity, hand.led(read).usual), (const [_ben, _tom], 8, const [_ben, _tom]));
      final next = hand.once(hand.at, asked: (read: read, own: const DateOwn(leaders: [_ben], capacity: 6)));
      final EntryPlanned(:entry) = next.single as EntryPlanned;
      expect((entry.leaders, entry.capacity), (const [_ben], 6));
    });
  });

  group('every week from a date', () {
    test('the dates before stay, later ones follow, also those not made yet', () {
      final next = _hand(_may19).weekly(_at(_may19, minute: 1080, room: 'hall', teacher: 'ben'))!;
      expect(_drawn(next), [
        '12/5 10:00 ana studio',
        '19/5 18:00 ben hall',
        '2/6 18:00 ben hall',
        '9/6 18:00 ben hall',
      ]);
      final EntryPlanned(:entryId, :expectedRevision, :from, :booked) = next.single as EntryPlanned;
      expect((entryId, expectedRevision, from, booked), (_yoga, 4, _may19, BookedAnswer.move));
      expect(next.single.toItem()['from'], '2026-05-19');
      expect(
        _drawn(
          next,
          facts: _facts(from: DateTime(2026, 6, 8), last: DateTime(2026, 6, 28)),
          published: const [],
        ),
        ['9/6 18:00 ben hall', '16/6 18:00 ben hall', '23/6 18:00 ben hall'],
      );
    });

    test('a later date with an hour of its own keeps it, the date in hand does not', () {
      final held = [
        ..._hand(_may19).once(_at(_may19, teacher: 'ben')),
        ..._hand(_june2).once(_at(_june2, minute: 900)),
      ];
      final next = _hand(_may19, held: held).weekly(_at(_may19, minute: 1080))!;
      expect(next, hasLength(2), reason: 'what 19 May had of its own is gone');
      expect(_drawn(next), [
        '12/5 10:00 ana studio',
        '19/5 18:00 ana studio',
        '2/6 15:00 ana studio',
        '9/6 18:00 ana studio',
      ]);
    });

    test('changed twice from two dates, each holds from its own', () {
      final first = _hand(_may19).weekly(_at(_may19, minute: 1080))!;
      final second = _hand(_june2, held: first).weekly(_at(_june2, minute: 1140))!;
      expect(second, hasLength(2));
      expect(_drawn(second), [
        '12/5 10:00 ana studio',
        '19/5 18:00 ana studio',
        '2/6 19:00 ana studio',
        '9/6 19:00 ana studio',
      ]);
      expect(
        _hand(_may19, held: second).weekly(_at(_may19, minute: 900)),
        hasLength(1),
        reason: 'the later one is replaced',
      );
    });

    test('a course keeps its number of sessions, and a date the places of its own', () {
      final course = _facts(entry: _entry(course: 'beginners', sessions: 4));
      final given = [_session(DateTime(2026, 5, 12)), _session(_may19), _session(_june2, places: 8)];
      final next = _hand(_may19, published: given, facts: course).weekly(_at(_may19, minute: 1080))!;
      expect(_drawn(next, published: given, facts: course), [
        '12/5 10:00 ana studio',
        '19/5 18:00 ana studio',
        '2/6 18:00 ana studio',
      ], reason: 'the first was on 5 May, the 26th is closed');
      expect([for (final ahead in classesAhead(given, next, course)) ahead.session.capacity], [12, 12, 8]);
    });

    test('taken back, nothing is left of the change', () {
      final next = _hand(_may19).weekly(_at(_may19, minute: 1080))!;
      expect(_hand(_may19, held: next).weekly(_at(_may19)), isEmpty);
    });

    test('on another weekday the class ends and one of its own begins; what is booked stays', () {
      final published = [_session(_may19), _session(_june2, booked: 3), _session(DateTime(2026, 6, 9))];
      final thursday = DateTime(2026, 5, 21);
      final next = _hand(
        _may19,
        published: published,
        facts: _facts(entry: _entry(from: DateTime(2026, 5, 5))),
      ).weekly(_at(thursday, minute: 1080))!;
      // 12 May is past, so no date to come lies before the one in hand: the class itself changes its weekday
      expect(next.single, isA<EntryPlanned>().having((change) => change.entryId, 'entryId', _yoga));
      final later = _hand(_june2, published: published).weekly(_at(DateTime(2026, 6, 4), minute: 1080))!;
      final [ended as EntryPlanned, begun as EntryPlanned] = later;
      expect(
        (ended.entry.validUntil, begun.entryId, begun.entry.validFrom),
        (DateTime(2026, 6), null, DateTime(2026, 6, 4)),
      );
      expect(_drawn(later, published: published), [
        '19/5 10:00 ana studio',
        '2/6 10:00 ana studio',
        'x9/6 10:00 ana studio',
        '4/6 18:00 ana studio',
        '11/6 18:00 ana studio',
      ]);
    });

    test('there is no such choice where it would not be one class going on', () {
      final once = _facts(
        entry: _entry(from: _may19, until: _may19),
      );
      expect(_hand(_may19, facts: once).weekly(_at(_may19, minute: 1080)), isNull, reason: 'a class of a single date');
      expect(_hand(_may19).weekly(_at(_june2)), isNull, reason: 'carried by two weeks');
      final course = _facts(entry: _entry(course: 'beginners'));
      expect(
        _hand(_may19, facts: course).weekly(_at(DateTime(2026, 5, 21))),
        isNull,
        reason: 'a course on another weekday',
      );
      expect(_hand(_may19, facts: course).weekly(_at(_may19, minute: 1080)), isNotNull);
    });

    test('nor in a room the timetable does not take', () {
      expect(_hand(_may19).weekly(_at(_may19, room: 'cabin')), isNull, reason: 'one person, twelve places');
      final online = _facts(entry: _entry(room: null)), published = [_session(_may19, room: null)];
      expect(
        _hand(_may19, facts: online, published: published).weekly(_at(_may19)),
        isNull,
        reason: 'the dates before stay online',
      );
      expect(
        _hand(_may19, facts: online, published: published).weekly(_at(_may19, minute: 1080, room: null)),
        isNotNull,
      );
    });

    test('ended before a date it is given until then, and taken off where no date is left', () {
      final ended = _hand(_june2).ended()!.single as EntryPlanned;
      expect(
        (ended.entry.validUntil, ended.entry.retired, ended.booked),
        (DateTime(2026, 6), false, BookedAnswer.keep),
      );
      expect(_drawn([ended]), [
        '12/5 10:00 ana studio',
        '19/5 10:00 ana studio',
        'x2/6 10:00 ana studio',
        'x9/6 10:00 ana studio',
      ]);
      expect((_hand(_may19).ended()!.single as EntryPlanned).entry.retired, isTrue, reason: '12 May is past');
    });
  });

  group('a class only the draft has', () {
    final pilates = EntryPlanned(
      TimetableEntryDraft(
        serviceId: 'service-pilates',
        practitionerId: 'ben',
        roomId: 'hall',
        weekday: DateTime.friday,
        startMinute: 540,
        durationMinutes: 45,
        capacity: 8,
        validFrom: DateTime(2026, 5, 15),
      ),
    );

    test('is drawn on each of its dates and changed where it is planned, all its dates together', () {
      expect(_drawn([pilates]).skip(4), [
        '15/5 9:00 ben hall',
        '22/5 9:00 ben hall',
        '29/5 9:00 ben hall',
        '5/6 9:00 ben hall',
        '12/6 9:00 ben hall',
      ]);
      final hand = _hand(DateTime(2026, 5, 22), held: [pilates]);
      expect((hand.canChange, hand.weekly(hand.at)), (true, null));
      final next = hand.once(_at(DateTime(2026, 5, 23), room: 'hall', teacher: 'ben'));
      final EntryPlanned(:entry) = next.single as EntryPlanned;
      expect((entry.weekday, entry.startMinute, entry.validFrom), (DateTime.saturday, 600, DateTime(2026, 5, 16)));
      expect(hand.off(), isEmpty, reason: 'called off, it was never planned');
    });

    test('its first date is the first of its weekday from the day it begins', () {
      expect(firstDateOf(pilates.entry), DateTime(2026, 5, 15));
      expect(firstDateOf(pilates.entry.copyWith(validFrom: DateTime(2026, 5, 16))), DateTime(2026, 5, 22));
      final never = pilates.entry.copyWith(validFrom: DateTime(2026, 5, 16), validUntil: () => DateTime(2026, 5, 21));
      expect(firstDateOf(never), isNull);
    });
  });

  test('a class made by hand is no date of the timetable and is not changed', () {
    final byHand = PlannedSession(
      id: 'by-hand',
      serviceId: 'service-yoga',
      serviceName: 'Yoga',
      practitionerId: 'ana',
      startsAt: _calendar.at(2026, 5, 20, 10),
      endsAt: _calendar.at(2026, 5, 20, 11),
      capacity: 12,
    );
    final hand = ClassInHand((session: byHand, position: null), published: byHand, held: const [], facts: _facts());
    expect(hand.canChange, isFalse);
  });

  test('over a change of the clocks a class keeps its hour', () {
    final entry = _entry(from: DateTime(2026, 10, 6)),
        facts = _facts(entry: entry, from: DateTime(2026, 10, 19), last: DateTime(2026, 11));
    final next = _hand(
      DateTime(2026, 10, 20),
      published: [_session(DateTime(2026, 10, 20)), _session(DateTime(2026, 10, 27))],
      facts: facts,
    ).weekly(_at(DateTime(2026, 10, 20), minute: 1080))!;
    final ahead = classesAhead([_session(DateTime(2026, 10, 20)), _session(DateTime(2026, 10, 27))], next, facts);
    expect([for (final known in ahead) _wall(known.session)], ['20/10 18:00', '27/10 18:00']);
    expect(ahead.last.session.startsAt.difference(ahead.first.session.startsAt), const Duration(days: 7, hours: 1));
  });

  test('two drafts are the same when they say the same', () {
    final next = _hand(_may19).once(_at(_may19, minute: 1080));
    expect(samePlan(next, [...next]), isTrue);
    expect(samePlan(next, const []), isFalse);
  });
}
