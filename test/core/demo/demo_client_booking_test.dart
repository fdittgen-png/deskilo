// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's desk books a client into a class of next week: the class is offered, a new client is found by the search and
// stands in the customers' list, a visit counts from the check-in only, and the desk reads every teacher's name.
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoStudioSpaceId;
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_practice_owner_walk.dart';

const _nextWeek = 'demo-roster-session-yoga-next-week';

void main() {
  testWidgets('a new client booked into next week is found, listed, and has not visited yet', (tester) async {
    final (_, container, _) = await openDemoSpaceAsOwner(tester, space: 'studio', size: const Size(1440, 2400));
    final port = container.read(clientBookingPortProvider);
    final offered = await port.options(demoStudioSpaceId);
    expect(offered.appointments, isNotEmpty);
    expect([for (final c in offered.classes) for (final d in c.dates) d.sessionId], contains(_nextWeek));

    final camille = await port.place(demoStudioSpaceId, sessionId: _nextWeek, memberId: 'demo-roster-member-camille');
    expect((camille.checkInOpen, camille.price?.priceMinor, camille.paysWith?.left), (false, 1800, 9));

    const client = NewClient(NewClientName(firstName: 'Anna', lastName: 'Weber'));
    await port.book(demoStudioSpaceId, requestId: 'r1', sessionId: _nextWeek, client: client);
    final found = await container.read(sessionClientsPortProvider).find(demoStudioSpaceId, 'weber');
    expect(found.single.name, 'Anna Weber');
    final listed = await container.read(deskCustomersPortProvider).read(demoStudioSpaceId);
    expect(listed.customers.singleWhere((c) => c.name == 'Anna Weber').lastVisit, isNull);

    final roster = container.read(sessionRosterPortProvider);
    await expectLater(
      roster.walkIn(demoStudioSpaceId, requestId: 'w1', sessionId: _nextWeek, client: client),
      throwsA(isA<PostgrestException>()),
      reason: 'the check-in opens shortly before the class',
    );
    const today = NewClient(NewClientName(firstName: 'Paul', lastName: 'Kern'));
    await roster.walkIn(demoStudioSpaceId, requestId: 'w2', sessionId: 'demo-roster-session-yoga', client: today);
    final after = await container.read(deskCustomersPortProvider).read(demoStudioSpaceId);
    expect(after.customers.singleWhere((c) => c.name == 'Paul Kern').lastVisit, isNotNull);

    final teachers = await container.read(sessionBookingPortProvider).teachers(demoStudioSpaceId);
    expect(teachers.values.where((t) => t.agreed), isNotEmpty);
  });
}
