// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One timetable for every page of the Demo's classes: in the reference business and in Studio Brighton the planner, the
// classes people book, the rosters and Me name the same sessions, whatever zone the device keeps.
import 'package:deskilo/core/calendar/class_role.dart';
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/demo_me_calendar.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart';
import 'package:deskilo/core/demo/seed/demo_course_features.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_leaders.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart' show TimetableEntryDraft;
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/demo_classes.dart';

/// What a page says of one session, in the business's own words.
typedef _Said = ({String wall, String room, String teacher, String leaders, int places, bool booked});

/// One business of the Demo as its pages read it.
class _Business {
  _Business(this.fixture, this.key) : money = fixture.space(key).money {
    rosters = DemoClassRosters(week.book, week.book.courses!,
        currency: 'EUR', nameOf: (id) => id, practitioners: demoSessionPractitioners[key.id]!);
  }

  final DemoFixture fixture;
  final DemoSpaceKey key;
  final DemoMoney money;
  late final DemoClassRosters rosters;

  DemoClassWeek get week => demoClassesOf(money);
  DateTime get now => money.clock();
  DateTime get to => now.add(const Duration(days: 15));

  String wall(DateTime at) => tz.TZDateTime.from(at, week.zone).toString().substring(0, 16);
  String room(String? id) => demoSessionRooms[key.id]!.where((r) => r.id == id).firstOrNull?.name ?? '';

  static String led(Iterable<SessionLeader> l) => l.length < 2 ? '' : l.map((x) => '${x.practitionerId}:${x.role.wire}').join(',');

  /// An appointment has no roster: the person who has it is the only one.
  bool _isAppointment(String id) => week.book.sessionOf(id)?.appointment ?? false;

  /// The course is booked whole under its own dates; its evenings are compared apart.
  Future<List<PlannedSession>> planned() async {
    final courses = {for (final e in await week.timetable.entries(key.id)) if (e.course != null) e.id};
    return [
      for (final s in await week.plan.sessions(key.id, from: now, to: to))
        if (!courses.contains(s.entryId) && !_isAppointment(s.id)) s,
    ];
  }

  Future<Map<String, _Said>> planner() async => {
    for (final s in await planned())
      s.id: (wall: wall(s.startsAt), room: room(s.roomId), teacher: s.practitionerId, leaders: led(s.leaders),
          places: s.capacity, booked: s.booked > 0),
  };

  Future<Map<String, _Said>> classes() async => {
    for (final s in await week.book.upcoming(key.id, from: now, to: to))
      if (s.courseSeriesId == null && !s.appointment)
        s.id: (wall: wall(s.startsAt), room: s.roomName, teacher: s.practitionerId, leaders: led(s.leaders),
            places: s.capacity, booked: s.taken > 0),
  };

  Map<String, _Said> roster() => {
    for (final s in rosters.rosters)
      if (week.book.sessionOf(s.sessionId)?.courseSeriesId == null && !s.startsAt.isBefore(now) && s.startsAt.isBefore(to))
        s.sessionId: (wall: wall(s.startsAt), room: s.room ?? '', teacher: s.leaders.first.practitionerId, leaders: led(s.leaders),
            places: s.capacity, booked: s.places.isNotEmpty),
  };
}

void main() {
  _Business at(DemoSpaceKey key) => _Business(DemoFixture.build()..revealStudio(), key);

  for (final key in const [DemoSpaceKey.home, DemoSpaceKey.studio]) {
    group(key.label, () {
      test('the planner, the classes and the rosters name the same sessions', () async {
        final business = at(key);
        final planner = await business.planner();
        expect(planner, isNotEmpty);
        expect(await business.classes(), planner);
        expect(business.roster(), planner);
        // and the rosters have as many people as the classes have places taken
        for (final s in business.rosters.rosters) {
          if (business.week.book.sessionOf(s.sessionId) case final held? when planner.containsKey(s.sessionId)) {
            expect(s.places.length, held.taken, reason: s.sessionId);
          }
        }
      });

      test('who reads before the first walk reads the classes the walk makes', () async {
        final week = at(key).week;
        String said(({BookableSession session, bool off}) c) => [
          c.session.id, c.session.serviceName, c.session.startsAt, c.session.endsAt, c.session.roomName,
          c.session.practitionerId, c.session.capacity, c.session.level, c.session.join, _Business.led(c.session.leaders), c.off,
        ].join(' ');
        final walked = {for (final c in await week.classes()) said(c)};
        final first = {for (final c in week.starting()) said(c)};
        expect(first, isNotEmpty);
        // a date moved to another day is there from the first look, on its new day
        expect(first, walked);
      });

      test('every teacher gives the service and works then, no class is larger than its room, nothing overlaps', () async {
        final business = at(key);
        final all = await business.week.plan.sessions(key.id, from: business.now.subtract(const Duration(hours: 4)), to: business.to);
        final people = {for (final p in demoSessionPractitioners[key.id]!) p.id: p};
        for (final s in all) {
          final p = people[s.practitionerId]!;
          expect(p.serviceIds, contains(s.serviceId), reason: s.id);
          final from = tz.TZDateTime.from(s.startsAt, business.week.zone);
          final start = from.hour * 60 + from.minute, end = start + s.endsAt.difference(s.startsAt).inMinutes;
          expect(p.hours.any((h) => h.weekday == from.weekday && h.startMinute <= start && end <= h.endMinute), isTrue,
              reason: '${s.id} $from');
          final room = demoSessionRooms[key.id]!.singleWhere((r) => r.id == s.roomId);
          expect(s.capacity, lessThanOrEqualTo(room.capacity), reason: s.id);
          for (final o in all) {
            if (o.id == s.id || !o.startsAt.isBefore(s.endsAt) || !s.startsAt.isBefore(o.endsAt)) continue;
            expect((o.roomId, o.practitionerId), isNot(anyOf((s.roomId, o.practitionerId), (o.roomId, s.practitionerId))),
                reason: '${s.id} and ${o.id}');
          }
        }
      });

      test('a class added can be booked, a date moved or cancelled is so on every page', () async {
        final business = at(key);
        final week = business.week;
        final first = (await business.planned()).firstWhere((s) => s.startsAt.isAfter(business.now.add(const Duration(days: 1))));
        final entry = (await week.timetable.entries(key.id)).singleWhere((e) => e.id == first.entryId);
        final date = first.recurrenceDate!;
        final saved = await week.timetable.saveEntry(key.id, TimetableEntryDraft(
          serviceId: entry.serviceId, practitionerId: entry.practitionerId, roomId: entry.roomId, weekday: entry.weekday,
          startMinute: 20 * 60, durationMinutes: 45, capacity: 5, validFrom: date, validUntil: date,
        ));
        final added = demoSessionIdOf(saved.entryId, date);
        // whoever books it opened the classes first
        expect(await business.classes(), contains(added));
        final booked = await week.book.book(key.id, requestId: 'r1', sessionId: added, memberId: 'someone');
        expect(booked.state, SessionBookingState.booked);
        expect((await business.planner())[added]!.booked, isTrue);
        expect(business.roster()[added]!.booked, isTrue);

        final moved = await week.timetable.saveDate(key.id, entry.id,
            expectedRevision: entry.revision, recurrenceDate: date, change: DateMoved(date: date, startMinute: 21 * 60));
        expect((await business.classes())[first.id]!.wall, endsWith('21:00'));
        expect(await business.classes(), await business.planner());
        await week.timetable.saveDate(key.id, entry.id,
            expectedRevision: moved, recurrenceDate: date, change: const DateCancelled());
        expect((await business.planner()).keys, isNot(contains(first.id)));
        expect((await business.classes()).keys, isNot(contains(first.id)));
        expect(business.roster().keys, isNot(contains(first.id)));
        await expectLater(week.book.book(key.id, requestId: 'r2', sessionId: first.id, memberId: 'someone'), throwsException);
      });

      test('a closed day has no class', () async {
        final business = at(key);
        final closed = business.week.closedDays!().first;
        final from = DateTime.utc(closed.year, closed.month, closed.day - 1), to = DateTime.utc(closed.year, closed.month, closed.day + 2);
        final day = closed.toIso8601String().substring(0, 10);
        final planned = await business.week.plan.sessions(key.id, from: from, to: to);
        final offered = await business.week.book.upcoming(key.id, from: from, to: to);
        expect([for (final s in planned) business.wall(s.startsAt)].where((w) => w.startsWith(day)), isEmpty);
        expect([for (final s in offered) business.wall(s.startsAt)].where((w) => w.startsWith(day)), isEmpty);
      });
    });
  }

  test('the person of the Demo has each state once, and the class called off is a cancelled date', () async {
    final business = at(DemoSpaceKey.home);
    final mine = await business.week.book.bookingsOf(demoFirstSpaceId, 'member-1');
    expect([for (final b in mine) (b.state, b.cancelledLate)], unorderedEquals([
      (SessionBookingState.booked, false), (SessionBookingState.waiting, false), (SessionBookingState.booked, false),
      (SessionBookingState.cancelled, false), (SessionBookingState.cancelled, true),
    ]));
    final off = demoClassCalledOff(demoDateOf(business.now));
    expect(business.week.timetable.dateChangesOf(off.entryId)[off.date], isA<DateCancelled>());
    expect(mine.map((b) => b.sessionId), contains(off.sessionId));
  });

  test('every session a notice of the Demo names is one of its classes, at the same time', () async {
    final business = at(DemoSpaceKey.home);
    final book = business.week.book;
    await book.refresh();
    final told = {
      for (final e in business.fixture.events.events)
        if (e.workspaceId == demoFirstSpaceId)
          if (e.payload['session_id'] case final String id) (e.type, id, e.payload['starts_at'], e.payload['ends_at']),
    };
    expect({for (final t in told) t.$1}, containsAll([
      EventType.sessionBooked, EventType.sessionPlaceOffered, EventType.sessionCalledOff, EventType.sessionCancelledLate,
      EventType.sessionSubstitute,
    ]));
    for (final (type, id, starts, ends) in told) {
      final s = book.sessionOf(id);
      expect(s, isNotNull, reason: '$type $id');
      expect((starts, ends), (s!.startsAt.toIso8601String(), s.endsAt.toIso8601String()), reason: '$type $id');
      // the one called off is kept for its bookings and no longer offered
      expect(book.isOffered(id), type != EventType.sessionCalledOff, reason: '$type $id');
    }
  });

  test('a class is under way, with its people, and Advanced inversions is the studio class on request', () async {
    final home = at(DemoSpaceKey.home);
    await home.week.book.refresh();
    final under = home.rosters.rosters.where((s) => !s.startsAt.isAfter(home.now) && s.endsAt.isAfter(home.now)).single;
    expect((under.service, under.practitioner), ('Yoga flow', 'Inès Morel'));
    expect(under.places.map((p) => p.state), [RosterPlaceState.attended, RosterPlaceState.noShow, RosterPlaceState.booked]);
    expect(home.week.book.onRequest, isEmpty);
    final studio = at(DemoSpaceKey.studio);
    await studio.week.book.refresh();
    final asked = studio.week.book.sessionOf(demoInversionsNext(demoDateOf(studio.now)).sessionId)!;
    expect((asked.serviceName, asked.practitionerId, asked.roomName, studio.wall(asked.startsAt).substring(11)),
        ('Advanced inversions', 'demo-studio-dalia', 'Studio A', '11:30'));
    expect((asked.join, asked.capacity, asked.taken), (SessionJoinMode.request, 6, 1));
  });

  test('in the reference business Tom is a contractor with a supplier, the others are employees', () {
    final engaged = {for (final e in demoPractitionerEngagements[demoFirstSpaceId]!) e.practitionerId: e};
    expect(engaged['demo-practitioner-tom']!.kind, EngagementKind.contractor);
    expect(engaged['demo-practitioner-tom']!.supplierId, demoReferenceTomSupplier.id);
    expect(engaged['demo-practitioner-ines']!.kind, EngagementKind.employee);
    expect(engaged['demo-practitioner-lea']!.kind, EngagementKind.employee);
  });

  test('Dalia and Ada find the class with three leaders in the calendar of Me, each with her role', () async {
    Future<ClassRole?> roleOf(String memberId) async {
      final fixture = DemoFixture.build()..revealStudio()..becomePersona(DemoPersona.owner);
      final space = fixture.space(DemoSpaceKey.studio).workspaces;
      if (memberId != space.myMember.id) space.myMember = space.myMember.copyWith(id: memberId);
      final now = fixture.space(DemoSpaceKey.studio).money.clock();
      final page = await DemoMeCalendarRepository(fixture, fixture.stores.home.billingAccess).page(now, now.add(const Duration(days: 8)));
      final id = demoStudioLedClassId(demoDateOf(now));
      return page.items.where((i) => i.kind == MeCalendarKind.teaching && i.id == id && i.businessId == demoStudioSpaceId)
          .single.role;
    }

    expect(await roleOf(DemoPersona.owner.memberId), ClassRole.organiser);
    expect(await roleOf(demoStudioDaliaMemberId), ClassRole.teacher);
  });

  test('a class booked in Studio Brighton is in Me for the studio; a lead who did not agree has no name there', () async {
    final studio = at(DemoSpaceKey.studio);
    final id = demoStudioLedClassId(demoDateOf(studio.now));
    final book = studio.week.book;
    // a customer who has no place in it yet
    final years = studio.week.history!;
    final booked = {for (final c in years.coming) if (c.held.id == id) c.customerId};
    final who = years.customers.firstWhere((c) => c.left == null && !booked.contains(c.id)).id;
    await book.book(demoStudioSpaceId, requestId: 'r', sessionId: id, memberId: who);
    MySessionItem mine() =>
        book.mineOf(who, workspaceId: demoStudioSpaceId, workspaceName: 'S').singleWhere((i) => i.sessionId == id);
    expect(mine().practitionerName, 'Dalia Okafor');
    expect(mine().leaders.map((l) => l.name), ['Dalia Okafor', 'Emil Brandt']);

    // Tom leads Pilates in the reference business and did not agree to be shown
    final home = at(DemoSpaceKey.home).week.book;
    await home.refresh();
    String tomsName() => home
        .mineOf('member-1', workspaceId: demoFirstSpaceId, workspaceName: 'P')
        .firstWhere((i) => i.serviceName == 'Pilates')
        .practitionerName;
    expect(tomsName(), '');
    home.namesEveryTeacher = () => true;
    expect(tomsName(), 'Tom Vidal');
    const leaders = [SessionLeader('demo-practitioner-tom'), SessionLeader('demo-practitioner-ines')];
    final people = demoSessionPractitioners[demoFirstSpaceId]!;
    expect(demoNamedLeaders(leaders, people, everyone: false).map((l) => l.name), ['Inès Morel']);
    expect(demoNamedLeaders(leaders, people, everyone: true), hasLength(2));
  });
}
