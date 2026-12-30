// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4802 -- the booking page lists the sessions as far ahead as the timetable makes them: with six weeks ahead it reads
// 42 days and a class 30 days out is there to book; it read only the next 14 days before.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 5, 13, 8);

class _Port extends Fake implements SessionBookingPort {
  DateTime? to;

  @override
  Future<List<BookableSession>> upcoming(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    this.to = to;
    final day30 = _now.add(const Duration(days: 30));
    return [
      if (!day30.isAfter(to))
        BookableSession(
          id: 's-day30',
          serviceName: 'Yoga',
          startsAt: day30,
          endsAt: day30.add(const Duration(hours: 1)),
          capacity: 10,
        ),
    ];
  }
}

void main() {
  test(
    'six weeks ahead: 42 days are read, and a class 30 days out is listed',
    () async {
      final port = _Port();
      final container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
          sessionBookingPortProvider.overrideWithValue(port),
          sessionWeeksAheadProvider('ws-1').overrideWith((ref) async => 6),
        ],
      );
      addTearDown(container.dispose);
      final sessions = await container
          .read(upcomingSessionsProvider('ws-1').future)
          .timeout(const Duration(seconds: 5));
      expect(port.to, _now.add(const Duration(days: 42)));
      expect(sessions.map((s) => s.id), ['s-day30']);
    },
  );
}
