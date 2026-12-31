// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class that has begun stays as it is whatever the draft makes of its timetable, one to come does not go to an hour that
// is over, and the draft says so before it is published.
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/sessions/domain/class_begun.dart';
import 'package:deskilo/features/sessions/domain/class_plan.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_date_statement.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:flutter_test/flutter_test.dart';

WorkspaceCalendar _calendarOf(String zone) => WorkspaceCalendar(
  timezone: zone,
  openWeekdays: const [1, 2, 3, 4, 5, 6, 7],
  workHours: WorkHours.defaults,
  closures: const [],
);
final _paris = _calendarOf('Europe/Paris');

/// Tuesday 19 May 2026, and the Tuesday after it.
final _today = DateTime(2026, 5, 19), _next = DateTime(2026, 5, 26);

/// Yoga, every Tuesday at 10:00.
final _yoga = TimetableEntry(
  id: 'yoga',
  serviceId: 'service-yoga',
  practitionerId: 'ana',
  roomId: 'studio',
  weekday: DateTime.tuesday,
  startMinute: 600,
  durationMinutes: 60,
  capacity: 12,
  validFrom: DateTime(2026, 5, 5),
  revision: 4,
);

PlannedSession _session(DateTime on, {int booked = 0, WorkspaceCalendar? calendar}) {
  final starts = (calendar ?? _paris).at(on.year, on.month, on.day, 10);
  return PlannedSession(
    id: 's-${on.day}',
    serviceId: 'service-yoga',
    serviceName: 'Yoga',
    practitionerId: 'ana',
    startsAt: starts,
    endsAt: starts.add(const Duration(hours: 1)),
    capacity: 12,
    roomId: 'studio',
    entryId: 'yoga',
    recurrenceDate: on,
    booked: booked,
  );
}

/// The two weeks from Monday 18 May when it is [hour]:[minute] today.
PlanFacts _at(int hour, [int minute = 0, WorkspaceCalendar? zone]) {
  final calendar = zone ?? _paris;
  return (
    entries: {'yoga': _yoga},
    services: const {'service-yoga': 'Yoga'},
    capacities: const {'studio': 14},
    from: DateTime(2026, 5, 18),
    last: DateTime(2026, 5, 31),
    today: _today,
    now: calendar.at(2026, 5, 19, hour, minute),
    calendar: calendar,
  );
}

/// Yoga given on [weekday] at [minute] from now on, or taken off.
EntryPlanned _change({int? minute, int? weekday, bool retired = false, BookedAnswer booked = BookedAnswer.cancel}) => EntryPlanned(
  _yoga.draft.copyWith(
    slot: (
      weekday: weekday ?? DateTime.tuesday,
      startMinute: minute ?? 600,
      durationMinutes: 60,
      practitionerId: 'ana',
      roomId: 'studio',
    ),
    retired: retired,
  ),
  entryId: 'yoga',
  expectedRevision: 4,
  booked: booked,
);

DatePlanned _date(DateChange? change) =>
    DatePlanned(entryId: 'yoga', expectedRevision: 4, recurrenceDate: _today, change: change);

/// Each class the board draws: its day and hour, and whether it is off.
List<String> _drawn(List<PlanChange> changes, PlanFacts facts, {int booked = 0}) => [
  for (final (:session, position: _) in classesAhead(
    [_session(_today, booked: booked, calendar: facts.calendar), _session(_next, calendar: facts.calendar)],
    changes,
    facts,
  ))
    if (facts.calendar.wall(session.startsAt) case final wall)
      '${wall.day} ${wall.hour}${session.state.isOff ? ' off' : ''}',
];

/// The hours of the classes said to stay, each with why.
List<(int, BegunReason)> _staying(List<PlanChange> changes, PlanFacts facts) => [
  for (final (:session, :reason) in classesStaying(
    [_session(_today, booked: 2, calendar: facts.calendar), _session(_next, calendar: facts.calendar)],
    changes,
    facts,
  ))
    (facts.calendar.wall(session.startsAt).hour, reason),
];

void main() {
  test('a class has begun from the minute it starts', () {
    final starts = _paris.at(2026, 5, 19, 10);
    expect(hasBegun(starts, starts), isTrue);
    expect(hasBegun(starts, starts.subtract(const Duration(minutes: 1))), isFalse);
  });

  for (final (name, facts) in [('running', _at(10, 30)), ('starting this minute', _at(10)), ('over', _at(20))]) {
    for (final booked in BookedAnswer.values) {
      test('a class $name stays under every change of its timetable, booked: ${booked.name}', () {
        for (final (change, later) in [
          (_change(minute: 1260, booked: booked), '26 21'),
          (_change(weekday: DateTime.wednesday, booked: booked), '26 10 off'),
          (_change(retired: true, booked: booked), '26 10 off'),
        ]) {
          final drawn = _drawn([change], facts, booked: 2);
          expect(drawn, containsAll(['19 10', later]));
          expect(drawn, isNot(contains('19 21')));
          expect(_staying([change], facts), [(10, BegunReason.hasBegun)]);
        }
      });
    }
  }

  test('a class an hour ahead follows the change, and nothing is said', () {
    final facts = _at(9);
    expect(_drawn([_change(minute: 1080)], facts), ['19 18', '26 18']);
    expect(_drawn([_change(retired: true)], facts), ['19 10 off', '26 10 off']);
    expect(_staying([_change(minute: 1080)], facts), isEmpty);
  });

  test('a class to come does not go to an hour that is over, and that is said', () {
    final facts = _at(9);
    expect(_drawn([_change(minute: 480)], facts), ['19 10', '26 8']);
    expect(_staying([_change(minute: 480)], facts), [(10, BegunReason.hourOver)]);
  });

  test('a change that leaves today the same says nothing', () {
    expect(_staying([_change()], _at(12)), isEmpty);
  });

  test('another number of places alone is a change too', () {
    final places = EntryPlanned(_yoga.draft.copyWith(capacity: 8), entryId: 'yoga', expectedRevision: 4);
    expect(_staying([places], _at(12)), [(10, BegunReason.hasBegun)]);
  });

  test('a date of its own: moved it stays, called off by hand it goes', () {
    final facts = _at(20);
    final moved = _date(DateMoved(date: _next, startMinute: 900));
    expect(_drawn([moved], facts), ['19 10', '26 10']);
    expect(_staying([moved], facts), [(10, BegunReason.hasBegun)]);
    expect(_drawn([_date(const DateCancelled())], facts), ['19 10 off', '26 10']);
    final off = _date(const DateCancelled()).withBooked(BookedAnswer.cancel);
    expect(_staying([_change(minute: 1260), off], facts), isEmpty);
  });

  test('the hour of the business decides, not that of the device', () {
    // ten in the morning in Auckland is still the evening before in Europe
    final facts = _at(10, 30, _calendarOf('Pacific/Auckland'));
    expect(facts.now.toUtc().day, 18);
    expect(_drawn([_change(minute: 1080)], facts), ['19 10', '26 18']);
    expect(_drawn([_change(minute: 1080)], _at(9, 30, _calendarOf('Pacific/Auckland'))), ['19 18', '26 18']);
  });

  group('a new class', () {
    TimetableEntryDraft fresh({int weekday = DateTime.tuesday, DateTime? until}) => TimetableEntryDraft(
      serviceId: 'service-yoga',
      practitionerId: 'ben',
      weekday: weekday,
      startMinute: 480,
      durationMinutes: 60,
      capacity: 8,
      validFrom: _today,
      validUntil: until,
    );

    test('is not given today once its hour is over', () {
      final planned = EntryPlanned(fresh());
      expect(_drawn([planned], _at(8)), isNot(contains('19 8')));
      expect(_drawn([planned], _at(8)), contains('26 8'));
      expect(_drawn([planned], _at(7, 59)), contains('19 8'));
    });

    test('says which day is its first, by all its days', () {
      expect(hourOverToday([fresh()], _at(8)), (first: _next));
      expect(hourOverToday([fresh(), fresh(weekday: DateTime.thursday)], _at(8)), (first: DateTime(2026, 5, 21)));
      expect(hourOverToday([fresh(until: _today)], _at(8)), (first: null));
      expect(hourOverToday([fresh()], _at(7)), isNull);
      expect(hourOverToday([fresh(weekday: DateTime.thursday)], _at(12)), isNull);
    });
  });
}
