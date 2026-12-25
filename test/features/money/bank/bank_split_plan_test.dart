// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The equation of the review: what each invoice owes, takes and still owes,
// and what is left of the movement.
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_split_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// An open invoice of [due] cents, issued on [day] October.
OpenInvoice _inv(String number, int due, {int day = 1, String customer = 'm1', String name = 'Atelier Nord', String currency = 'EUR'}) =>
    OpenInvoice(
      id: 'id-$number', number: number, memberId: customer, memberName: name, currency: currency,
      issuedAt: DateTime.utc(2026, 10, day), dueCents: due,
    );

void main() {
  const empty = BankSplitPlan(currency: 'EUR', freeCents: 15000);

  test('a part takes what it owes, the next one what is left', () {
    final plan = empty.add(_inv('A', 10000)).add(_inv('B', 10000));
    expect([for (final p in plan.parts) (p.openCents, p.appliedCents, p.stillDueCents)],
        [(10000, 10000, 0), (10000, 5000, 5000)]);
    expect((plan.appliedCents, plan.unallocatedCents, plan.isReady), (15000, 0, true));
    expect(plan.splitParts.last, (invoiceId: 'id-B', amountCents: 5000, dueCents: 10000));
  });

  test('removing and changing leave the other parts alone', () {
    final plan = empty.add(_inv('A', 10000)).add(_inv('B', 10000)).withAmount('id-A', 4000);
    expect((plan.appliedCents, plan.unallocatedCents), (9000, 6000));
    expect(plan.remove('id-A').parts.single.invoiceId, 'id-B');
    expect(plan.cleared().parts, isEmpty);
    expect(plan.cleared().isReady, isFalse);
  });

  test('a wrong amount is told, not thrown', () {
    final plan = empty.add(_inv('A', 10000));
    expect(plan.withAmount('id-A', 12000).parts.single.error, BankPartError.aboveDue);
    expect(plan.withAmount('id-A', 0).parts.single.error, BankPartError.notPositive);
    final over = plan.add(_inv('B', 10000), amountCents: 6000);
    expect((over.exceedsFree, over.unallocatedCents, over.isReady), (true, -1000, false));
    expect(over.parts.every((p) => p.error == null), isTrue);
  });

  test('an invoice of another customer joins, and the rest is then nobody\'s credit', () {
    final plan = empty.add(_inv('A', 10000));
    expect((plan.hasSeveralCustomers, plan.restStaysFree), (false, false));
    final both = plan.add(_inv('B', 100, customer: 'm2')).add(_inv('C', 200));
    expect((both.hasSeveralCustomers, both.restStaysFree, both.unallocatedCents), (true, true, 4700));
    expect([for (final p in both.byCustomer) p.number], ['A', 'C', 'B']);
    expect(both.isReady, isTrue);
  });

  test('a movement that is the payment of one customer takes no invoice of another', () {
    const owned = BankSplitPlan(currency: 'EUR', freeCents: 5000, ownerId: 'm1');
    final other = owned.add(_inv('B', 100, customer: 'm2'));
    expect((other.isOfAnother, other.isReady), (true, false));
    expect((owned.add(_inv('A', 100)).isOfAnother, owned.add(_inv('A', 100)).isReady), (false, true));
  });

  test('another currency and the same invoice again do not join', () {
    final plan = empty.add(_inv('A', 10000));
    expect(plan.refusalOf(_inv('C', 100, currency: 'CHF')), BankPlanRefusal.otherCurrency);
    expect(plan.refusalOf(_inv('A', 10000)), BankPlanRefusal.alreadyChosen);
    expect(plan.parts.single.customerId, 'm1');
  });

  test('all of an open movement is free, and the credit left of one that pays invoices', () {
    StoredBankLine line(BankLineStatus status, {int? left}) => StoredBankLine(
      id: 'l', position: 1, bookingDate: DateTime.utc(2026, 10, 20), valueDate: DateTime.utc(2026, 10, 20),
      amountCents: 15000, currency: 'EUR', status: status, creditLeftCents: left,
    );
    expect(BankSplitPlan.of(line(BankLineStatus.open)).freeCents, 15000);
    expect(BankSplitPlan.of(line(BankLineStatus.matched, left: 5000)).freeCents, 5000);
  });
}
