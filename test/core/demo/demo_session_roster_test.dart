// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 -- the Demo's reference business has a class under way today whose roster holds one person checked in, one
// marked as not come and one still booked; the instructor's day lists it, and "All" adds the other practitioner's,
// among them a class whose attendance is closed with a no-show whose late check-in can be reported.
import 'package:deskilo/core/demo/seed/demo_roster_payments.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_settlement.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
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

  test('the class under way has a place a pass paid and one still open, settled once', () async {
    final seed = demoSessionRosters(now);
    final roster = InMemorySessionRoster(
      sessions: seed.sessions, mine: seed.mine, now: () => now, payments: demoRosterPayments());
    final session = seed.sessions.first.sessionId;
    var yoga = await roster.roster('ws-1', session);
    expect(yoga.places.singleWhere((p) => p.payment?.paidBy?.kind == PlacePaidKind.pass).payment!.paidBy!.left, 9);
    final open = yoga.openPlaces.single;
    expect((open.payment!.openMinor, open.payment!.currency), (1800, 'EUR'));
    final settle = InMemoryPlaceSettlement(roster);
    Future<PlacePaidBy> pay(String request) =>
        settle.settle('ws-1', requestId: request, bookingId: open.bookingId, how: SettleHow.invoice);
    expect((await pay('r1')).number, (await pay('r2')).number, reason: 'one invoice, whoever asks again');
    yoga = await roster.roster('ws-1', session);
    expect(yoga.openPlaces, isEmpty);
  });

  test('All adds a closed class with a no-show to report late', () async {
    final seed = demoSessionRosters(now);
    final roster = InMemorySessionRoster(sessions: seed.sessions, mine: seed.mine, now: () => now);
    final all = await roster.day('ws-1', from: DateTime(2026, 12, 4), to: DateTime(2026, 12, 5), mine: false);
    final closed = all.singleWhere((s) => s.state == RosterSessionState.completed);
    final places = (await roster.roster('ws-1', closed.id)).places;
    final late = await roster.reportLateCheckIn(
      'ws-1',
      requestId: 'demo-late',
      bookingId: places.firstWhere((p) => p.state == RosterPlaceState.noShow).bookingId,
    );
    expect(late.pending, isTrue);
  });
}
