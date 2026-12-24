// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timetable as a week that stands for every week: which entries belong there, when a course is over, and which class
// stands in the way of another.
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/domain/timetable_course.dart';
import 'package:deskilo/features/sessions/domain/weekly_pattern.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every Tuesday at 10:00 from Monday 2 March 2026.
TimetableEntry _entry(
  String id, {
  int weekday = DateTime.tuesday,
  int start = 600,
  int before = 0,
  int after = 0,
  String teacher = 'ana',
  String? room = 'studio',
  DateTime? from,
  DateTime? until,
  bool retired = false,
  int? sessions,
}) => TimetableEntry(
  id: id,
  serviceId: 'yoga',
  practitionerId: teacher,
  roomId: room,
  weekday: weekday,
  startMinute: start,
  durationMinutes: 60,
  bufferBeforeMinutes: before,
  bufferAfterMinutes: after,
  capacity: 12,
  validFrom: from ?? DateTime(2026, 3, 2),
  validUntil: until,
  retired: retired,
  course: sessions == null ? null : TimetableCourse(title: 'Beginners', occurrences: sessions),
);

void main() {
  test('a class is weekly when it is given in more than one week', () {
    expect(_entry('open').isWeekly, isTrue);
    expect(_entry('two weeks', until: DateTime(2026, 3, 10)).isWeekly, isTrue);
    expect(_entry('one date', until: DateTime(2026, 3, 9)).isWeekly, isFalse);
  });

  test('it is over once it is retired or its last day is past', () {
    final today = DateTime(2026, 3, 10);
    expect(_entry('open').isOverOn(today), isFalse);
    expect(_entry('retired', retired: true).isOverOn(today), isTrue);
    expect(_entry('last today', until: today).isOverOn(today), isFalse);
    expect(_entry('last yesterday', until: DateTime(2026, 3, 9)).isOverOn(today), isTrue);
  });

  test('a course is over with its last session, which a closed day puts off by a week', () {
    final course = _entry('course', sessions: 3), closed = {DateTime(2026, 3, 10)};
    expect(course.lastDay(), DateTime(2026, 3, 17));
    expect(course.lastDay(closed: closed), DateTime(2026, 3, 24));
    expect(course.isOverOn(DateTime(2026, 3, 18)), isTrue);
    expect(course.isOverOn(DateTime(2026, 3, 18), closed: closed), isFalse);
    expect(_entry('ends before', sessions: 3, until: DateTime(2026, 3, 12)).lastDay(), DateTime(2026, 3, 12));
    expect((course.isWeekly, _entry('one evening', sessions: 1).isWeekly), (true, false));
  });

  group('in the way', () {
    final today = DateTime(2026, 3, 10), mine = _entry('mine');
    String? inTheWayOf(TimetableEntryDraft draft, TimetableEntry other) =>
        entryInTheWay(draft, [mine, other], id: 'mine', today: today)?.id;

    test('is a class at the same hour with the same teacher or in the same room, not the class itself', () {
      expect(inTheWayOf(mine.draft, _entry('same teacher', room: 'hall')), 'same teacher');
      expect(inTheWayOf(mine.draft, _entry('same room', teacher: 'ben')), 'same room');
      expect(inTheWayOf(mine.draft, _entry('neither', teacher: 'ben', room: 'hall')), isNull);
      expect(inTheWayOf(_entry('mine', weekday: 3).draft, _entry('Tuesday')), isNull);
      expect(entryInTheWay(mine.draft, [mine], id: 'mine', today: today), isNull);
    });

    test('two online classes share no room', () {
      final online = _entry('mine', room: null).draft;
      expect(inTheWayOf(online, _entry('online', teacher: 'ben', room: null)), isNull);
    });

    test('one after the other is fine, unless one needs time before or after', () {
      expect(inTheWayOf(mine.draft, _entry('next', start: 660)), isNull);
      expect(inTheWayOf(mine.draft, _entry('next', start: 660, before: 15)), 'next');
      expect(inTheWayOf(mine.draft, _entry('earlier', start: 540, after: 15)), 'earlier');
    });

    test('only in weeks to come that both are given in', () {
      expect(inTheWayOf(mine.draft, _entry('from June', from: DateTime(2026, 6))), 'from June');
      final untilMay = mine.draft.copyWith(validUntil: () => DateTime(2026, 5, 31));
      expect(inTheWayOf(untilMay, _entry('from June', from: DateTime(2026, 6))), isNull);
      expect(inTheWayOf(mine.draft, _entry('over', until: DateTime(2026, 3, 9))), isNull);
      expect(inTheWayOf(mine.draft, _entry('retired', retired: true)), isNull);
    });

    test('a course only until its last session, and so for the course that is changed', () {
      expect(inTheWayOf(mine.draft, _entry('course', sessions: 3)), 'course');
      expect(inTheWayOf(mine.draft, _entry('course that is over', sessions: 1)), isNull);
      final course = _entry('mine', sessions: 3), april = _entry('from April', from: DateTime(2026, 4));
      expect(entryInTheWay(course.draft, [course, april], id: 'mine', today: today), isNull);
      expect(entryInTheWay(mine.draft, [mine, april], id: 'mine', today: today), april);
    });
  });
}
