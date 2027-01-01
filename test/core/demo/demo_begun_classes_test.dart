// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo leaves a class that has begun as it is, as the server does: published with people booked and any answer for
// them, refused as a date of its own, called off by hand in the evening.
import 'package:deskilo/features/sessions/data/in_memory_session_change_sets.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/data/timetable_session_plan.dart';
import 'package:deskilo/features/sessions/domain/class_begun.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_date_statement.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Tuesday 19 May 2026 and the Tuesday after it; yoga is given on Tuesdays at 10:00.
final _today = DateTime(2026, 5, 19), _next = DateTime(2026, 5, 26);

TimetableEntry _entry({int revision = 1}) => TimetableEntry(
  id: 'yoga',
  serviceId: 'service-yoga',
  practitionerId: 'ana',
  roomId: 'studio',
  weekday: DateTime.tuesday,
  startMinute: 600,
  durationMinutes: 60,
  capacity: 12,
  validFrom: DateTime(2026, 5, 5),
  revision: revision,
);

/// A business in [zone] with yoga booked on both Tuesdays, when it is [hour] there today.
class _Business {
  _Business(int hour, {String zone = 'Europe/Paris', bool booked = true}) : place = tz.getLocation(zone) {
    now = tz.TZDateTime(place, 2026, 5, 19, hour);
    timetable = InMemorySessionTimetable(
      today: () => now,
      location: () => place,
      entries: {'w': [_entry()]},
      booked: {if (booked) 'yoga': {_today, _next}},
    );
    drafts = InMemorySessionChangeSets(timetable);
  }

  final tz.Location place;
  late DateTime now;
  late final InMemorySessionTimetable timetable;
  late final InMemorySessionChangeSets drafts;
  int _requests = 0;

  Future<PlanPublished> publish(List<PlanChange> changes) async {
    final draft = await drafts.save('w', changes);
    return drafts.publish('w', id: draft.id, revision: draft.revision, requestId: 'r${_requests++}');
  }

  /// The classes of these two weeks, each with its day and hour.
  Future<List<String>> week() async => [
    for (final session in await TimetableSessionPlan(
      timetable: timetable,
      location: () => place,
      serviceName: (_, id) async => id,
      dateChanges: timetable.dateChangesOf,
      given: timetable.given.of,
    ).sessions('w', from: tz.TZDateTime(place, 2026, 5, 18), to: tz.TZDateTime(place, 2026, 6)))
      if (tz.TZDateTime.from(session.startsAt, place) case final wall) '${wall.day} ${wall.hour}',
  ];
}

EntryPlanned _change({int minute = 600, int weekday = DateTime.tuesday, bool retired = false, BookedAnswer booked = BookedAnswer.keep}) =>
    EntryPlanned(
      _entry().draft.copyWith(
        slot: (weekday: weekday, startMinute: minute, durationMinutes: 60, practitionerId: 'ana', roomId: 'studio'),
        retired: retired,
      ),
      entryId: 'yoga',
      expectedRevision: 1,
      booked: booked,
    );

DatePlanned _date(DateChange? change, {BookedAnswer booked = BookedAnswer.keep}) =>
    DatePlanned(entryId: 'yoga', expectedRevision: 1, recurrenceDate: _today, change: change, booked: booked);

List<(String?, BegunReason)> _begun(PlanPublished published) => [
  for (final one in published.begun) (one.sessionId, one.reason),
];

Matcher _refused(String detail, {String hint = 'item:1'}) => throwsA(
  isA<PostgrestException>().having((e) => (e.code, e.details, e.hint), 'refusal', ('DKO01', detail, hint)),
);

void main() {
  setUpAll(tzdata.initializeTimeZones);

  for (final booked in [BookedAnswer.keep, BookedAnswer.move, BookedAnswer.cancel]) {
    test('a class that has begun stays with its people under another hour, booked: ${booked.name}', () async {
      final business = _Business(10);
      final published = await business.publish([_change(minute: 1080, booked: booked)]);
      expect(await business.week(), ['19 10', '26 18']);
      expect(_begun(published), [('yoga@2026-05-19', BegunReason.hasBegun)]);
      expect(business.timetable.booked['yoga'], contains(_today));
      final told = [...published.kept, ...published.moved, ...published.calledOff];
      expect(told.map((one) => one.sessionId), ['yoga@2026-05-26']);
    });
  }

  test('taken off the timetable, or put on another weekday, today stays and later dates go', () async {
    for (final (change, week) in [
      (_change(retired: true, booked: BookedAnswer.cancel), ['19 10']),
      (_change(weekday: DateTime.wednesday, booked: BookedAnswer.cancel), ['19 10', '20 10', '27 10']),
    ]) {
      final business = _Business(12), published = await business.publish([change]);
      expect(await business.week(), week);
      expect(_begun(published), [('yoga@2026-05-19', BegunReason.hasBegun)]);
    }
  });

  test('a class an hour ahead follows; one to come is not moved to an hour that is over', () async {
    final ahead = _Business(9), followed = await ahead.publish([_change(minute: 1080, booked: BookedAnswer.move)]);
    expect(await ahead.week(), ['19 18', '26 18']);
    expect((followed.begun.length, followed.moved.length), (0, 2));
    final early = _Business(9), stayed = await early.publish([_change(minute: 480, booked: BookedAnswer.move)]);
    expect(await early.week(), ['19 10', '26 8']);
    expect(_begun(stayed), [('yoga@2026-05-19', BegunReason.hourOver)]);
    expect(stayed.moved, hasLength(1));
  });

  test('a change that leaves today the same names nothing', () async {
    expect((await _Business(12).publish([_change()])).begun, isEmpty);
  });

  test('a change from next week on leaves today alone and says nothing of it', () async {
    final business = _Business(12), change = _change(minute: 1080);
    final published = await business.publish([
      EntryPlanned(change.entry, entryId: 'yoga', expectedRevision: 1, from: _next, booked: BookedAnswer.move),
    ]);
    expect(await business.week(), ['19 10', '26 18']);
    expect(published.begun, isEmpty);
  });

  test('no class is made at an hour that is over for a new entry, and that is said once', () async {
    final business = _Business(12);
    final fresh = _entry().draft.copyWith(
      slot: (weekday: DateTime.tuesday, startMinute: 480, durationMinutes: 60, practitionerId: 'ben', roomId: 'hall'),
      validFrom: _today,
    );
    final published = await business.publish([EntryPlanned(fresh)]);
    expect(await business.week(), ['19 10', '26 8', '26 10']);
    expect(_begun(published), [(null, BegunReason.hourOver)]);
  });

  test('one date that has begun, or whose new hour is over, is refused with the whole draft', () async {
    final moved = DateMoved(date: _next, startMinute: 900);
    final evening = _Business(20);
    for (final change in [moved, const DateRestaffed(practitionerId: 'ben'), null]) {
      await expectLater(evening.publish([_date(change)]), _refused('class_begun'));
    }
    final morning = _Business(9);
    await expectLater(
      morning.publish([_change(minute: 1080), _date(DateMoved(date: _today, startMinute: 480))]),
      _refused('hour_over', hint: 'item:2'),
    );
    // nothing of the draft was applied, and the next one goes through
    expect(await morning.week(), ['19 10', '26 10']);
    expect((await morning.publish([_change(minute: 1080)])).applied, 1);
  });

  test('in the evening the date is called off by hand, and its people are let go', () async {
    final business = _Business(20);
    final published = await business.publish([_date(const DateCancelled(), booked: BookedAnswer.cancel)]);
    expect(await business.week(), ['26 10']);
    expect((published.calledOff.length, published.begun.length), (1, 0));
    expect(business.timetable.booked['yoga'], {_next});
  });

  test('the hour of the business decides, not that of the device', () async {
    final business = _Business(10, zone: 'Pacific/Auckland');
    expect(business.now.toUtc().day, 18);
    await business.publish([_change(minute: 1080)]);
    expect(await business.week(), contains('19 10'));
  });
}
