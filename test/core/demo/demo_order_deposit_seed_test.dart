// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The order a visitor of the reference business finds with money paid in advance: its deposit invoice is there, paid by
// one credit of the ledger, however often the orders are read.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one seeded order shows the deposit invoice of its payment, and its money stands once', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    final money = fixture.space(DemoSpaceKey.home).money;
    final repository = container.read(customerOrderRepositoryProvider);

    final both = await Future.wait([repository.orders(demoFirstSpaceId), repository.orders(demoFirstSpaceId)]);
    final list = (await repository.orders(demoFirstSpaceId)).orders;
    final paid = list.where((o) => o.payment.deposits?.standing.isNotEmpty ?? false).single;
    final deposit = paid.payment.deposits!.standing.single;
    final total = paid.current!.totals!.totalCents;

    expect(both.map((l) => l.orders.length).toSet(), {list.length});
    expect(paid.status, OrderStatus.confirmed);
    expect((deposit.amountMinor, deposit.dueMinor, deposit.fromPayment), ((total * 0.4).round(), 0, true));
    expect(paid.payment.deposits!.missing, isEmpty);
    expect(paid.payment.advanceMinor, 0, reason: 'the deposit holds the money, the credit has nothing left');
    // the invoice once, and one credit of the same amount
    final invoice = money.invoices.where((i) => i.memberId == paid.subjectId && i.totalCents == deposit.amountMinor).single;
    expect(invoice.id, deposit.invoiceId);
    final match = money.invoiceMatchesStore[invoice.id]!;
    final credit = money.ledger.where((e) => e.memberId == paid.subjectId && e.amountCents == invoice.totalCents).single;
    expect(invoice.title, isoDay(credit.occurredOn!), reason: 'it states the day the money came in');
    expect(credit.id, match.paymentLedgerId);
    expect(money.usedPaymentCents[match.paymentLedgerId], invoice.totalCents);
    expect(match.matchedAt.isBefore(invoice.issuedAt), isTrue, reason: 'its VAT falls on the day the money came in');
  });
}
