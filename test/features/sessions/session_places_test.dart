// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where and by whom a service is given, for sessions kept in memory (the Demo's): the activity's teachers and rooms and the
// engagement's rooms refuse with the server's own reasons, and an engagement's week stands in for its practitioner's.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_places.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' show InMemorySessionTimetable;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const _monday = (weekday: 1, startMinute: 540, endMinute: 720);
const _evening = (weekday: 1, startMinute: 1080, endMinute: 1200);
const _ana = SessionPractitioner(id: 'ana', displayName: 'Ana', serviceIds: {'yoga'}, hours: [_monday]);

/// An engagement of Ana for [rooms], with [hours] of its own.
PractitionerEngagement _engaged(String id, {Set<String> rooms = const {}, List<WeeklyHours> hours = const []}) =>
    PractitionerEngagement(
      id: id,
      practitionerId: 'ana',
      kind: EngagementKind.owner,
      validFrom: DateTime(2026),
      roomIds: rooms,
      hours: hours,
    );

void main() {
  final day = DateTime(2026, 6);
  ActivityPlaces activity = (roomIds: const {}, practitionerIds: const {});
  var engagements = <PractitionerEngagement>[];
  final places = SessionPlaces(activityOf: (_, _) => activity, engagementsOf: (_, _) => engagements);
  String? refusal(String who, String? room) =>
      places.refusal('ws', serviceId: 'yoga', practitionerId: who, roomId: room, day: day);

  setUp(() {
    activity = (roomIds: const {}, practitionerIds: const {});
    engagements = [];
  });

  test('nothing named allows every room and everybody', () => expect(refusal('ana', 'blue'), isNull));

  test('the teacher comes before the room, and the room of the activity before that of the engagement', () {
    activity = (roomIds: const {'blue'}, practitionerIds: const {'ana'});
    engagements = [_engaged('e', rooms: {'green'})];
    expect(refusal('ben', 'green'), 'practitioner_activity');
    expect(refusal('ana', 'green'), 'room_activity');
    expect(refusal('ana', 'blue'), 'room_engagement');
    expect(refusal('ana', null), isNull);
  });

  test('one engagement that takes the room is enough', () {
    engagements = [_engaged('a', rooms: {'green'}), _engaged('b', rooms: {'blue'})];
    expect(refusal('ana', 'blue'), isNull);
    expect(refusal('ana', 'red'), 'room_engagement');
  });

  test('an engagement works its own week, one without works the practitioner\'s', () {
    expect(places.worked('ws', _ana, 'yoga', day).single.span, _monday);
    engagements = [_engaged('a', hours: [_evening]), _engaged('b')];
    expect(
      [for (final w in places.worked('ws', _ana, 'yoga', day)) (w.under?.id, w.span)],
      [('a', _evening), ('b', _monday)],
    );
  });

  test('a class is refused where it may not be given, kept when it stands already', () async {
    tzdata.initializeTimeZones();
    final timetable = InMemorySessionTimetable(today: () => day, location: () => tz.UTC)..places = places;
    TimetableEntryDraft draft({String room = 'blue', List<SessionLeader>? leaders, int capacity = 8}) => TimetableEntryDraft(
      serviceId: 'yoga',
      practitionerId: 'ana',
      roomId: room,
      weekday: 1,
      startMinute: 600,
      durationMinutes: 60,
      capacity: capacity,
      validFrom: day,
      leaders: leaders,
    );
    Matcher refused(String code, String detail) => throwsA(
      isA<PostgrestException>().having((e) => e.code, 'code', code).having((e) => '${e.details}', 'details', contains(detail)),
    );
    final made = await timetable.saveEntry('ws', draft());
    activity = (roomIds: const {'green'}, practitionerIds: const {'ana'});
    await expectLater(timetable.saveEntry('ws', draft()), refused(DkCode.dko02, 'room_activity'));
    await expectLater(
      timetable.saveEntry('ws', draft(room: 'green', leaders: const [SessionLeader('ana'), SessionLeader('ben')])),
      refused(DkCode.dko01, 'leader_activity'),
    );
    expect(await timetable.entries('ws'), hasLength(1));
    final kept = await timetable.saveEntry('ws', draft(capacity: 9), id: made.entryId, expectedRevision: made.revision);
    await expectLater(
      timetable.saveEntry('ws', draft(room: 'red'), id: made.entryId, expectedRevision: kept.revision),
      refused(DkCode.dko02, 'room_activity'),
    );
  });
}
