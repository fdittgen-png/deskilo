// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the sessions an entry makes, as the server makes them (1074): one per weekday from the first day to
// the last, none on a closure day, a course no more than its series holds; the spring and the autumn clock change in Paris
// and in New York resolve by the entry's policy -- the same instants pgTAP 674 pins for session_wall_instant.
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

TimetableEntryDraft _entry({
  int weekday = 2,
  int startMinute = 600,
  DateTime? from,
  DateTime? until,
  DstPolicy policy = DstPolicy.earlier,
}) => TimetableEntryDraft(
  serviceId: 's',
  practitionerId: 'p',
  roomId: 'r',
  weekday: weekday,
  startMinute: startMinute,
  durationMinutes: 60,
  capacity: 12,
  validFrom: from ?? DateTime(2030),
  validUntil: until,
  dstPolicy: policy,
);

String _utc(TimetableOccurrence o) =>
    '${o.startsAt.toUtc().toIso8601String().substring(0, 16)}Z ${o.note?.name ?? '-'}';

void main() {
  setUpAll(tzdata.initializeTimeZones);

  test('one session per weekday from the first day to the last, none on a closure day', () {
    final made = occurrencesOf(
      _entry(until: DateTime(2030, 2, 28)),
      location: tz.getLocation('Europe/Paris'),
      from: DateTime(2030),
      until: DateTime(2030, 2, 28),
      closed: {DateTime(2030, 1, 15)},
    );
    expect(made, hasLength(8), reason: 'nine Tuesdays, one closed');
    expect(
      made.map((o) => o.recurrenceDate),
      isNot(contains(DateTime(2030, 1, 15))),
    );
    expect(_utc(made.first), '2030-01-01T09:00Z -');
  });

  test('a course makes no more sessions than its series holds', () {
    final made = occurrencesOf(
      _entry(weekday: 4),
      location: tz.getLocation('Europe/Paris'),
      from: DateTime(2030),
      until: DateTime(2030, 3, 31),
      courseSize: 3,
    );
    expect(made, hasLength(3));
  });

  group('the clock changes', () {
    for (final (zone, day, minute, policy, want) in [
      (
        'Europe/Paris',
        DateTime(2030, 3, 31),
        150,
        DstPolicy.earlier,
        '2030-03-31T01:30Z gap',
      ),
      (
        'Europe/Paris',
        DateTime(2030, 3, 31),
        150,
        DstPolicy.later,
        '2030-03-31T00:30Z gap',
      ),
      (
        'Europe/Paris',
        DateTime(2030, 10, 27),
        150,
        DstPolicy.earlier,
        '2030-10-27T00:30Z fold',
      ),
      (
        'Europe/Paris',
        DateTime(2030, 10, 27),
        150,
        DstPolicy.later,
        '2030-10-27T01:30Z fold',
      ),
      (
        'America/New_York',
        DateTime(2030, 3, 10),
        150,
        DstPolicy.earlier,
        '2030-03-10T07:30Z gap',
      ),
      (
        'America/New_York',
        DateTime(2030, 3, 10),
        150,
        DstPolicy.later,
        '2030-03-10T06:30Z gap',
      ),
      (
        'America/New_York',
        DateTime(2030, 11, 3),
        90,
        DstPolicy.earlier,
        '2030-11-03T05:30Z fold',
      ),
      (
        'America/New_York',
        DateTime(2030, 11, 3),
        90,
        DstPolicy.later,
        '2030-11-03T06:30Z fold',
      ),
    ]) {
      test('$zone ${day.month}/${day.day} ${policy.name}', () {
        final made = occurrencesOf(
          _entry(
            weekday: day.weekday,
            startMinute: minute,
            from: day,
            until: day,
            policy: policy,
          ),
          location: tz.getLocation(zone),
          from: day,
          until: day,
        );
        expect(_utc(made.single), want);
      });
    }
  });

  test('the draft names what the form can see is wrong', () {
    final draft = TimetableEntryDraft(
      serviceId: '',
      practitionerId: 'p',
      weekday: 1,
      startMinute: 540,
      durationMinutes: 2,
      capacity: 0,
      validFrom: DateTime(2030, 2),
      validUntil: DateTime(2030),
    );
    expect(timetableProblems(draft, roomNeeded: true), {
      TimetableProblem.serviceMissing,
      TimetableProblem.roomMissing,
      TimetableProblem.untilBeforeFrom,
      TimetableProblem.capacityOutOfRange,
      TimetableProblem.durationOutOfRange,
    });
  });
}
