// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- the Demo person holds the three things of the reconciled Demo fixture: the ten-class pass part
// used, the membership of two classes a week from its monthly subscription, and a trial used and over; each is one of the
// products the reference business sells, as it was sold. #3639 -- and a five-class card no longer sold, ending in four
// days: the one thing they hold whose end they are told of, as the server's job judges it.
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/features/sessions/domain/session_holdings.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 4);
  final holdings = demoSessionHoldings(today);

  test('a pass part used, a membership and a trial over', () {
    final held = holdings.heldOn(today);
    expect([for (final e in held) e.id], ['demo-held-five', 'demo-held-membership', 'demo-held-ten']);
    final ten = held.firstWhere((e) => e.id == 'demo-held-ten');
    expect((ten.sessionsLeft, ten.sessions), (7, 10));
    expect(ten.usedOn, hasLength(ten.sessions! - ten.sessionsLeft!), reason: 'every session spent is a use');
    expect(ten.freezesFrom(today), hasLength(1));
    expect(held.firstWhere((e) => e.id == 'demo-held-membership').usedInPeriodOf(today), 1);
    expect([for (final e in holdings.overOn(today)) e.id], ['demo-held-trial']);
  });

  test('only the five-class card is told as ending soon: the membership renews with its subscription', () {
    expect([for (final e in holdings.endingSoonOn(today, SettingDefaults.sessionsPassEndingLeadDays)) e.id],
        ['demo-held-five']);
    // three days before the month's end the membership ends within the lead time, and is still not told
    final late = DateTime(2026, 12, 28);
    expect([for (final e in demoSessionHoldings(late).endingSoonOn(late, SettingDefaults.sessionsPassEndingLeadDays)) e.id],
        ['demo-held-five']);
    expect(holdings.endingSoonOn(today, 0), isEmpty, reason: 'a lead time of 0 tells of nothing');
  });

  test('a renewal, a pass used up or one far from its end is not told', () {
    HeldEntitlement held(String id, {int left = 3, int ends = 3, HeldState state = HeldState.active, String name = 'P'}) =>
        HeldEntitlement(id: id, kind: SessionProductKind.sessionPass, name: name, state: state,
            validFrom: DateTime(2026, 9), validUntil: DateTime(2026, 12, 4 + ends), sessions: 5, sessionsLeft: left);
    List<String> told(List<HeldEntitlement> e) =>
        [for (final x in SessionHoldings(entitlements: e).endingSoonOn(today, 7)) x.id];
    expect(told([held('a')]), ['a']);
    expect(told([held('a'), held('b', ends: 90, state: HeldState.pending)]), isEmpty, reason: 'renewed, even unpaid');
    expect(told([held('a'), held('b', ends: 90, left: 0)]), ['a'], reason: 'a later pass used up renews nothing');
    expect(told([held('a'), held('b', ends: 90, name: 'Q')]), ['a'], reason: 'another product renews nothing');
    expect(told([held('a', left: 0)]), isEmpty, reason: 'used up');
    expect(told([held('a', ends: 8)]), isEmpty, reason: 'beyond the lead time');
    expect(told([held('a', ends: 0)]), ['a'], reason: 'its last day is today');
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
