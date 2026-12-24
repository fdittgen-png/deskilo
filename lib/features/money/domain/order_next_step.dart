// SPDX-License-Identifier: AGPL-3.0-or-later
import 'customer_order.dart';
import 'customer_quote.dart';

/// What the issuer may do with a quote or an order from its page.
enum SalesStep {
  edit,
  send,
  recordAnswer,
  createOrder,
  openOrder,
  confirm,
  deliver,
  invoice,
  openInvoice;

  /// Whether the step changes something, which takes the right to issue invoices; the others only open a page.
  bool get writes => this != openOrder && this != openInvoice;
}

/// A quote whose next revision is written while the customer has one.
extension QuoteAmendment on CustomerQuote {
  /// The draft that will replace the revision the customer has; null for a first draft and while nothing is amended.
  QuoteRevision? get amendment => current == null ? null : draft;

  /// The amounts the quote is said with: the shown revision's, else those of the revision the customer has. The server
  /// works out no amounts of a draft, so a first draft has none.
  QuoteTotals? get saidTotals => shown?.totals ?? current?.totals;
}

/// An order whose next revision is written while a confirmed one is in force.
extension OrderAmendment on CustomerOrder {
  /// The draft that will replace the revision in force; null for a first draft and while nothing is amended.
  OrderRevision? get amendment => current == null ? null : draft;

  /// The amounts the order is said with: the shown revision's, else those of the revision in force.
  QuoteTotals? get saidTotals => shown?.totals ?? current?.totals;
}

/// What the issuer may do with [quote] now, the step that comes next first; empty when nothing is left to do.
/// [ordersOn] is whether the business keeps sales orders.
List<SalesStep> quoteSteps(CustomerQuote quote, {required bool ordersOn}) {
  if (quote.draft != null) {
    // an amendment starts as a copy of what the customer has: sending it unread would say nothing new
    return quote.amendment != null ? const [SalesStep.edit, SalesStep.send] : const [SalesStep.send, SalesStep.edit];
  }
  if (quote.invoiceId != null) return const [SalesStep.openInvoice];
  if (quote.status == QuoteStatus.sent) return const [SalesStep.recordAnswer];
  if (quote.invoicedFromOrder) return const [SalesStep.openOrder];
  if (quote.status != QuoteStatus.accepted) return const [];
  // the one press that makes order, delivery and invoice together belongs here, before the single steps
  if (!ordersOn) return const [SalesStep.invoice];
  return goodsLinesOfQuote(quote.shown?.lines ?? const []).isNotEmpty
      ? const [SalesStep.createOrder, SalesStep.invoice]
      : const [SalesStep.invoice, SalesStep.createOrder];
}

/// What the issuer may do with [order] now, the step that comes next first; empty when nothing is left to do.
/// [deliveriesOn] is whether goods leave on deliveries in this business.
List<SalesStep> orderSteps(CustomerOrder order, {required bool deliveriesOn}) {
  final left = deliveriesOn && order.somethingLeft;
  if (order.invoice != null) {
    return left ? const [SalesStep.deliver, SalesStep.openInvoice] : const [SalesStep.openInvoice];
  }
  if (order.draft != null) {
    return order.amendment != null
        ? const [SalesStep.edit, SalesStep.confirm]
        : const [SalesStep.confirm, SalesStep.edit];
  }
  if (order.status != OrderStatus.confirmed || !order.movesGoods) return const [];
  // the one press that delivers everything and invoices it belongs here, before the single steps
  return left ? const [SalesStep.deliver, SalesStep.invoice] : const [SalesStep.invoice];
}
