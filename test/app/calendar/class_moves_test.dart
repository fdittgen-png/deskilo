// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a class can be given where a hand holds it, told while it is still carried and by the same rules as the server's:
// what blocks, what is only said, whose room it is; and what stands on the calendar of classes, in which row, and what a
// filter leaves of it.
import 'package:deskilo/app/calendar/class_entries.dart';
import 'package:deskilo/app/calendar/class_filters.dart';
import 'package:deskilo/app/calendar/class_moves.dart';
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/core/ui/board/board_preferences.dart' show CalendarColour;
import 'package:deskilo/core/ui/board/board_zones.dart';
import 'package:deskilo/features/sessions/domain/room_booked_span.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/presentation/class_rows.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';

final _l10n = AppLocalizationsEn();
final _calendar = WorkspaceCalendar(
  timezone: 'Europe/Paris',
  openWeekdays: const [1, 2, 3, 4, 5, 6],
  workHours: WorkHours.defaults,
  closures: [CalendarClosure(id: 'closed', day: DateTime(2026, 5, 21), reason: 'Works')],
);
final _zone = BusinessZone(_calendar);

const _rooms = [
  SessionRoom(id: 'studio', name: 'Studio', capacity: 14),
  SessionRoom(id: 'hall', name: 'Hall', capacity: 40),
  SessionRoom(id: 'cabin', name: 'Cabin'),
];
const _ana = SessionPractitioner(
  id: 'ana',
  displayName: 'Ana',
  serviceIds: {'yoga', 'pilates'},
  hours: [(weekday: 2, startMinute: 540, endMinute: 780)],
);
const _teachers = [
  _ana,
  SessionPractitioner(id: 'ben', displayName: 'Ben', serviceIds: {'yoga'}),
  SessionPractitioner(id: 'cleo', displayName: 'Cleo', serviceIds: {'pilates'}),
];

/// May 2026, in Paris.
DateTime _at(int day, int hour, [int minute = 0]) => _calendar.at(2026, 5, day, hour, minute);

/// Yoga on Tuesday 19 May at 10:00: an hour with Ana in the studio, for twelve.
PlannedSession _session(
  String id, {
  String service = 'yoga',
  String teacher = 'ana',
  String? room = 'studio',
  int day = 19,
  int hour = 10,
  PlannedSessionState state = PlannedSessionState.scheduled,
  int booked = 0,
}) => PlannedSession(
  id: id,
  serviceId: service,
  serviceName: service == 'yoga' ? 'Yoga' : 'Pilates',
  practitionerId: teacher,
  roomId: room,
  startsAt: _at(day, hour),
  endsAt: _at(day, hour + 1),
  capacity: 12,
  entryId: 'entry-$id',
  recurrenceDate: DateTime(2026, 5, day),
  booked: booked,
  state: state,
);

TimetableEntry _entry(String id, {int before = 0, int after = 0}) => TimetableEntry(
  id: 'entry-$id',
  serviceId: 'yoga',
  practitionerId: 'ana',
  roomId: 'studio',
  weekday: DateTime.tuesday,
  startMinute: 600,
  durationMinutes: 60,
  bufferBeforeMinutes: before,
  bufferAfterMinutes: after,
  capacity: 12,
  validFrom: DateTime(2026, 5, 5),
);

RoomHold _hold({String? forTeacher, RoomPurpose purpose = RoomPurpose.business, int from = 14, int to = 17}) =>
    RoomHold(
      roomId: 'hall',
      room: 'Hall',
      heldFrom: _at(19, from),
      heldUntil: _at(19, to),
      details: RoomHoldDetails(
        reservationId: 'r',
        state: RoomReservationState.reserved,
        purpose: purpose,
        startsAt: _at(19, from),
        endsAt: _at(19, to),
        practitionerId: forTeacher,
        practitioner: forTeacher ?? '',
      ),
    );

ClassGround _ground({
  List<PlannedSession> others = const [],
  List<TimetableEntry> entries = const [],
  List<RoomHold> holds = const [],
  List<RoomBookedSpan> booked = const [],
}) => (
  facts: (
    entries: {for (final entry in entries) entry.id: entry},
    services: const {'yoga': 'Yoga', 'pilates': 'Pilates'},
    capacities: {for (final room in _rooms) room.id: room.capacity},
    from: DateTime(2026, 5, 18),
    last: DateTime(2026, 5, 24),
    today: DateTime(2026, 5, 13),
    now: DateTime.utc(2026, 5, 13),
    calendar: _calendar,
  ),
  zone: _zone,
  ahead: [
    for (final session in [_session('mine'), ...others]) (session: session, position: null),
  ],
  holds: holds,
  booked: booked,
  practitioners: _teachers,
  rooms: _rooms,
);

/// What the board says of the class once it stands on [day] at [hour] in [row] of a board whose rows are [rows].
Verdict _verdict(
  ClassGround ground, {
  int day = 19,
  int hour = 10,
  String? row,
  String? rows,
  int minutes = 60,
  PlannedSession? session,
}) {
  final carried = session ?? _session('mine');
  final item = BoardItem<ClassEntry>(
    id: carried.id,
    title: carried.serviceName,
    placement: Placement(
      start: carried.startsAt,
      end: carried.endsAt,
      resourceId: classRowOf(
        online: false,
        rows == null ? null : PlanColumnSource.of(rows),
        roomId: carried.roomId,
        practitionerId: carried.practitionerId,
      ),
    ),
    data: GivenClass(carried),
  );
  final start = _at(day, hour);
  return judgeClass(
    BoardChange.of(
      item,
      Placement(
        start: start,
        end: start.add(Duration(minutes: minutes)),
        resourceId: row ?? item.placement.resourceId,
      ),
    ),
    _l10n,
    ground,
    rows: rows,
  );
}

void _blocks(Verdict verdict, BoardIssue issue, [String? words]) =>
    expect(verdict, isA<Blocks>().having((v) => (v.issue, v.words), 'why', (issue, words)));

void main() {
  test('where nothing stands in the way it fits', () {
    expect(_verdict(_ground(), hour: 11), isA<Fits>());
    expect(_verdict(_ground(), row: 'hall', rows: 'rooms'), isA<Fits>());
  });

  test('not on a day the business is closed', () => _blocks(_verdict(_ground(), day: 21), BoardIssue.closed));

  group('another class', () {
    test('in the same room or by the same teacher is in the way, and named', () {
      final ground = _ground(
        others: [
          _session('room', service: 'pilates', teacher: 'cleo', hour: 14),
          _session('teacher', room: 'hall', hour: 16),
        ],
      );
      _blocks(_verdict(ground, hour: 14), BoardIssue.taken, 'Pilates');
      _blocks(_verdict(ground, hour: 16), BoardIssue.taken, 'Yoga');
      expect(_verdict(ground, hour: 15), isNot(isA<Blocks>()), reason: 'one after the other');
    });

    test('is not in the way when it is called off, or elsewhere with somebody else', () {
      final ground = _ground(
        others: [
          _session('off', hour: 14, state: PlannedSessionState.cancelled),
          _session('elsewhere', teacher: 'ben', room: 'hall', hour: 14),
        ],
      );
      expect(_verdict(ground, hour: 14), isNot(isA<Blocks>()));
    });

    test('counts the time either needs before and after', () {
      final next = _session('next', teacher: 'ben', hour: 12);
      expect(_verdict(_ground(others: [next]), hour: 11), isA<Fits>());
      _blocks(
        _verdict(_ground(others: [next], entries: [_entry('next', before: 10)]), hour: 11),
        BoardIssue.taken,
        'Yoga',
      );
      _blocks(
        _verdict(_ground(others: [next], entries: [_entry('mine', after: 10)]), hour: 11),
        BoardIssue.taken,
        'Yoga',
      );
    });

    test('two online classes at one hour share no room', () {
      final online = _session('mine', room: null);
      final ground = _ground(others: [_session('online', teacher: 'ben', room: null, hour: 14)]);
      expect(_verdict(ground, session: online, hour: 14), isNot(isA<Blocks>()));
    });
  });

  group('a room', () {
    test('held for somebody else is taken; held for the teacher of the class it is given', () {
      expect(
        _verdict(
          _ground(holds: [_hold(forTeacher: 'ben')]),
          hour: 14,
          row: 'hall',
          rows: 'rooms',
        ),
        isA<Blocks>(),
      );
      expect(
        _verdict(
          _ground(holds: [_hold(forTeacher: 'ana')]),
          hour: 14,
          row: 'hall',
          rows: 'rooms',
        ),
        isNot(isA<Blocks>()),
      );
      expect(
        _verdict(
          _ground(holds: [_hold(forTeacher: 'ana')]),
          hour: 16,
          minutes: 90,
          row: 'hall',
          rows: 'rooms',
        ),
        isA<Blocks>(),
        reason: 'longer than the room is held',
      );
      expect(
        _verdict(
          _ground(
            holds: [_hold(forTeacher: 'ana', purpose: RoomPurpose.ownWork)],
          ),
          hour: 14,
          row: 'hall',
          rows: 'rooms',
        ),
        isA<Blocks>(),
        reason: 'held for her own clients',
      );
    });

    test('booked as a place is taken, without a name', () {
      final span = RoomBookedSpan(roomId: 'studio', startsAt: _at(19, 14), endsAt: _at(19, 15));
      _blocks(_verdict(_ground(booked: [span]), hour: 14), BoardIssue.taken, _l10n.sessionPlannerRoomBooked);
      expect(
        _verdict(
          _ground(booked: [span]),
          hour: 14,
          row: 'hall',
          rows: 'rooms',
        ),
        isNot(isA<Blocks>()),
      );
    });

    test('too small is only said: one date may stand there', () {
      expect(
        _verdict(_ground(), row: 'cabin', rows: 'rooms'),
        isA<Warns>().having((v) => v.words, 'words', _l10n.sessionTimetableCapacityAboveRoom(1)),
      );
    });

    test('one date is not made an online one', () {
      for (final row in const [onlineRow, noRoomRow]) {
        _blocks(_verdict(_ground(), row: row, rows: 'rooms'), BoardIssue.other, _l10n.sessionTimetableChooseRoom);
      }
      expect(
        _verdict(_ground(), session: _session('mine', room: null), hour: 11, rows: 'rooms'),
        isA<Fits>(),
        reason: 'an online class keeps its row',
      );
    });
  });

  group('a teacher', () {
    test('who gives the class may stand in, one who does not may not, not even once', () {
      expect(_verdict(_ground(), row: 'ben', rows: 'practitioners'), isA<Fits>());
      _blocks(
        _verdict(_ground(), row: 'cleo', rows: 'practitioners'),
        BoardIssue.other,
        _l10n.appointmentReassignNotDelivered('Cleo', 'Yoga'),
      );
    });

    test('outside the usual hours: said, and allowed', () {
      expect(
        _verdict(_ground(), hour: 18),
        isA<Warns>().having((v) => v.words, 'words', _l10n.sessionTimetableOutsideHours('Ana')),
      );
    });
  });

  group('what stands on the calendar', () {
    final timetable = {
      for (final id in const ['draft', 'online', 'off', 'past']) 'entry-$id': _entry(id),
    };
    ClassEntries entries(String? rows, {bool editable = true}) => ClassEntries(
      l10n: _l10n,
      rows: rows,
      colour: CalendarColour.what,
      rooms: _rooms,
      practitioners: _teachers,
      now: _at(13, 10),
      timetable: timetable,
      editable: editable,
      onlineServices: const {'stream'},
    );
    final classes = [
      (session: _session('draft', booked: 3), position: 0),
      (session: _session('online', service: 'stream', room: null, hour: 12), position: null),
      (session: _session('off', hour: 14, state: PlannedSessionState.cancelled), position: null),
      (session: _session('past', day: 12), position: null),
    ];
    final holds = [_hold(forTeacher: 'ana'), _hold(purpose: RoomPurpose.notBookable, from: 18, to: 19)];
    final booked = [RoomBookedSpan(roomId: 'studio', startsAt: _at(19, 8), endsAt: _at(19, 9))];
    List<BoardItem<ClassEntry>> of(String? rows) => entries(rows).of(ahead: classes, holds: holds, booked: booked);

    test('a class says who gives it, where, and how many come; what its row says it does not repeat', () {
      expect(of(null).first.detail, 'Ana · Studio · 3/12');
      expect(of('rooms').first.detail, 'Ana · 3/12');
      expect(of('practitioners').first.detail, 'Studio · 3/12');
      expect(of('rooms')[1].placement.resourceId, onlineRow);
    });

    test('a class of the draft waits, one called off is off, and only one to come is taken in hand', () {
      final [draft, online, off, past, ...] = of(null);
      expect(
        (draft.status, online.status, off.status),
        (ItemStatus.waiting, ItemStatus.confirmed, ItemStatus.cancelled),
      );
      expect(draft.acts, {ItemAct.move, ItemAct.reassign, ItemAct.remove});
      expect([...off.acts, ...past.acts], isEmpty);
      expect(entries(null, editable: false).of(ahead: classes, holds: const [], booked: const []).first.acts, isEmpty);
    });

    test('a class put on the timetable meanwhile stands, and is taken in hand once the timetable is read again', () {
      final [added] = entries(null)
          .of(ahead: [(session: _session('added'), position: null)], holds: const [], booked: const []);
      expect(added.title, 'Yoga');
      expect(added.acts, isEmpty);
    });

    test('rooms held stand by room; by teacher only one held for a teacher; a room booked only by room', () {
      expect(of('rooms').skip(4).map((item) => item.placement.resourceId), ['hall', 'hall', 'studio']);
      expect(of('practitioners').skip(4).map((item) => item.placement.resourceId), ['ana']);
      expect(of('rooms').last.title, _l10n.sessionPlannerRoomBooked);
      expect(of('rooms').last.detail, isEmpty, reason: 'who booked it is not known here');
    });

    test('the rows are what is in use as the business has them, the online one last', () {
      expect(entries('rooms').resources(classes).map((row) => row.id), ['studio', 'hall', 'cabin', onlineRow]);
      expect(entries('practitioners').resources(classes).map((row) => row.title), ['Ana', 'Ben', 'Cleo']);
      expect(entries(null).resources(classes), isEmpty);
    });

    test('a class on site without a room says so and stands in a row of its own, before the online one', () {
      final waiting = [...classes, (session: _session('waiting', room: null, hour: 16), position: null)];
      BoardItem<ClassEntry> shown(String? rows) =>
          entries(rows).of(ahead: waiting, holds: const [], booked: const []).last;
      expect(shown(null).detail, contains(_l10n.sessionNoRoomYet));
      expect(shown(null).detail, isNot(contains(_l10n.sessionPlannerOnline)));
      expect(shown('rooms').placement.resourceId, noRoomRow);
      expect(entries('rooms').resources(waiting).skip(3).map((row) => row.title), [
        _l10n.sessionNoRoomYet,
        _l10n.sessionPlannerOnline,
      ]);
      expect(const ClassFilter(roomId: noRoomRow).keeps(shown('rooms').data), isTrue);
      expect(const ClassFilter(roomId: onlineRow).keeps(shown('rooms').data), isFalse);
    });

    test('the work of a project stands in the row of its project', () {
      final item = CalendarItem(
        kind: CalendarKind.project,
        id: 'work',
        memberId: 'member-1',
        at: _at(19, 9),
        until: _at(19, 11),
        title: 'Draw the plans',
        body: 'New hall',
        link: const ProjectLink('p1'),
      );
      expect(ClassEntries.work([item], _zone).single.placement.resourceId, 'p1');
      expect(
        ClassEntries.projects([item]).single,
        isA<BoardResource>().having((row) => row.title, 'title', 'New hall'),
      );
    });

    test('a filter leaves its class, its teacher or its room, and the rows that can hold it', () {
      List<String> kept(ClassFilter filter) => [
        for (final item in of('rooms'))
          if (filter.keeps(item.data)) item.id.split('-').first,
      ];
      expect(kept(const ClassFilter()), ['draft', 'online', 'off', 'past', 'hold', 'hold', 'booked']);
      expect(kept(const ClassFilter(serviceId: 'yoga')), ['draft', 'off', 'past']);
      expect(kept(const ClassFilter(roomId: onlineRow)), ['online']);
      expect(kept(const ClassFilter(roomId: noRoomRow)), isEmpty);
      expect(kept(const ClassFilter(roomId: 'hall')), ['hold', 'hold']);
      expect(kept(const ClassFilter(practitionerId: 'ana')), ['draft', 'online', 'off', 'past', 'hold']);
      expect(const ClassFilter(roomId: 'hall').keepsRow('rooms', 'studio'), isFalse);
      expect(const ClassFilter(roomId: 'hall').keepsRow('practitioners', 'ana'), isTrue);
    });
  });
}
