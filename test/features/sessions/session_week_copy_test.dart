// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- a week copied: each class of the week before that its own entry does not bring back becomes an entry
// of one date, at the hour and in the room it ran, naming the session it was copied from; a class its entry brings back, a
// cancelled one, one of a course and one already copied into that date make nothing. A copy reads back the same from the
// server's draft, is added to the draft once however often it is asked for, and the Demo refuses it twice into one date.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/application/session_plan_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_change_sets.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/data/supabase_session_change_sets.dart' show changeSetOf;
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/domain/session_week_copy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

const _ws = 'ws-1';

/// The clock of these tests: local wall times as they are.
final WallOf _wall = (
  dateOf: (DateTime at) => DateTime(at.year, at.month, at.day),
  minuteOf: (DateTime at) => at.hour * Duration.minutesPerHour + at.minute,
);

TimetableEntry _entry(String id, {DateTime? only, String? course, CopiedFrom? copiedFrom}) => TimetableEntry(
  id: id,
  serviceId: 'yoga',
  practitionerId: 'ines',
  roomId: 'studio',
  courseSeriesId: course,
  weekday: DateTime.tuesday,
  startMinute: 11 * 60,
  durationMinutes: 60,
  capacity: 12,
  validFrom: only ?? DateTime(2026, 11),
  validUntil: only,
  copiedFrom: copiedFrom,
);

/// The session [entry] made on Tuesday 1 December at [hour], in [room].
PlannedSession _ran(
  String entry, {
  int hour = 11,
  String room = 'cabin',
  PlannedSessionState state = PlannedSessionState.scheduled,
}) => PlannedSession(
  id: 's-$entry',
  serviceId: 'yoga',
  serviceName: 'Yoga',
  practitionerId: 'ines',
  roomId: room,
  startsAt: DateTime(2026, 12, 1, hour),
  endsAt: DateTime(2026, 12, 1, hour, 45),
  capacity: 8,
  state: state,
  entryId: entry,
  recurrenceDate: DateTime(2026, 12),
);

void main() {
  test('a class of one date is copied a week later, as it ran, naming its source', () {
    final copies = copyWeek(
      sessions: [_ran('once', hour: 12)],
      entries: [_entry('once', only: DateTime(2026, 12))],
      wall: _wall,
    );
    final draft = copies.single.entry;
    expect(copies.single.entryId, isNull, reason: 'a copy is a new entry');
    expect(
      (draft.validFrom, draft.validUntil, draft.weekday),
      (DateTime(2026, 12, 8), DateTime(2026, 12, 8), DateTime.tuesday),
    );
    expect((draft.startMinute, draft.durationMinutes, draft.roomId, draft.capacity), (12 * 60, 45, 'cabin', 8));
    expect(draft.copiedFrom, (entryId: 'once', date: DateTime(2026, 12)));
    expect(copies.single.toItem()['entry'], containsPair('copied_from_date', '2026-12-01'));
  });

  test('a class its entry brings back, a cancelled one, a course and one copied already make nothing', () {
    final source = (entryId: 'once', date: DateTime(2026, 12));
    final entries = [
      _entry('weekly'),
      _entry('once', only: DateTime(2026, 12)),
      _entry('course', only: DateTime(2026, 12), course: 'series'),
    ];
    expect(
      copyWeek(sessions: [_ran('weekly')], entries: entries, wall: _wall),
      isEmpty,
      reason: 'it comes back by itself',
    );
    expect(
      copyWeek(
        sessions: [_ran('once', state: PlannedSessionState.cancelled)],
        entries: entries,
        wall: _wall,
      ),
      isEmpty,
    );
    expect(copyWeek(sessions: [_ran('course')], entries: entries, wall: _wall), isEmpty);
    final copied = [...entries, _entry('copy', only: DateTime(2026, 12, 8), copiedFrom: source)];
    expect(
      copyWeek(sessions: [_ran('once')], entries: copied, wall: _wall),
      isEmpty,
      reason: 'copied once',
    );
  });

  test('a copy reads back the same from the server\'s draft', () {
    final copy = copyWeek(
      sessions: [_ran('once')],
      entries: [_entry('once', only: DateTime(2026, 12))],
      wall: _wall,
    );
    final row = {
      'id': 'set-1',
      'revision': 1,
      'items': [for (final c in copy) c.toItem()],
    };
    expect([for (final c in changeSetOf(row).changes) c.toItem()], row['items']);
    expect((changeSetOf(row).changes.single as EntryPlanned).entry.copiedFrom, copy.single.entry.copiedFrom);
  });

  test('a class is copied with everybody who led that date, and with the practitioner alone where nobody else did', () async {
    const ines = SessionLeader('ines');
    const ben = SessionLeader('ben');
    const ada = SessionLeader('ada', role: LeaderRole.organiser);
    final asked = <(String, DateTime)>[];
    Future<TimetableEntryDraft> copyOf(EntryLeaders? read) async {
      final copies = await copyWeekAsLed(
        sessions: [_ran('once'), _ran('weekly')],
        entries: [_entry('once', only: DateTime(2026, 12)), _entry('weekly')],
        wall: _wall,
        leadersOf: (id, on) async {
          asked.add((id, on));
          return read;
        },
      );
      return copies.single.entry;
    }

    EntryLeaders of(List<SessionLeader> date) => EntryLeaders(
      leaders: const [ines],
      capacity: 12,
      maxLeaders: 4,
      date: DateLeaders(leaders: date, capacity: 12),
    );

    final led = await copyOf(of(const [ines, ben, ada]));
    expect(led.leaders, [ines, ben, ada]);
    expect(led.practitionerId, 'ines');
    expect(led.toPayload()['leaders'], [ines.toPayload(), ben.toPayload(), ada.toPayload()]);
    expect(asked, [('once', DateTime(2026, 12))], reason: 'a class its entry brings back is not asked for');

    expect((await copyOf(of(const [ben, ada]))).leaders, [ines, ada], reason: 'the session says who gave it');
    expect((await copyOf(of(const [ines]))).leaders, isNull);
    expect((await copyOf(null)).leaders, isNull, reason: 'an older server knows the practitioner alone');
  });

  test('a week copied twice is in the draft once; the Demo refuses a copy twice into one date', () async {
    final today = DateTime(2026, 12, 4);
    final timetable = InMemorySessionTimetable(today: () => today, location: () => tz.UTC);
    final sets = InMemorySessionChangeSets(timetable);
    final commands = SessionPlanCommands(sets);
    final copy = copyWeek(
      sessions: [_ran('once')],
      entries: [_entry('once', only: DateTime(2026, 12))],
      wall: _wall,
    );
    await commands.planAll(_ws, copy);
    final twice = await commands.planAll(_ws, copy);
    expect(twice.draft?.changes, hasLength(1));

    await timetable.saveEntry(_ws, copy.single.entry);
    expect((await timetable.entries(_ws)).single.copiedFrom, copy.single.entry.copiedFrom);
    await expectLater(
      timetable.saveEntry(_ws, copy.single.entry),
      throwsA(
        isA<PostgrestException>().having((e) => (e.code, e.details), 'refusal', (DkCode.dko01, 'already_copied')),
      ),
    );
  });
}
