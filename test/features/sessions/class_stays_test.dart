// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A change of the timetable and the classes of the day it is made on, in the planner's forecast and in the Demo: the day of
// pgTAP 1576. It is Wednesday 12 March 2031, eight in the evening in Paris. A class that has begun stays as it was, with its
// people; one to come is not moved to an hour that is over, and none is made for one; one date alone is refused.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_change_sets.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/data/timetable_session_plan.dart';
import 'package:deskilo/features/sessions/domain/class_plan.dart';
import 'package:deskilo/features/sessions/domain/class_stays.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/domain/timetable_course.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

const _ws = 'ws';
final _paris = workspaceLocationOf('Europe/Paris');
final _calendar = WorkspaceCalendar(
  timezone: 'Europe/Paris',
  openWeekdays: const [1, 2, 3, 4, 5],
  workHours: WorkHours.defaults,
  closures: const [],
);

DateTime _d([int week = 0]) => DateTime(2031, 3, 12 + 7 * week);

TimetableEntry _entry(String id, String at, {TimetableCourse? course}) => TimetableEntry(
  id: id,
  serviceId: 'yoga',
  practitionerId: 'ana',
  roomId: 'studio',
  courseSeriesId: course == null ? null : 'series-$id',
  course: course,
  weekday: DateTime.wednesday,
  startMinute: _minute(at),
  durationMinutes: 60,
  capacity: 12,
  validFrom: _d(),
);

int _minute(String clock) => switch (clock.split(':')) {
  [final h, final m] => int.parse(h) * 60 + int.parse(m),
  _ => throw ArgumentError(clock),
};

const _four = TimetableCourse(title: 'Beginners', occurrences: 4);

/// The studio that evening: its timetable, its drafts and its week.
class _Studio {
  _Studio(List<TimetableEntry> entries, {String at = '20:00', Map<String, Set<DateTime>> booked = const {}})
    : now = tz.TZDateTime(_paris, 2031, 3, 12, 0, _minute(at)) {
    timetable = InMemorySessionTimetable(
      today: _d,
      location: () => _paris,
      entries: {_ws: entries},
      booked: booked,
    )
      ..now = (() => now)
      ..isCourse = (_, id) async => id == 'course';
    sets = InMemorySessionChangeSets(timetable);
    plan = TimetableSessionPlan(
      timetable: timetable,
      location: () => _paris,
      serviceName: (_, id) async => id,
      dateChanges: timetable.dateChangesOf,
      bookedDates: (id) => {...?timetable.booked[id]},
      standing: timetable.standingOf,
    );
  }

  final DateTime now;
  late final InMemorySessionTimetable timetable;
  late final InMemorySessionChangeSets sets;
  late final TimetableSessionPlan plan;
  int _n = 0;

  Future<TimetableEntry> entry(String id) async => (await timetable.entries(_ws)).singleWhere((e) => e.id == id);

  Future<EntryPlanned> change(
    String id,
    TimetableEntryDraft Function(TimetableEntryDraft) to, [
    BookedAnswer booked = BookedAnswer.keep,
  ]) async {
    final held = await entry(id);
    return EntryPlanned(to(held.draft), entryId: id, expectedRevision: held.revision, booked: booked);
  }

  Future<DatePlanned> date(String id, DateChange? change, {DateTime? on}) async =>
      DatePlanned(entryId: id, expectedRevision: (await entry(id)).revision, recurrenceDate: on ?? _d(), change: change);

  Future<PlanPublished> publish(List<PlanChange> changes) async {
    final draft = await sets.save(_ws, changes);
    return sets.publish(_ws, id: draft.id, revision: draft.revision, requestId: 'r-${_n++}');
  }

  Future<List<PlannedSession>> get sessions =>
      plan.sessions(_ws, from: DateTime.utc(2031, 3, 3), to: DateTime.utc(2031, 4, 20));

  /// The dates of [id] with their hours.
  Future<List<String>> given(String id) async => [
    for (final s in await sessions)
      if (s.entryId == id) _said(s.startsAt),
  ];

  /// What the planner foretells of [changes], as the answer names it.
  Future<List<String>> foretold(List<PlanChange> changes) async => _named([
    for (final of in classesStaying(await sessions, changes, (
      entries: {for (final e in await timetable.entries(_ws)) e.id: e},
      services: const {},
      capacities: const {},
      from: _d(),
      last: _d(3),
      today: _d(),
      now: now,
      calendar: _calendar,
    )).values)
      ...of,
  ]);
}

String _said(DateTime instant) {
  final wall = tz.TZDateTime.from(instant, _paris);
  String two(int n) => '$n'.padLeft(2, '0');
  return '${two(wall.day)}.${two(wall.month)}. ${two(wall.hour)}:${two(wall.minute)}';
}

List<String> _named(Iterable<ClassStays> staying) => [
  for (final one in staying) '${one.sessionId?.split('@').first ?? 'none'} ${_said(one.startsAt)} ${one.reason.name}',
];

TimetableEntryDraft Function(TimetableEntryDraft) _to({String? at, int? weekday}) =>
    (draft) => draft.copyWith(
      slot: (
        weekday: weekday ?? draft.weekday,
        startMinute: at == null ? draft.startMinute : _minute(at),
        durationMinutes: draft.durationMinutes,
        practitionerId: draft.practitionerId,
        roomId: draft.roomId,
      ),
    );

Matcher _refused(String detail, [String? hint = 'item:1']) => throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', DkCode.dko01)
      .having((e) => e.details, 'details', detail)
      .having((e) => e.hint, 'hint', hint),
);

void main() {
  for (final answer in BookedAnswer.values) {
    test('another hour, the booked ones answered ${answer.wire}: the class of this morning stays with its people', () async {
      final studio = _Studio([_entry('a', '08:00')], booked: {'a': {_d(), _d(1)}});
      final changes = [await studio.change('a', _to(at: '19:00'), answer)];
      expect(await studio.foretold(changes), ['a 12.03. 08:00 hasBegun']);
      final done = await studio.publish(changes);
      expect(_named(done.staying), ['a 12.03. 08:00 hasBegun']);
      expect(done.staying.single.serviceId, 'yoga');
      expect((await studio.given('a')).take(2), ['12.03. 08:00', '19.03. 19:00']);
      expect(studio.timetable.booked['a'], contains(_d()));
      expect([...done.kept, ...done.moved, ...done.calledOff].map((s) => s.sessionId), ['a@2031-03-19']);
    });
  }

  test('off the timetable or on another weekday, the class of this morning was given', () async {
    final studio = _Studio([_entry('a', '08:00'), _entry('b', '09:00')]);
    final off = [await studio.change('a', (d) => d.retiredAs(retired: true))];
    expect(await studio.foretold(off), ['a 12.03. 08:00 hasBegun']);
    expect(_named((await studio.publish(off)).staying), ['a 12.03. 08:00 hasBegun']);
    expect(await studio.given('a'), ['12.03. 08:00']);
    final thursday = [await studio.change('b', _to(weekday: DateTime.thursday))];
    expect(await studio.foretold(thursday), ['b 12.03. 09:00 hasBegun']);
    await studio.publish(thursday);
    expect((await studio.given('b')).take(3), ['12.03. 09:00', '13.03. 09:00', '20.03. 09:00']);
  });

  test('a class running just now, and one that starts this very minute, have begun', () async {
    final studio = _Studio([_entry('a', '19:30'), _entry('b', '20:00'), _entry('c', '20:01')]);
    final changes = [
      for (final id in ['a', 'b', 'c']) await studio.change(id, _to(at: '22:00')),
    ];
    expect(await studio.foretold(changes), ['a 12.03. 19:30 hasBegun', 'b 12.03. 20:00 hasBegun']);
    expect(_named((await studio.publish(changes)).staying), ['a 12.03. 19:30 hasBegun', 'b 12.03. 20:00 hasBegun']);
    expect((await studio.given('c')).first, '12.03. 22:00');
  });

  test('a class to come does not go to an hour that is over, and goes on from there', () async {
    final studio = _Studio([_entry('a', '21:00')], booked: {'a': {_d()}});
    final changes = [await studio.change('a', _to(at: '18:00'), BookedAnswer.cancel)];
    expect(await studio.foretold(changes), ['a 12.03. 21:00 hourOver']);
    final done = await studio.publish(changes);
    expect(_named(done.staying), ['a 12.03. 21:00 hourOver']);
    expect(done.calledOff, isEmpty);
    expect((await studio.given('a')).take(2), ['12.03. 21:00', '19.03. 18:00']);
    expect(studio.timetable.booked['a'], {_d()});
    await studio.publish([await studio.change('a', _to(at: '22:00'))]);
    expect((await studio.given('a')).first, '12.03. 22:00', reason: 'an hour still to come is taken');
  });

  test('a new weekly class for an hour that is over has none today, which is said once', () async {
    final studio = _Studio(const []);
    final changes = [EntryPlanned(_entry('', '08:00').draft)];
    expect(await studio.foretold(changes), ['none 12.03. 08:00 hourOver']);
    expect(_named((await studio.publish(changes)).staying), ['none 12.03. 08:00 hourOver']);
    final made = (await studio.timetable.entries(_ws)).single;
    expect((await studio.given(made.id)).first, '19.03. 08:00');
    final again = [await studio.change(made.id, _to(at: '08:15'))];
    expect(await studio.foretold(again), isEmpty);
    expect((await studio.publish(again)).staying, isEmpty);
    expect((await studio.given(made.id)).first, '19.03. 08:15');
  });

  test('a course has its sessions whatever the hour', () async {
    final studio = _Studio([_entry('a', '09:30', course: _four), _entry('b', '11:30', course: _four)]);
    await studio.publish([await studio.change('a', _to(at: '18:30'))]);
    expect(await studio.given('a'), ['12.03. 09:30', '19.03. 18:30', '26.03. 18:30', '02.04. 18:30']);
    await studio.publish([await studio.change('b', _to(weekday: DateTime.thursday))]);
    expect(await studio.given('b'), ['12.03. 11:30', '20.03. 11:30', '27.03. 11:30', '03.04. 11:30']);

    final asked = TimetableEntryDraft(
      serviceId: 'course',
      practitionerId: 'ana',
      weekday: DateTime.wednesday,
      startMinute: _minute('07:00'),
      durationMinutes: 60,
      capacity: 12,
      validFrom: _d(),
      course: _four,
    );
    final begins = beginningAt(
      asked,
      location: _paris,
      now: studio.now,
    );
    expect(begins.validFrom, _d(1), reason: 'a new one whose first hour is over begins a week later');
    final new4 = EntryPlanned(asked);
    expect(await studio.foretold([new4]), ['none 12.03. 07:00 hourOver']);
    expect(_named((await studio.publish([new4])).staying), ['none 12.03. 07:00 hourOver']);
    final made = (await studio.timetable.entries(_ws)).singleWhere((e) => e.serviceId == 'course');
    expect(await studio.given(made.id), ['19.03. 07:00', '26.03. 07:00', '02.04. 07:00', '09.04. 07:00']);
  });

  test('one date of a class that has begun, or to an hour that is over, is refused before anything is written', () async {
    final studio = _Studio([_entry('a', '08:30'), _entry('b', '21:30')]);
    DateMoved to(String at, [DateTime? day]) => DateMoved(date: day ?? _d(), startMinute: _minute(at));
    for (final change in [to('22:30'), const DateRestaffed(practitionerId: 'ben'), const DatePlacesSet(5), null]) {
      await expectLater(studio.publish([await studio.date('a', change)]), _refused('class_begun'));
    }
    await expectLater(studio.publish([await studio.date('b', to('19:59'))]), _refused('hour_over'));
    await expectLater(studio.publish([await studio.date('b', to('22:30', DateTime(2031, 3, 11)))]), _refused('hour_over'));
    expect(await studio.foretold([await studio.date('a', to('22:30'))]), ['a 12.03. 08:30 hasBegun']);
    expect(await studio.foretold([await studio.date('b', to('19:59'))]), ['b 12.03. 21:30 hourOver']);
    expect((await studio.entry('a')).revision + (await studio.entry('b')).revision, 2, reason: 'nothing is written');

    await studio.publish([await studio.date('b', to('22:30'))]);
    expect((await studio.given('b')).first, '12.03. 22:30');
    await studio.publish([await studio.change('b', _to(at: '18:00'))]);
    await expectLater(studio.publish([await studio.date('b', null)]), _refused('hour_over'));
    await studio.publish([await studio.date('a', const DateCancelled())]);
    expect((await studio.given('a')).first, '19.03. 08:30', reason: 'by hand this morning is called off');
  });

  test('two changes of one class: what the second calls off is not named as staying', () async {
    final studio = _Studio([_entry('a', '22:00')]);
    final done = await studio.publish([
      await studio.change('a', _to(at: '18:00')),
      await studio.date('a', const DateCancelled()),
    ]);
    expect(done.staying, isEmpty);
    expect((await studio.given('a')).first, '19.03. 18:00');
  });

  test('a class drawn with the draft over it stands where it was given', () async {
    final studio = _Studio([_entry('a', '08:00')]);
    final ahead = classesAhead(await studio.sessions, [await studio.change('a', _to(at: '19:00'))], (
      entries: {'a': await studio.entry('a')},
      services: const {},
      capacities: const {},
      from: _d(),
      last: _d(1),
      today: _d(),
      now: studio.now,
      calendar: _calendar,
    ));
    expect([for (final (:session, :position) in ahead.take(2)) '${_said(session.startsAt)} $position'], [
      '12.03. 08:00 null',
      '19.03. 19:00 0',
    ]);
  });

  test('the answer of the server is read, and a server that names none is understood', () {
    final answer = PlanPublished.fromJson(const {
      'applied': <Object?>[],
      'begun': [
        {'session_id': 's-1', 'service_id': 'yoga', 'date': '2031-03-12', 'starts_at': '2031-03-12T07:00:00Z', 'reason': 'has_begun'},
        {'session_id': null, 'service_id': 'yoga', 'date': '2031-03-12', 'starts_at': '2031-03-12T07:00:00Z', 'reason': 'hour_over'},
      ],
    });
    expect(_named(answer.staying), ['s-1 12.03. 08:00 hasBegun', 'none 12.03. 08:00 hourOver']);
    expect(PlanPublished.fromJson(const {'applied': <Object?>[]}).staying, isEmpty);
    final saved = TimetableSaved.fromJson(const {
      'entry_id': 'a',
      'revision': 2,
      'sessions': {
        'begun': [
          {'session_id': 's-1', 'date': '2031-03-12', 'starts_at': '2031-03-12T07:00:00Z', 'reason': 'has_begun'},
        ],
      },
    });
    expect(_named(saved.staying), ['s-1 12.03. 08:00 hasBegun']);
    expect(TimetableSaved.fromJson(const {'entry_id': 'a', 'revision': 2}).staying, isEmpty);
  });
}
