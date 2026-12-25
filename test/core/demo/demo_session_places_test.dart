// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo refuses what the server refuses: in Studio Brighton a class outside the rooms or the teachers of its activity is
// not saved, and the free times and the reassignment of a private lesson follow the activity and the engagement it is
// given under. What the sheets saved counts at once, and taken away it counts no more.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

const _ws = demoStudioSpaceId;
const _lesson = 'demo-appointment-brighton-emil-lesson';
const _dalia = 'demo-studio-dalia', _emil = 'demo-studio-emil';
const _roomA = 'demo-studio-room-a', _treatment = 'demo-studio-room-treatment';

void main() {
  late ProviderContainer c;
  late DemoMoney money;
  late DateTime today;
  var made = 0;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final fixture = DemoFixture.build()..revealStudio();
    money = fixture.space(DemoSpaceKey.studio).money;
    c = ProviderContainer(overrides: demoOverrides(fixture), retry: (_, _) => null);
    addTearDown(c.dispose);
    c
      ..listen(myPermissionsProvider, (_, _) {})
      ..listen(myMemberProvider, (_, _) {})
      ..listen(enabledFeaturesSyncProvider, (_, _) {})
      ..listen(sessionTimetableRepositoryProvider, (_, _) {})
      ..listen(appointmentPortProvider, (_, _) {});
    await pumpEventQueue();
    await c.read(activeWorkspaceIdProvider.notifier).select(_ws);
    await pumpEventQueue();
    today = tz.TZDateTime.from(money.clock(), demoClassesOf(money).zone);
  });

  /// Puts [serviceId] into an activity that names [rooms] and [people].
  Future<void> activity(String serviceId, {List<String> rooms = const [], List<String> people = const []}) async {
    final saved = await c.read(serviceCategoryRepositoryProvider).save(
      _ws,
      label: 'Activity ${++made} of $serviceId',
      activity: {'room_ids': rooms, 'practitioner_ids': people},
      requestId: 'activity-$made',
    );
    final at = money.services.indexWhere((s) => s.id == serviceId);
    money.services[at] = money.services[at].copyWith(categoryId: saved.id);
  }

  /// Gives every engagement of [who] these [rooms] alone.
  void engage(String who, Set<String> rooms) {
    final all = c.read(practitionerEngagementReaderProvider) as InMemoryPractitionerEngagements;
    final theirs = [for (final e in all.held(_ws)) if (e.practitionerId == who) e];
    expect(theirs, isNotEmpty);
    all.apply(_ws, who, EngagementChanges(placed: {for (final e in theirs) e.id: EngagementPlaceChange(roomIds: rooms)}));
  }

  /// Who has a free time for the private lesson in the days that can be booked.
  Future<Set<String?>> givers() async => {
    for (var i = 1; i < 7; i++)
      for (final t in await c.read(appointmentPortProvider).freeTimes(
        _ws,
        serviceId: demoBrightonPrivateLessonId,
        day: DateTime(today.year, today.month, today.day + i),
      ))
        t.practitionerId,
  };

  /// What [call] was refused with.
  Future<PostgrestException> refused(Future<Object?> call) async {
    try {
      await call;
    } on PostgrestException catch (e) {
      return e;
    }
    fail('it was not refused');
  }

  test('a class is not saved outside the rooms and the teachers of its activity', () async {
    final timetable = c.read(sessionTimetableRepositoryProvider);
    final entry = (await timetable.entries(_ws)).firstWhere((e) => e.course == null && e.roomId != null);
    final other = entry.roomId == _roomA ? _treatment : _roomA;
    Future<Object?> save(String? room, String who) => timetable.saveEntry(
      _ws,
      TimetableEntryDraft(
        serviceId: entry.serviceId,
        practitionerId: who,
        roomId: room,
        weekday: entry.weekday,
        startMinute: entry.startMinute,
        durationMinutes: entry.durationMinutes,
        capacity: entry.capacity,
        validFrom: entry.validFrom,
      ),
      id: entry.id,
      expectedRevision: entry.revision,
    );
    await activity(entry.serviceId, rooms: [entry.roomId!], people: [entry.practitionerId]);
    final room = await refused(save(other, entry.practitionerId));
    expect((room.code, room.details), (DkCode.dko02, 'room_activity'));
    final who = await refused(save(entry.roomId, entry.practitionerId == _dalia ? _emil : _dalia));
    expect((who.code, who.details), (DkCode.dko02, 'practitioner_activity'));
    await save(entry.roomId, entry.practitionerId);
  });

  test('one date of a class is not moved outside its activity, and a teacher beside the lead is of it too', () async {
    final timetable = c.read(sessionTimetableRepositoryProvider) as InMemorySessionTimetable;
    final everybody = await c.read(sessionResourceRepositoryProvider).practitioners(_ws);
    SessionPractitioner? besides(TimetableEntry e) =>
        everybody.where((p) => p.id != e.practitionerId && p.serviceIds.contains(e.serviceId)).firstOrNull;
    final entry = (await timetable.entries(_ws))
        .firstWhere((e) => e.course == null && e.roomId != null && besides(e) != null);
    final other = entry.roomId == _roomA ? _treatment : _roomA;
    final next = DateTime(today.year, today.month, today.day + 7 + (entry.weekday - today.weekday) % 7);
    Future<int> move({String? room, List<SessionLeader>? leaders}) => timetable.saveDate(
      _ws,
      entry.id,
      expectedRevision: entry.revision,
      recurrenceDate: next,
      change: DateMoved(
        date: next,
        startMinute: entry.startMinute,
        roomId: room,
        own: leaders == null ? null : DateOwn(leaders: leaders),
      ),
    );
    await activity(entry.serviceId, rooms: [entry.roomId!], people: [entry.practitionerId]);
    final room = await refused(move(room: other));
    expect((room.code, room.details), (DkCode.dko02, 'room_activity'));
    final beside = await refused(
      move(leaders: [SessionLeader(entry.practitionerId), SessionLeader(besides(entry)!.id)]),
    );
    expect('${beside.details}', contains('leader_activity'));
    expect(await move(), entry.revision + 1, reason: 'the date as its class stands is not asked');
  });

  test('the free times of a lesson are those of the teachers and the rooms of its activity', () async {
    expect(await givers(), contains(_emil));
    await activity(demoBrightonPrivateLessonId, people: [_dalia]);
    expect(await givers(), isNot(contains(_emil)));
    await activity(demoBrightonPrivateLessonId, rooms: [_treatment]);
    expect(await givers(), isEmpty, reason: 'the lesson is given in a studio, its activity names the treatment room');
  });

  test('an engagement for another room leaves no free time and takes no lesson over', () async {
    expect(await givers(), contains(_dalia));
    engage(_dalia, {_treatment});
    expect(await givers(), isNot(contains(_dalia)));
    final no = await refused(
      c.read(appointmentReassignPortProvider).reassign(_ws, requestId: 'r', sessionId: _lesson, practitionerId: _dalia),
    );
    expect('${no.details}', contains(SessionBookingRefusal.noRoom.wire));
    engage(_dalia, const {});
    expect(await givers(), contains(_dalia), reason: 'none named is every room again');
  });
}
