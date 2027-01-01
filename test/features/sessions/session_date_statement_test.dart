// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one date of a class becomes, stated whole against its entry: a moved date stays moved, a room or a practitioner of
// its own is sent again, places alone are places alone, nothing of its own left gives the date back, and a change made
// without knowing the date's own leaders and places never takes them away. And which of these changes touch the people booked.
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/sessions/domain/class_plan.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_date_statement.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:flutter_test/flutter_test.dart';

final _tuesday = DateTime(2026, 3, 10);
final _wednesday = DateTime(2026, 3, 11);

/// Tuesdays at 09:30 with Ana in Studio 1, twelve places.
final _entry = TimetableEntry(
  id: 'e',
  serviceId: 'yoga',
  practitionerId: 'ana',
  roomId: 'studio',
  weekday: DateTime.tuesday,
  startMinute: 570,
  durationMinutes: 60,
  capacity: 12,
  validFrom: DateTime(2026, 3, 3),
);

const _ana = SessionLeader('ana');
const _ben = SessionLeader('ben');
const _tom = SessionLeader('tom', role: LeaderRole.organiser);

DateStand _stand({DateTime? day, int minute = 570, String lead = 'ana', String? room = 'studio'}) =>
    DateStand(day: day ?? _tuesday, minute: minute, practitionerId: lead, roomId: room);

DateStatement? _state({DateStand? now, DateStand? asked, DateOwn? ownNow, DateOwn? own, bool moved = false}) => dateStatement(
  entry: _entry.draft,
  recurrenceDate: _tuesday,
  now: now ?? _stand(),
  asked: asked ?? now ?? _stand(),
  own: ownNow == null || own == null ? null : (now: ownNow, asked: own),
  movedNow: moved,
);

Map<String, Object?>? _payload(DateStatement? s) => s?.change?.toPayload();

const _nothing = DateOwn();

void main() {
  test('nothing changed plans nothing', () {
    expect(_state(), isNull);
    expect(_state(ownNow: _nothing, own: _nothing), isNull);
    expect(_state(ownNow: const DateOwn(leaders: [_ana, _tom]), own: const DateOwn(leaders: [_ana, _tom])), isNull);
  });

  test('another day or time moves the date, and names no leaders and no places it did not change', () {
    final known = _state(asked: _stand(day: _wednesday), ownNow: _nothing, own: _nothing);
    final dropped = _state(asked: _stand(day: _wednesday));
    expect(_payload(known), {
      'kind': 'moved',
      'moved_to_date': '2026-03-11',
      'moved_to_time': '09:30',
      'practitioner_id': null,
      'room_id': null,
    });
    expect(_payload(dropped), _payload(known), reason: 'a drop and the form make one change');
  });

  test('a moved date stays moved when only its places or its leaders change, with the room it has of its own', () {
    final now = _stand(day: _wednesday, minute: 600, room: 'cabin');
    final places = _state(now: now, ownNow: _nothing, own: const DateOwn(capacity: 8), moved: true);
    expect(_payload(places), {
      'kind': 'moved',
      'moved_to_date': '2026-03-11',
      'moved_to_time': '10:00',
      'practitioner_id': null,
      'room_id': 'cabin',
      'leaders': null,
      'capacity': 8,
    });
    final led = _state(now: now, ownNow: _nothing, own: const DateOwn(leaders: [_ana, _tom]), moved: true);
    expect((_payload(led)!['kind'], _payload(led)!['practitioner_id']), ('moved', 'ana'));
    // moved onto the time the timetable has since: still a date moved
    expect(_payload(_state(ownNow: _nothing, own: const DateOwn(capacity: 8), moved: true))!['kind'], 'moved');
  });

  test('leaders of its own restaff the date with their lead; places alone are places alone', () {
    final led = _state(ownNow: _nothing, own: const DateOwn(leaders: [_ana, _tom]));
    expect(_payload(led), {
      'kind': 'restaffed',
      'practitioner_id': 'ana',
      'room_id': null,
      'leaders': [
        {'practitioner_id': 'ana', 'role': 'teacher'},
        {'practitioner_id': 'tom', 'role': 'organiser'},
      ],
      'capacity': null,
    });
    final places = _state(ownNow: _nothing, own: const DateOwn(capacity: 9));
    expect(places!.change, isA<DatePlacesSet>());
    expect(_payload(places), {'kind': 'places', 'leaders': null, 'capacity': 9});
  });

  test('a room or a practitioner of its own is sent again with other places', () {
    final now = _stand(lead: 'ben', room: 'cabin');
    final change = _state(now: now, ownNow: const DateOwn(leaders: [_ben]), own: const DateOwn(leaders: [_ben], capacity: 9));
    expect(_payload(change), {
      'kind': 'restaffed',
      'practitioner_id': 'ben',
      'room_id': 'cabin',
      'leaders': [
        {'practitioner_id': 'ben', 'role': 'teacher'},
      ],
      'capacity': 9,
    });
  });

  test('a drop keeps the room and the practitioner the date has of its own', () {
    final now = _stand(lead: 'ben', room: 'cabin');
    final change = _state(now: now, asked: _stand(day: _wednesday, lead: 'ben', room: 'cabin'));
    expect(_payload(change), {
      'kind': 'moved',
      'moved_to_date': '2026-03-11',
      'moved_to_time': '09:30',
      'practitioner_id': 'ben',
      'room_id': 'cabin',
    });
  });

  test('a date dropped back to its usual teacher names them, or the server would keep who stands in', () {
    final now = _stand(day: _wednesday, lead: 'ben');
    expect(_payload(_state(now: now, asked: _stand())), {
      'kind': 'restaffed',
      'practitioner_id': 'ana',
      'room_id': null,
    });
    final elsewhere = _state(now: now, asked: _stand(day: _wednesday));
    expect((elsewhere!.change! as DateMoved).practitionerId, 'ana');
  });

  test('nothing of its own left gives the date back; other places left stay', () {
    final back = _state(ownNow: const DateOwn(leaders: [_ana, _tom]), own: _nothing);
    expect(back, isNotNull);
    expect(back!.change, isNull);
    final places = _state(
      ownNow: const DateOwn(leaders: [_ana, _tom], capacity: 9),
      own: const DateOwn(capacity: 9),
    );
    expect(_payload(places), {'kind': 'places', 'leaders': null, 'capacity': 9});
    final home = _state(now: _stand(day: _wednesday), asked: _stand(), ownNow: _nothing, own: _nothing, moved: true);
    expect(home!.change, isNull, reason: 'moved back by the form');
  });

  test('a drop back to the timetable\'s time never takes away leaders and places it does not see', () {
    final home = _state(now: _stand(day: _wednesday), asked: _stand());
    expect(home!.change, isA<DateMoved>());
    expect(home.change!.own, isNull);
  });

  group('the people booked', () {
    bool touches(DateChange? change, {DateStand? now}) =>
        dateTouchesPeople(change, entry: _entry.draft, recurrenceDate: _tuesday, now: now ?? _stand());

    test('are touched by a cancelled date, another day, time, room or lead', () {
      expect(touches(const DateCancelled()), isTrue);
      expect(touches(DateMoved(date: _wednesday, startMinute: 570)), isTrue);
      expect(touches(DateMoved(date: _tuesday, startMinute: 600)), isTrue);
      expect(touches(const DateRestaffed(roomId: 'cabin')), isTrue);
      expect(touches(const DateRestaffed(practitionerId: 'ben', own: DateOwn(leaders: [_ben, _ana]))), isTrue);
      expect(touches(null, now: _stand(day: _wednesday)), isTrue, reason: 'given back, it changes its day');
    });

    test('are not touched by other places or other people beside the lead', () {
      expect(touches(const DatePlacesSet(8)), isFalse);
      expect(touches(const DateRestaffed(practitionerId: 'ana', own: DateOwn(leaders: [_ana, _tom]))), isFalse);
      final moved = _stand(day: _wednesday, room: 'cabin');
      expect(
        touches(DateMoved(date: _wednesday, startMinute: 570, roomId: 'cabin', own: const DateOwn(capacity: 8)), now: moved),
        isFalse,
      );
    });

    test('the draft asks about them only then', () {
      final session = PlannedSession(
        id: 's',
        serviceId: 'yoga',
        serviceName: 'Yoga',
        practitionerId: 'ana',
        roomId: 'studio',
        startsAt: DateTime.utc(2026, 3, 10, 8, 30),
        endsAt: DateTime.utc(2026, 3, 10, 9, 30),
        capacity: 12,
        entryId: 'e',
        recurrenceDate: _tuesday,
        booked: 2,
      );
      final facts = (
        entries: {'e': _entry},
        services: const {'yoga': 'Yoga'},
        capacities: const {'studio': 14, 'cabin': 1},
        from: DateTime(2026, 3, 9),
        last: DateTime(2026, 3, 15),
        today: DateTime(2026, 3, 9),
        now: DateTime.utc(2026, 3, 9),
        calendar: WorkspaceCalendar(
          timezone: 'Europe/Paris',
          openWeekdays: const [1, 2, 3, 4, 5],
          workHours: WorkHours.defaults,
          closures: const [],
        ),
      );
      bool asks(DateChange? change) => changesTouchingBooked(
        [session],
        [DatePlanned(entryId: 'e', expectedRevision: 1, recurrenceDate: _tuesday, change: change)],
        facts,
      ).isNotEmpty;
      expect(asks(const DatePlacesSet(8)), isFalse);
      expect(asks(const DateRestaffed(practitionerId: 'ana', own: DateOwn(leaders: [_ana, _tom]))), isFalse);
      expect(asks(const DateRestaffed(practitionerId: 'ben')), isTrue);
      expect(asks(const DateCancelled()), isTrue);
    });
  });
}
