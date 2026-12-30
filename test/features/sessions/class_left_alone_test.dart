// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class whose usual places or kind of room changed: how many planned times keep the old ones, who of them stays since
// more people are booked than fit, and what the yes brings along. Read and published in the timetable the Demo keeps.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/sessions/application/class_left_alone_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_change_sets.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/data/timetable_session_plan.dart';
import 'package:deskilo/features/sessions/domain/class_left_alone.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const _ws = 'ws-1';

/// Wednesday noon; the class is on Thursdays at 18:00, four weeks ahead.
final _now = DateTime.utc(2026, 9, 2, 10);
final _thursdays = [for (var i = 0; i < 4; i++) DateTime(2026, 9, 3 + 7 * i)];

/// A business with one weekly class of 12 places in the studio, its first two dates booked by 3 and by 11 people.
class _Studio {
  _Studio() {
    timetable = InMemorySessionTimetable(
      today: () => DateTime(2026, 9, 2),
      location: () => zone,
      productWeeksAhead: 4,
      entries: {
        _ws: [
          TimetableEntry(
            id: 'e-1',
            serviceId: 'yoga',
            practitionerId: 't-1',
            weekday: DateTime.thursday,
            startMinute: 18 * 60,
            durationMinutes: 60,
            capacity: 12,
            validFrom: DateTime(2026, 8, 6),
            roomId: 'studio',
          ),
        ],
      },
    )..placesBooked = (_, date) => taken[date] ?? 0;
    timetable.booked['e-1'] = {...taken.keys};
    drafts = _Drafts(timetable);
    commands = ClassLeftAloneCommands(
      sessions: TimetableSessionPlan(
        timetable: timetable,
        location: () => zone,
        serviceName: (_, _) async => 'Yoga',
        dateChanges: timetable.dateChangesOf,
        bookedDates: (id) => {...?timetable.booked[id]},
        placesTakenOn: timetable.placesTaken,
      ),
      timetable: timetable,
      resources: InMemorySessionResources(
        offered: (_, _) async => true,
        rooms: {
          _ws: const [
            SessionRoom(id: 'studio', name: 'Studio', capacity: 20, kind: 'Studio'),
            SessionRoom(id: 'hall', name: 'Hall', capacity: 30, kind: 'Hall'),
          ],
        },
      ),
      drafts: drafts,
      now: () => _now,
    );
  }

  final zone = tz.getLocation('Europe/Paris');
  final taken = {_thursdays[0]: 3, _thursdays[1]: 11};
  late final InMemorySessionTimetable timetable;
  late final _Drafts drafts;
  late final ClassLeftAloneCommands commands;
  late final calendar = WorkspaceCalendar(
    timezone: 'Europe/Paris',
    openWeekdays: const [1, 2, 3, 4, 5, 6],
    workHours: WorkHours.defaults,
    closures: const [],
  );

  /// The places of each Thursday, as the timetable gives them now.
  Future<List<int>> places() async {
    final entry = (await timetable.entries(_ws)).single, own = timetable.dateChangesOf('e-1');
    return [for (final d in _thursdays) own[d]?.own?.capacity ?? entry.capacity];
  }
}

/// The planner's drafts; [before] runs once ahead of the next publication, and [losesAnswer] swallows its answer.
class _Drafts extends InMemorySessionChangeSets {
  _Drafts(super._timetable);

  Future<void> Function()? before;
  bool losesAnswer = false;
  int publications = 0;

  @override
  Future<PlanPublished> publish(String workspaceId, {required String id, required int revision, required String requestId}) async {
    publications++;
    final first = before;
    before = null;
    await first?.call();
    final answer = await super.publish(workspaceId, id: id, revision: revision, requestId: requestId);
    if (!losesAnswer) return answer;
    losesAnswer = false;
    throw const PostgrestException(message: 'gateway timeout', code: '504');
  }
}

void main() {
  setUpAll(tzdata.initializeTimeZones);
  const fewer = ClassChange(serviceId: 'yoga', placesBefore: 12, placesNow: 8);

  test('a change says something only for places or a room that planned times can follow', () {
    ClassChange? of({int? before = 12, int? now = 12, String kind = 'Studio'}) =>
        ClassChange.between('yoga', placesBefore: before, placesNow: now, roomKindBefore: 'Studio', roomKindNow: kind);
    expect(of(), isNull);
    expect(of(kind: ' studio '), isNull);
    expect(of(kind: ''), isNull);
    expect(of(now: null), isNull);
    expect(of(before: null), isNull);
    expect(of(now: 8)?.placesNow, 8);
    expect(of(kind: 'Hall')?.roomKindNow, 'Hall');
  });

  test('fewer places: all times are counted, the one with more bookings is named and stays, the others follow', () async {
    final studio = _Studio();
    final (:left, rooms: _) = await studio.commands.read(_ws, fewer, studio.calendar);
    expect(left.times, hasLength(4));
    expect([for (final s in left.staying) s.recurrenceDate], [_thursdays[1]]);
    expect(await studio.places(), [12, 12, 12, 12], reason: 'reading changes nothing');

    final done = await studio.commands.follow(_ws, fewer, studio.calendar);
    expect((done.followed, done.refusal, done.lost, done.stands), (3, null, false, false));
    expect(await studio.drafts.draft(_ws), isNull);
    final after = (await studio.commands.read(_ws, fewer, studio.calendar)).left;
    expect([for (final s in after.times) s.recurrenceDate], [_thursdays[1]]);

    // the same press again finds nothing to publish
    expect((await studio.commands.follow(_ws, fewer, studio.calendar)).followed, 0);
    expect(studio.drafts.publications, 1);
  });

  test('another kind of room: the times go to the room chosen, with the people booked', () async {
    final studio = _Studio();
    const hall = ClassChange(serviceId: 'yoga', roomKindNow: 'Hall');
    final (:left, :rooms) = await studio.commands.read(_ws, hall, studio.calendar);
    expect((left.times.length, left.staying.length, left.changes.length), (4, 0, 0), reason: 'no room chosen yet');
    expect([for (final r in rooms) r.id], ['hall']);

    expect((await studio.commands.follow(_ws, hall, studio.calendar, roomId: 'hall')).followed, 4);
    expect((await studio.timetable.entries(_ws)).single.roomId, 'hall');
    expect((await studio.commands.read(_ws, hall, studio.calendar)).left.times, isEmpty);
  });

  test('places and room together: a time with more bookings keeps both', () async {
    final studio = _Studio();
    const both = ClassChange(serviceId: 'yoga', placesBefore: 12, placesNow: 8, roomKindNow: 'Hall');
    expect((await studio.commands.follow(_ws, both, studio.calendar, roomId: 'hall')).followed, 3);
    final left = (await studio.commands.read(_ws, both, studio.calendar)).left.times;
    expect([for (final s in left) (s.recurrenceDate, s.capacity, s.roomId)], [(_thursdays[1], 12, 'studio')]);
  });

  test('refused since somebody changed the timetable: nothing changes, and the planner keeps the draft it had', () async {
    final studio = _Studio();
    final entry = (await studio.timetable.entries(_ws)).single;
    final mine = await studio.drafts.save(_ws, [
      EntryPlanned(entry.draft.copyWith(capacity: 5), entryId: entry.id, expectedRevision: entry.revision),
    ]);
    studio.drafts.before = () =>
        studio.timetable.saveEntry(_ws, entry.draft, id: entry.id, expectedRevision: entry.revision).then((_) {});
    final refused = await studio.commands.follow(_ws, fewer, studio.calendar);
    expect((refused.followed, refused.refusal?.code, refused.lost, refused.stands), (0, DkCode.dko05, false, false));
    expect(await studio.places(), [12, 12, 12, 12]);
    expect((await studio.drafts.draft(_ws))?.id, mine.id);

    expect((await studio.commands.follow(_ws, fewer, studio.calendar)).followed, 3, reason: 'read anew, it goes through');
  });

  test('an answer lost on the way: the same press asks for the same publication', () async {
    final studio = _Studio();
    studio.drafts.losesAnswer = true;
    final lost = await studio.commands.follow(_ws, fewer, studio.calendar);
    expect((lost.lost, lost.stands), (true, true));
    final revision = (await studio.timetable.entries(_ws)).single.revision;
    expect((await studio.commands.follow(_ws, fewer, studio.calendar)).followed, 3);
    expect((await studio.timetable.entries(_ws)).single.revision, revision, reason: 'nothing is changed twice');
  });
}
