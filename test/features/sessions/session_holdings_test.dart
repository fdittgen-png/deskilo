// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- what a person holds, read from its rows: the product as it was sold, the sessions left, the
// freezes and the uses a quota counts in its Monday week or its month; and the next month billing takes, by 1079's rule
// (a month billed once, none after an end, a pause or a cancellation, none before the start).
import 'package:deskilo/features/sessions/domain/session_holdings.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime _d(int y, int m, int d) => DateTime(y, m, d);

HeldSubscription _subscription({
  DateTime? start,
  DateTime? end,
  HeldSubscriptionState state = HeldSubscriptionState.active,
  DateTime? stateFrom,
  Set<String> billed = const {},
}) => HeldSubscription(
  id: 's',
  name: 'Two a week',
  priceMinor: 5900,
  currency: 'EUR',
  startDate: start ?? _d(2026, 1, 15),
  endDate: end,
  state: state,
  stateFrom: stateFrom,
  billed: billed,
);

void main() {
  final today = _d(2026, 5, 13); // a Wednesday

  test('a row keeps the product as it was sold, its freezes and the uses still counted', () {
    final e = HeldEntitlement.fromRow(
      {
        'id': 'e1',
        'product': {'kind': 'session_pass', 'name': 'Ten classes', 'sessions': 10, 'validity_days': 180},
        'sessions_left': 7,
        'valid_from': '2026-04-01',
        'valid_until': '2026-09-28',
        'state': 'active',
      },
      freezes: [HeldFreeze(from: _d(2026, 5, 20), to: _d(2026, 5, 26))],
    )!;
    expect((e.kind, e.name, e.sessions, e.sessionsLeft), (SessionProductKind.sessionPass, 'Ten classes', 10, 7));
    expect((e.validFrom, e.validUntil), (_d(2026, 4, 1), _d(2026, 9, 28)));
    expect(e.currentOn(today), isTrue);
    expect(e.frozenOn(today), isNull);
    expect(e.frozenOn(_d(2026, 5, 22))?.to, _d(2026, 5, 26));
    expect(e.freezesFrom(_d(2026, 5, 27)), isEmpty);
    expect(
      HeldEntitlement.fromRow({
        ...{'id': 'x', 'valid_from': '2026-01-01', 'state': 'active'},
        'product': {'kind': 'gift'},
      }),
      isNull,
      reason: 'a kind this app does not know is left out, not guessed',
    );
  });

  test('a pass sold for some categories covers only what is in one of them, one sold for none covers everything', () {
    HeldEntitlement held(List<String>? categories) => HeldEntitlement.fromRow({
      ...{'id': 'e', 'sessions_left': 3, 'valid_from': '2026-05-01', 'valid_until': '2026-05-31', 'state': 'active'},
      'product': {'kind': 'session_pass', 'name': 'Ten', 'sessions': 10, 'category_ids': ?categories},
    })!;
    final limited = held(['yoga', 'mat']);
    expect(limited.categoryIds, {'yoga', 'mat'});
    expect([for (final c in ['yoga', 'mat', 'languages', '', null]) limited.covers(c)], [true, true, false, false, false]);
    for (final open in [held(null), held([])]) {
      expect([for (final c in ['languages', '', null]) open.covers(c)], everyElement(isTrue));
    }
    expect(limited.paysFor(today, categoryId: 'yoga'), isTrue);
    expect(limited.paysFor(today, categoryId: 'languages'), isFalse);
    expect(limited.paysFor(_d(2026, 6, 1), categoryId: 'yoga'), isFalse, reason: 'it is over that day');
  });

  test('a quota counts its Monday week or its month', () {
    HeldEntitlement membership(SessionQuotaPeriod period) => HeldEntitlement(
      id: 'm',
      kind: SessionProductKind.membership,
      name: 'Two a week',
      state: HeldState.active,
      validFrom: _d(2026, 5, 1),
      validUntil: _d(2026, 5, 31),
      quotaPeriod: period,
      quota: 2,
      usedOn: [_d(2026, 5, 10), _d(2026, 5, 11), _d(2026, 5, 13)],
    );
    // Sunday the 10th is last week; Monday the 11th starts this one
    expect(membership(SessionQuotaPeriod.week).usedInPeriodOf(today), 2);
    expect(membership(SessionQuotaPeriod.month).usedInPeriodOf(today), 3);
    final unlimited = HeldEntitlement(
      id: 'u',
      kind: SessionProductKind.membership,
      name: 'All you want',
      state: HeldState.active,
      validFrom: _d(2026, 5, 1),
    );
    expect(unlimited.usedInPeriodOf(today), isNull);
  });

  test('held first by the end that comes first; over: ended, used up or taken back', () {
    HeldEntitlement e(String id, {DateTime? until, int? left = 3, HeldState state = HeldState.active}) =>
        HeldEntitlement(
          id: id,
          kind: SessionProductKind.sessionPass,
          name: id,
          state: state,
          validFrom: _d(2026, 1, 1),
          validUntil: until,
          sessions: 10,
          sessionsLeft: left,
        );
    final holdings = SessionHoldings(
      entitlements: [
        e('late', until: _d(2026, 9, 1)),
        e('open'),
        e('soon', until: _d(2026, 6, 1)),
        e('ended', until: _d(2026, 5, 12)),
        e('empty', until: _d(2026, 9, 1), left: 0),
        e('revoked', until: _d(2026, 9, 1), state: HeldState.revoked),
        e('unpaid', until: _d(2026, 9, 1), state: HeldState.pending),
      ],
    );
    expect([for (final h in holdings.heldOn(today)) h.id], ['soon', 'late', 'unpaid', 'open']);
    expect({for (final h in holdings.overOn(today)) h.id}, {'ended', 'empty', 'revoked'});
  });

  group('the next month billed', () {
    test('the month after the last billed; this month while it is not billed yet', () {
      expect(_subscription(billed: {'2026-05'}).nextBilledMonth(today), _d(2026, 6, 1));
      expect(_subscription(billed: {'2026-04'}).nextBilledMonth(today), _d(2026, 5, 1));
      expect(_subscription(billed: {'2026-05', '2026-06'}).nextBilledMonth(today), _d(2026, 7, 1));
    });

    test('none after its end, its pause or its cancellation; its first month before it starts', () {
      expect(_subscription(billed: {'2026-05'}, end: _d(2026, 5, 31)).nextBilledMonth(today), isNull);
      expect(_subscription(billed: {'2026-05'}, end: _d(2026, 6, 1)).nextBilledMonth(today), _d(2026, 6, 1));
      expect(
        _subscription(
          billed: {'2026-05'},
          state: HeldSubscriptionState.paused,
          stateFrom: _d(2026, 6, 1),
        ).nextBilledMonth(today),
        isNull,
      );
      expect(
        _subscription(
          billed: {'2026-05'},
          state: HeldSubscriptionState.cancelled,
          stateFrom: _d(2026, 6, 15),
        ).nextBilledMonth(today),
        _d(2026, 6, 1),
        reason: 'a cancellation in the middle of June leaves June billed, as 1079 bills it',
      );
      expect(_subscription(start: _d(2026, 8, 10)).nextBilledMonth(today), _d(2026, 8, 1));
    });

    test('a row names its months billed', () {
      final s = HeldSubscription.fromRow(
        {
          'id': 's1',
          'product': {'name': 'Two a week', 'price_minor': 5900, 'currency': 'EUR', 'quota_period': 'week', 'quota': 2},
          'start_date': '2026-03-01',
          'end_date': null,
          'state': 'paused',
          'state_from': '2026-07-01',
        },
        billed: {'2026-05'},
      )!;
      expect(
        (s.name, s.priceMinor, s.quotaPeriod, s.quota, s.state),
        ('Two a week', 5900, SessionQuotaPeriod.week, 2, HeldSubscriptionState.paused),
      );
      expect(s.nextBilledMonth(today), _d(2026, 6, 1));
      expect(billingMonth(_d(2026, 6, 1)), '2026-06');
    });
  });
}
