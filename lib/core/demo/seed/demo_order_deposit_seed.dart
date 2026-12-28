// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reference business's order with money paid in advance: a visitor sees the payment's deposit invoice on the order,
// and what is left to invoice.
import '../../time/calendar_days.dart';
import '../data/demo_orders_domain.dart';
import '../data/fake_customer_orders.dart';
import '../data/quotes/demo_quote_deposits.dart' show demoDepositShare;

/// [orders] of [workspaceId], whose last order had 40 % of its total paid by bank transfer three days before [now]. The
/// payment and its deposit invoice are made at the first read of the orders.
FakeCustomerOrderRepository seedPaidDeposit(FakeCustomerOrderRepository orders, String workspaceId, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final (:id, :totalCents) = orders.lastSeeded(workspaceId);
  return orders
    ..onFirstRead = () async => orders.deposits?.paidBeforeTheVisit(
      workspaceId,
      id,
      OrderPaymentInput(
        amountMinor: demoDepositShare(totalCents, 40),
        method: PaymentMethod.bankTransfer,
        paidOn: addCalendarDays(today, -3),
      ),
    );
}
