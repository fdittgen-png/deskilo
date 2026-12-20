// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's door: over the Demo's own rosters and their badges, a code at the wall tablet checks Jade in to the class
// under way, and the two refusal badges are refused as the server refuses them.
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_door.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_door_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  test('the Demo door checks a code in to the class under way and refuses its two refusal badges', () async {
    final now = DateTime(2026, 12, 20, 10);
    final seed = demoSessionRosters(now);
    // the rosters as the Demo builds them, with its badges
    final container = ProviderContainer(
      overrides: [
        sessionRosterPortProvider.overrideWithValue(
          InMemorySessionRoster(
            sessions: seed.sessions,
            mine: seed.mine,
            now: () => now,
            badgeHolder: demoDoorHolder,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    final door = container.read(sessionDoorPortProvider);
    expect(door, isA<InMemorySessionDoor>());

    final done = await door.checkIn(
      'ws-1',
      requestId: 'r1',
      badgeToken: 'any code',
    );
    expect(done.memberId, 'demo-roster-member-jade');
    expect(done.answer.state, RosterPlaceState.attended);
    for (final badge in [demoDoorUnknownBadge, demoDoorRevokedBadge]) {
      await expectLater(
        door.checkIn('ws-1', requestId: 'r-$badge', badgeToken: badge),
        throwsA(
          isA<PostgrestException>().having(
            (e) => e.details,
            'details',
            contains('badge_unknown'),
          ),
        ),
      );
    }
  });
}
