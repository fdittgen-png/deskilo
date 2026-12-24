// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a table and a page say of an employment is counted from its terms alone: an amount is added only within its own
// currency, whoever has none is named and not counted as zero, and the next change is the nearest day after today.
import 'package:deskilo/features/members/domain/employment.dart';
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:flutter_test/flutter_test.dart';

/// Terms from [from] until [until], standing [standing], with [amount] in [currency].
EmploymentTerm _term(DateTime? from, DateTime? until, EmploymentStanding standing, {int? amount, String currency = 'EUR'}) =>
    EmploymentTerm(
      id: '$from',
      revision: 1,
      validFrom: from,
      validUntil: until,
      standing: standing,
      pay: EmploymentPay(monthlyAmountMinor: amount, currencyCode: amount == null ? null : currency),
    );

/// The employment of [id] with [terms].
Employment _of(String id, List<EmploymentTerm> terms) => Employment(memberId: id, accountGiven: false, terms: terms);

void main() {
  const inForce = EmploymentStanding.inForce;
  const coming = EmploymentStanding.coming;

  test('how much each person reads', () {
    EmploymentReach reach({bool on = true, bool self = false, bool view = false, bool manage = false, bool owner = false}) =>
        employmentReach(featureOn: on, isSelf: self, viewPay: view, managePay: manage, ownerSide: owner);
    expect(reach(self: true), EmploymentReach.whole);
    expect(reach(manage: true), EmploymentReach.whole);
    expect(reach(view: true, owner: true), EmploymentReach.terms);
    expect(reach(owner: true), EmploymentReach.accountGiven);
    expect(reach(), EmploymentReach.none);
    expect(reach(on: false, self: true, manage: true), EmploymentReach.none);
  });

  test('the next change is the coming terms, an end, or an end before a gap', () {
    final change = DateTime(2027, 2);
    expect(_of('a', [_term(null, null, inForce)]).nextChange, isNull);
    final follows = _of('a', [_term(null, change, inForce), _term(change, null, coming)]).nextChange!;
    expect(follows.term!.validFrom, change);
    expect(_of('a', [_term(null, change, inForce)]).nextChange!.lastDay, DateTime(2027, 1, 31));
    final gap = _of('a', [_term(null, change, inForce), _term(DateTime(2027, 5), null, coming)]).nextChange!;
    expect(gap.lastDay, DateTime(2027, 1, 31));
  });

  test('new terms end the open ones before them, and an end takes back what begins later', () {
    final kept = _of('a', [_term(DateTime(2025), DateTime(2027), inForce), _term(DateTime(2027), null, coming)]);
    expect(kept.openBefore(DateTime(2027)), isNull);
    expect(kept.openBefore(DateTime(2027, 3))!.validFrom, DateTime(2027));
    expect(kept.takenBackAfter(DateTime(2026, 12, 31)).single.validFrom, DateTime(2027));
    expect(kept.takenBackAfter(DateTime(2027)), isEmpty);
  });

  test('totals stay apart by currency; whoever has no amount is named and not counted as zero', () {
    final totals = EmploymentTotals.of([
      _of('a', [_term(null, null, inForce, amount: 240000)]),
      _of('b', [_term(null, null, inForce, amount: 100000), _term(DateTime(2027), null, coming, amount: 900000)]),
      _of('c', [_term(null, null, inForce, amount: 500000, currency: 'CHF')]),
      _of('d', [_term(null, null, inForce)]),
      _of('e', [_term(DateTime(2025), DateTime(2026), EmploymentStanding.past, amount: 100)]),
    ]);
    expect(totals.byCurrency, {'EUR': 340000, 'CHF': 500000});
    expect(totals.withoutAmount, ['d']);
  });
}
