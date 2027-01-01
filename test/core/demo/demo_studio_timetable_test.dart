// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the Demo's timetable: Yoga is a class of the reference business, Inès gives it, and the timetable
// places it twice a week in the studio, within her hours; the in-memory timetable starts from it. #3636 -- and once more on
// the Tuesday of the week, for that date only.
import 'package:deskilo/core/demo/data/demo_money.dart'
    show
        demoBrightonCourse,
        demoBrightonDeepTissueId,
        demoBrightonPrivateLessonId,
        demoBrightonRoomHire,
        demoStudioClassId,
        demoStudioPilatesMatId,
        demoStudioYogaFlowId;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_activities.dart';
import 'package:deskilo/features/money/domain/service_session_facts.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  final today = DateTime(2026, 12, 4);
  List<TimetableEntry> timetable(String ws) => demoSessionTimetable(today)[ws]!;
  final reference = timetable('ws-1');

  test('Yoga is a class of the reference business', () {
    final fixture = DemoFixture.build();
    final yoga = fixture.money.services.where((s) => s.id == demoStudioClassId);
    expect(yoga, hasLength(1));
    expect(yoga.single.workspaceId, 'ws-1');
    expect(yoga.single.active, isTrue);
    expect(yoga.single.session.offeredAs, ServiceOffer.klass);
    expect(yoga.single.session.offered, isTrue);
  });

  test('each entry is Inès giving Yoga in the studio, within her hours and its places', () {
    final ines = demoSessionPractitioners['ws-1']!.singleWhere(
      (p) => p.id == 'demo-practitioner-ines',
    );
    final studio = demoSessionRooms['ws-1']!.singleWhere(
      (r) => r.id == 'demo-class-room-studio',
    );
    expect(ines.serviceIds, contains(demoStudioClassId));
    final yoga = [for (final e in reference) if (e.serviceId == demoStudioClassId) e];
    expect(yoga, hasLength(3));
    for (final e in yoga) {
      expect(e.serviceId, demoStudioClassId);
      expect(e.practitionerId, ines.id);
      expect(e.roomId, studio.id);
      expect(studio.retired, isFalse);
      expect(e.capacity, lessThanOrEqualTo(studio.capacity));
      expect(
        ines.hours.any(
          (h) =>
              h.weekday == e.weekday &&
              h.startMinute <= e.startMinute &&
              e.startMinute + e.durationMinutes <= h.endMinute,
        ),
        isTrue,
        reason: '${e.id} lies within one of her hours',
      );
      expect(e.validFrom, e.validUntil ?? DateTime(2026, 12));
      expect(e.retired, isFalse);
    }
  });

  test(
    'the in-memory timetable starts from the Demo timetable, by day and hour',
    () async {
      final repo = InMemorySessionTimetable(
        today: () => today,
        location: () => tz.UTC,
        entries: demoSessionTimetable(today),
      );
      final entries = [for (final e in await repo.entries('ws-1')) if (e.serviceId == demoStudioClassId) e];
      expect(entries.map((e) => (e.weekday, e.startMinute)), [
        (2, 9 * 60 + 30),
        (2, 11 * 60),
        (4, 18 * 60 + 30),
      ]);
      expect(await repo.entries('ws-2'), isEmpty);
      final extra = entries[1];
      expect((extra.validFrom, extra.validUntil), (DateTime(2026, 12), DateTime(2026, 12)), reason: 'the Tuesday of the week');
    },
  );

  // #3631 -- the Demo's second business with a timetable: Studio Brighton, a studio without places (#3644). Its week is
  // five classes in Studio A with Dalia, 52 places; one Friday class moves to the Saturday; its closure day makes none.
  group('Studio Brighton', () {
    final fixture = DemoFixture.build(now: today);
    final studio = timetable(demoStudioSpaceId);

    test('is the studio space: in Great Britain, in pounds, on London time, with the sessions and no places', () {
      expect(DemoSpaceKey.of(demoStudioSpaceId), DemoSpaceKey.studio);
      expect(DemoSpaceKey.listedAtStart, isNot(contains(DemoSpaceKey.studio)), reason: 'it is reached by its link');
      bool listed() => fixture.workspaces.workspaces.any((w) => w.id == demoStudioSpaceId);
      expect(listed(), isFalse, reason: 'dormant until its link opens it');
      fixture.revealStudio();
      expect(listed(), isTrue, reason: 'Ada owns it once it is open');
      final row = fixture.space(DemoSpaceKey.studio).workspaces.workspaces.singleWhere((w) => w.id == demoStudioSpaceId);
      expect((row.countryCode, row.currencyCode, row.timezone), ('GB', 'GBP', 'Europe/London'));
      expect(row.featureFlags[WorkspaceFeature.sessions.dbKey], isTrue);
      expect(row.featureFlags[WorkspaceFeature.placeBooking.dbKey], isFalse);
    });

    test('its classes are Yoga Flow, Pilates Mat, Advanced inversions and French, offered in its own money, beside its three appointments',
        () async {
      final services = await fixture.space(DemoSpaceKey.studio).money.commercialTerms.fetchServices(demoStudioSpaceId);
      final classes = {for (final s in services) if (s.session.offeredAs == ServiceOffer.klass) s.id};
      expect(classes, {demoStudioYogaFlowId, demoStudioPilatesMatId, 'demo-service-advanced-inversions', demoStudioFrenchClassId});
      // #5348 -- the massage and the private lesson the desk hands from one practitioner to another
      // and what the rooms practitioners hire are invoiced as, which nobody books, and the course, booked whole
      expect({for (final s in services) s.id}.difference(classes),
          {demoBrightonDeepTissueId, demoBrightonPrivateLessonId, demoStudioFrenchLessonId, demoBrightonRoomHire.id,
            demoBrightonCourse.id});
    });

    test('its week is six classes and an evening of its course with Dalia in Studio A, within her hours: 66 places', () {
      final studio = [for (final e in timetable(demoStudioSpaceId)) if (e.serviceId != demoStudioFrenchClassId) e];
      final dalia = demoSessionPractitioners[demoStudioSpaceId]!.singleWhere((p) => p.id == 'demo-studio-dalia');
      final room = demoSessionRooms[demoStudioSpaceId]!.singleWhere((r) => r.kind == 'Studio');
      expect(studio, hasLength(7));
      expect(studio.fold<int>(0, (sum, e) => sum + e.capacity), 66);
      expect(studio.map((e) => e.weekday).toSet(), {1, 2, 3, 4, 5, 6});
      for (final e in studio) {
        expect((e.practitionerId, e.roomId), (dalia.id, room.id));
        expect(dalia.serviceIds, contains(e.serviceId));
        expect(e.capacity, lessThanOrEqualTo(room.capacity));
        expect(
          dalia.hours.any(
            (h) => h.weekday == e.weekday && h.startMinute <= e.startMinute && e.startMinute + e.durationMinutes <= h.endMinute,
          ),
          isTrue,
          reason: '${e.id} lies within one of her hours',
        );
      }
    });

    test('its French starts more than a week ahead, on whatever day the Demo is opened, in a room of its own', () {
      final room = demoSessionRooms[demoStudioSpaceId]!.singleWhere((r) => r.id == demoLanguageRoomId);
      final tutor = demoSessionPractitioners[demoStudioSpaceId]!.singleWhere((p) => p.id == demoStudioTutorId);
      for (var n = 0; n < DateTime.daysPerWeek; n++) {
        final opened = DateTime(2026, 12, 14 + n);
        final all = demoSessionTimetable(opened)[demoStudioSpaceId]!;
        final french = all.singleWhere((e) => e.serviceId == demoStudioFrenchClassId);
        expect(all.where((e) => e.roomId == room.id || e.practitionerId == tutor.id), [french]);
        expect((french.roomId, french.practitionerId), (room.id, tutor.id));
        expect(french.validFrom.weekday, french.weekday);
        expect(french.validFrom.difference(opened).inDays, inInclusiveRange(8, 14));
        expect(french.capacity, lessThanOrEqualTo(room.capacity));
        expect(tutor.hours.any((h) => h.weekday == french.weekday && h.startMinute <= french.startMinute &&
            french.startMinute + french.durationMinutes <= h.endMinute), isTrue);
      }
    });

    test('one Friday class runs on the Saturday morning, within her hours', () {
      final changes = demoSessionDateChanges(today);
      // and one class of the reference business is called off
      expect(changes, hasLength(2));
      final friday = studio.singleWhere((e) => e.weekday == DateTime.friday);
      final moved = changes[friday.id]!.entries.single;
      expect(moved.key.weekday, DateTime.friday);
      final to = moved.value as DateMoved;
      expect(to.date, moved.key.add(const Duration(days: 1)));
      final saturday = demoSessionPractitioners[demoStudioSpaceId]!.singleWhere((p) => p.id == 'demo-studio-dalia').hours.singleWhere(
        (h) => h.weekday == DateTime.saturday,
      );
      expect(saturday.startMinute <= to.startMinute && to.startMinute + friday.durationMinutes <= saturday.endMinute, isTrue);
    });

    test('its closure day is a Wednesday, and the Wednesday class makes no session that day', () {
      final closure = fixture.space(DemoSpaceKey.studio).workspaces.closureDays.singleWhere(
        (c) => c.workspaceId == demoStudioSpaceId && c.reason == 'Staff training',
      );
      expect(closure.day.weekday, DateTime.wednesday);
      expect(closure.day.difference(today).inDays, inInclusiveRange(1, 13), reason: 'in the week after today\'s');
      final wednesday = studio.singleWhere((e) => e.weekday == DateTime.wednesday);
      final week = (from: closure.day.subtract(const Duration(days: 2)), until: closure.day.add(const Duration(days: 4)));
      List<DateTime> made({Set<DateTime> closed = const {}}) => [
        for (final o in occurrencesOf(
          wednesday.draft,
          location: tz.UTC,
          from: week.from,
          until: week.until,
          closed: closed,
        ))
          o.recurrenceDate,
      ];
      expect(made(), [closure.day]);
      expect(made(closed: {closure.day}), isEmpty);
    });
  });
}
