// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's door, through the whole Demo scope: a code at the wall tablet checks Jade in to the class under way and
// the Demo names her, so the door greets her by name; the two refusal badges are refused as the server refuses them.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_door.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_door_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  test('the Demo door checks a code in to the class under way, names the person and refuses its two refusal badges',
      () async {
    final fixture = DemoFixture.build(now: DateTime(2026, 12, 20, 10));
    // the current workspace is kept read, as a screen keeps it, so the member names are those of the Demo's space
    final container = ProviderContainer(overrides: demoOverrides(fixture))
      ..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    expect((await container.read(currentWorkspaceProvider.future))?.id, 'ws-1');
    final door = container.read(sessionDoorPortProvider);
    expect(door, isA<InMemorySessionDoor>());

    final done = await door.checkIn('ws-1', requestId: 'r1', badgeToken: 'any code');
    expect(done.memberId, 'demo-roster-member-jade');
    expect(done.answer.state, RosterPlaceState.attended);
    // the greeting reads the member names: the person checked in has hers
    final names = await container.read(memberNamesProvider.future);
    expect(names[done.memberId], 'Jade Perrin');
    // every person on the Demo's rosters is named, not only the one the door checks in
    final roster = container.read(sessionRosterPortProvider) as InMemorySessionRoster;
    for (final s in roster.sessions) {
      for (final p in s.places) {
        expect(names[p.memberId], p.person, reason: p.memberId);
      }
    }

    for (final badge in [demoDoorUnknownBadge, demoDoorRevokedBadge]) {
      await expectLater(
        door.checkIn('ws-1', requestId: 'r-$badge', badgeToken: badge),
        throwsA(isA<PostgrestException>().having((e) => e.details, 'details', contains('badge_unknown'))),
      );
    }
  });
}
