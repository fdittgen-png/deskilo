// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the Demo's timetable: Yoga is a class of the reference business, Inès gives it, and the timetable
// places it twice a week in the studio, within her hours; the in-memory timetable starts from it. #3636 -- and once more on
// the Tuesday of the week, for that date only.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioClassId;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/features/money/domain/service_session_facts.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_timetable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  final today = DateTime(2026, 12, 4);
  final timetable = demoSessionTimetable(today)['ws-1']!;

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
      (r) => r.id == 'demo-room-studio',
    );
    expect(ines.serviceIds, contains(demoStudioClassId));
    expect(timetable, hasLength(3));
    for (final e in timetable) {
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
      final entries = await repo.entries('ws-1');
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
}
