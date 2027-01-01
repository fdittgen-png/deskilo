// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reference business's order with money paid in advance: a visitor sees the payment's deposit invoice on the order,
// and what is left to invoice.
import '../../time/calendar_days.dart';
import '../data/demo_orders_domain.dart';
import '../data/fake_customer_orders.dart';
import '../data/quotes/demo_frozen_line.dart' show demoFrozenTotal;
import '../data/quotes/demo_quote_deposits.dart' show demoDepositShare;

/// Records 40 % of the total of the order made from the quote [quoteId] as paid by bank transfer three days before [now],
/// and issues the deposit invoice of that payment.
Future<void> payDemoOrderDeposit(
  FakeCustomerOrderRepository orders,
  String workspaceId,
  String quoteId,
  DateTime now,
) async {
  final order = orders.orderOfQuote(workspaceId, quoteId)!;
  final total = demoFrozenTotal(orders.inForceOfQuote(workspaceId, quoteId)!.frozen);
  await orders.deposits!.paidBeforeTheVisit(
    workspaceId,
    order.id,
    OrderPaymentInput(
      amountMinor: demoDepositShare(total, 40),
      method: PaymentMethod.bankTransfer,
      paidOn: addCalendarDays(DateTime(now.year, now.month, now.day), -3),
    ),
  );
}
