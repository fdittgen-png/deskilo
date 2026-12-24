// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who leads a class: the order of the list, the reasons it is refused for, the places of one date, and the timetable in
// memory acting as the server does.
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_leader_refusal.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

const _organiser = LeaderRole.organiser;
const _a = SessionLeader('a'), _b = SessionLeader('b'), _c = SessionLeader('c', role: _organiser);
const _people = [
  SessionPractitioner(id: 'a', displayName: 'A', serviceIds: {'yoga'}),
  SessionPractitioner(id: 'b', displayName: 'B', serviceIds: {'yoga'}),
  SessionPractitioner(id: 'c', displayName: 'C'),
  SessionPractitioner(id: 'd', displayName: 'D', serviceIds: {'yoga'}, retired: true),
];

SessionLeaderRefusal? _judge(List<SessionLeader> l, {int max = 6}) =>
    sessionLeadersRefusal(l, practitioners: _people, serviceId: 'yoga', max: max);

/// The reason and number [action] is refused with.
Future<(SessionLeaderRefusalReason, int)?> _refused(Future<Object?> Function() action) async {
  try {
    await action();
  } on Object catch (e) {
    final r = SessionLeaderRefusal.of(serverErrorDetails(e));
    return r == null ? null : (r.reason, r.count);
  }
  return null;
}

final _tuesday = DateTime(2026, 3, 3);

InMemorySessionTimetable _timetable({List<SessionLeader> leaders = const []}) => InMemorySessionTimetable(
  today: () => DateTime(2026, 3, 2),
  location: () => tz.UTC,
  booked: {
    'e': {_tuesday},
  },
  entries: {
    'ws': [
      TimetableEntry(
        id: 'e',
        serviceId: 'yoga',
        practitionerId: 'a',
        weekday: DateTime.tuesday,
        startMinute: 600,
        durationMinutes: 60,
        capacity: 20,
        validFrom: DateTime(2026),
        leaders: leaders,
      ),
    ],
  },
)
  ..practitioners = ((_) async => _people)
  ..placesBooked = ((_, _) => 12);

void main() {
  test('people are added at the end and change places; a teacher stays first', () {
    final all = const [_a].adding(_b).adding(_c);
    expect(all, [_a, _b, _c]);
    expect(all.moving(0, 1), [_b, _a, _c]);
    expect(all.canMove(2, -1), isTrue);
    expect(all.moving(2, -1).canMove(1, -1), isFalse, reason: 'an organiser does not come first');
    expect(all.moving(2, -1).canMove(0, 1), isFalse, reason: 'nor by the lead stepping back');
    expect(all.canMove(0, -1) || all.canMove(2, 1), isFalse);
    expect(all.without('a'), [_b, _c]);
    expect(const [_a, _c, _b].without('a'), [_b, _c], reason: 'the first teacher takes the lead');
    expect(all.withRole('a', _organiser).first, _b);
    expect(all.ledBy('b'), [_b, _c]);
    expect(const <SessionLeader>[].ledBy('a'), [_a]);
  });

  test('a list is refused for the reason the server names', () {
    expect(_judge(const [_a, _b, _c]), isNull);
    expect(_judge(const [_c, _a])?.reason, SessionLeaderRefusalReason.leadNotTeacher);
    expect(_judge(const [])?.reason, SessionLeaderRefusalReason.leadNotTeacher);
    expect(_judge(const [_a, SessionLeader('a', role: _organiser)])?.reason, SessionLeaderRefusalReason.twice);
    final many = _judge(const [_a, _b, _c], max: 2);
    expect((many?.reason, many?.count), (SessionLeaderRefusalReason.tooMany, 2));
    expect(_judge(const [_a, SessionLeader('d')])?.reason, SessionLeaderRefusalReason.notActive);
    expect(_judge(const [_a, SessionLeader('c')])?.reason, SessionLeaderRefusalReason.service);
  });

  test('the places of a date are judged against those booked', () {
    DatePlaces judge(int? p, {int booked = 12}) => DatePlaces.judge(p, booked: booked, most: 1000);
    expect(judge(null), DatePlaces.outOfRange);
    expect(judge(0, booked: 0), DatePlaces.outOfRange);
    expect(judge(1001), DatePlaces.outOfRange);
    expect(judge(11), DatePlaces.belowBooked);
    expect(judge(12), DatePlaces.full);
    expect(judge(13), DatePlaces.open);
  });

  test('an answer without leaders is the lead alone; a change says only what it carries', () {
    expect(sessionLeadersOf(JsonReader.of(const {'practitioner': 'A'}, context: 't')), isEmpty);
    const alone = EntryLeaders.leadAlone;
    expect(alone('a', capacity: 8).leaders, [_a]);
    expect(alone('a', capacity: 8).maxLeaders, 1);
    expect(const DateRestaffed(practitionerId: 'b').toPayload().containsKey('leaders'), isFalse);
    expect(const DateRestaffed(practitionerId: 'a', own: DateOwn(leaders: [_a, _c])).toPayload(), {
      'kind': 'restaffed',
      'practitioner_id': 'a',
      'room_id': null,
      'leaders': [
        {'practitioner_id': 'a', 'role': 'teacher'},
        {'practitioner_id': 'c', 'role': 'organiser'},
      ],
      'capacity': null,
    });
    expect(const DatePlacesSet(12).toPayload(), {'kind': 'places', 'leaders': null, 'capacity': 12});
    expect(DateOwn.of(JsonReader.of(const {'kind': 'restaffed'}, context: 't')), isNull);
  });

  test('an entry keeps its other leaders when only its practitioner is sent', () async {
    final t = _timetable(leaders: const [_a, _b, _c]);
    final entry = (await t.entries('ws')).single;
    await t.saveEntry('ws', entry.draft, id: 'e', expectedRevision: 1);
    expect((await t.leadersOf('ws', 'e'))!.leaders, [_a, _b, _c]);
  });

  test('one date has its own leaders and places, and goes back to the timetable', () async {
    final t = _timetable(leaders: const [_a, _c]);
    Future<Object?> save(int revision, DateChange? change) =>
        t.saveDate('ws', 'e', expectedRevision: revision, recurrenceDate: _tuesday, change: change);
    await save(1, const DateRestaffed(practitionerId: 'b', own: DateOwn(leaders: [_b, _a], capacity: 12)));
    final own = (await t.leadersOf('ws', 'e', on: _tuesday))!;
    expect(own.leaders, [_a, _c]);
    expect(own.date!.leaders, [_b, _a]);
    expect((own.date!.capacity, own.date!.ownLeaders, own.date!.booked), (12, true, 12));
    // named alone, a practitioner leads the date's others
    await save(2, const DateRestaffed(practitionerId: 'a'));
    expect((await t.leadersOf('ws', 'e', on: _tuesday))!.date!.leaders, [_a]);
    await save(3, null);
    final back = (await t.leadersOf('ws', 'e', on: _tuesday))!.date!;
    expect(back.leaders, [_a, _c]);
    expect((back.capacity, back.ownLeaders, back.ownCapacity), (20, false, false));
    expect(await _refused(() => save(4, const DatePlacesSet(11))), (SessionLeaderRefusalReason.placesBooked, 12));
    expect(
      await _refused(() => save(4, const DateRestaffed(practitionerId: 'c', own: DateOwn(leaders: [SessionLeader('c')])))),
      (SessionLeaderRefusalReason.service, 0),
    );
  });
}
