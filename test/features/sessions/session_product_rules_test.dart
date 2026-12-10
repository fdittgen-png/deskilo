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
