// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 -- the Demo's reference business has a class under way today whose roster holds one person checked in, one
// marked as not come and one still booked; the instructor's day lists it, and "All" adds the other practitioner's.
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 4, 10);

  test('today shows a class whose roster has each state once', () async {
    final seed = demoSessionRosters(now);
    final roster = InMemorySessionRoster(
      sessions: seed.sessions,
      mine: seed.mine,
      now: () => now,
    );
    final today = await roster.day(
      'ws-1',
      from: DateTime(2026, 12, 4),
      to: DateTime(2026, 12, 5),
    );
    final under = today.first;
    expect(
      under.startsAt.isBefore(now) && under.endsAt.isAfter(now),
      isTrue,
      reason: 'under way now',
    );
    final places = (await roster.roster('ws-1', under.id)).places;
    expect(
      places.where((p) => p.state == RosterPlaceState.attended),
      hasLength(1),
    );
    expect(
      places.where((p) => p.state == RosterPlaceState.noShow),
      hasLength(1),
    );
    expect(
      places.where((p) => p.state == RosterPlaceState.booked),
      hasLength(1),
    );
    expect(
      places
          .firstWhere((p) => p.state == RosterPlaceState.attended)
          .checkedInAt,
      isNotNull,
    );
  });
}
