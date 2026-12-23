// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4796 -- a membership's quota: a period without its number is a problem of the quota, never an unlimited membership;
// no period at all is unlimited; a period with its number is kept.
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:flutter_test/flutter_test.dart';

SessionProductDraft _membership({SessionQuotaPeriod? period, int? quota}) =>
    SessionProductDraft(
      kind: SessionProductKind.membership,
      name: 'Membership',
      priceMinor: 5900,
      currency: 'EUR',
      quotaPeriod: period,
      quota: quota,
    );

void main() {
  test('a period without a quota is a problem of the quota', () {
    for (final period in SessionQuotaPeriod.values) {
      expect(SessionProductRules.problems(_membership(period: period)), {
        SessionProductProblem.quota,
      }, reason: '${period.name} with no number');
    }
  });

  test('no period is unlimited, and a period with its number is kept', () {
    expect(SessionProductRules.problems(_membership()), isEmpty);
    final two = _membership(period: SessionQuotaPeriod.week, quota: 2);
    expect(SessionProductRules.problems(two), isEmpty);
    expect(
      (two.normalised.quotaPeriod, two.normalised.quota),
      (SessionQuotaPeriod.week, 2),
    );
  });

  test('a trial starts with one session and 30 days', () {
    const none = (sessions: null, validityDays: null, quota: null);
    const ten = (sessions: 8, validityDays: 90, quota: null);
    for (final like in [none, ten]) {
      expect(SessionProductRules.startOf(SessionProductKind.trial, like), (sessions: 1, validityDays: 30));
      expect(SessionProductRules.startOf(SessionProductKind.singleSession, like), (sessions: 1, validityDays: 30));
    }
  });

  test('a pass follows the last pass, and starts with ten sessions and 180 days without one', () {
    expect(
      SessionProductRules.startOf(SessionProductKind.sessionPass, (sessions: 8, validityDays: 90, quota: null)),
      (sessions: 8, validityDays: 90),
    );
    expect(
      SessionProductRules.startOf(SessionProductKind.sessionPass, (sessions: null, validityDays: null, quota: 3)),
      (sessions: 10, validityDays: 180),
    );
  });

  test('a membership starts with no numbers', () {
    expect(
      SessionProductRules.startOf(SessionProductKind.membership, (sessions: 8, validityDays: 90, quota: 3)),
      (sessions: null, validityDays: null),
    );
  });

  test('changing the kind keeps the numbers the person typed', () {
    const like = (sessions: 8, validityDays: 90, quota: null);
    const shown = (sessions: 5, validityDays: 90);
    expect(
      SessionProductRules.restart(SessionProductKind.trial, like, shown: shown, typed: {SessionProductNumber.sessions}),
      (sessions: 5, validityDays: 30),
    );
    expect(
      SessionProductRules.restart(SessionProductKind.trial, like, shown: shown, typed: const {}),
      (sessions: 1, validityDays: 30),
    );
  });

  test('a pass ignores a period it does not have', () {
    const pass = SessionProductDraft(
      kind: SessionProductKind.sessionPass,
      name: 'Ten',
      priceMinor: 12000,
      currency: 'EUR',
      sessions: 10,
      validityDays: 180,
      quotaPeriod: SessionQuotaPeriod.week,
    );
    expect(SessionProductRules.problems(pass), isEmpty);
  });
}
