// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- the Demo person holds the three things of the reconciled Demo fixture: the ten-class pass part
// used, the membership of two classes a week from its monthly subscription, and a trial used and over; each is one of the
// products the reference business sells, as it was sold.
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/features/sessions/domain/session_holdings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 4);
  final holdings = demoSessionHoldings(today);

  test('a pass part used, a membership and a trial over', () {
    final held = holdings.heldOn(today);
    expect([for (final e in held) e.id], ['demo-held-membership', 'demo-held-ten']);
    final ten = held.firstWhere((e) => e.id == 'demo-held-ten');
    expect((ten.sessionsLeft, ten.sessions), (7, 10));
    expect(ten.usedOn, hasLength(ten.sessions! - ten.sessionsLeft!), reason: 'every session spent is a use');
    expect(ten.freezesFrom(today), hasLength(1));
    expect(held.firstWhere((e) => e.id == 'demo-held-membership').usedInPeriodOf(today), 1);
    expect([for (final e in holdings.overOn(today)) e.id], ['demo-held-trial']);
  });

  test('the subscription is billed to this month and bills the next', () {
    final s = holdings.subscriptions.single;
    expect(s.billed, contains(billingMonth(today)));
    expect(s.nextBilledMonth(today), DateTime(2027));
  });

  test('each is a product the business sells, under the name and terms it was sold with', () {
    final products = {for (final p in demoSessionProducts['ws-1']!) p.name: p};
    for (final e in holdings.entitlements) {
      final p = products[e.name];
      expect(p, isNotNull, reason: e.name);
      expect((e.kind, e.sessions, e.quota), (p!.kind, p.sessions, p.quota), reason: e.name);
    }
    final s = holdings.subscriptions.single;
    expect((s.priceMinor, s.currency), (products[s.name]!.priceMinor, products[s.name]!.currency));
  });
}
