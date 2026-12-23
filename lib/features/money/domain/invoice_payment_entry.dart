// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person enters for a payment received on an invoice: what may be entered, what it leads to and which way is
// proposed. The server checks every bound again.
import 'payment_method.dart';

/// What is wrong with an entered payment.
enum InvoicePaymentProblem {
  /// No amount, or none above zero.
  amount,

  /// No day, or one that has not come yet.
  day,
}

/// The problems of a payment of [amountCents] on [paidOn], entered on [today], the business's own calendar day. More
/// than what is due is no problem: it stays the customer's credit.
Set<InvoicePaymentProblem> invoicePaymentProblems({
  required int? amountCents,
  required DateTime? paidOn,
  required DateTime today,
}) => {
  if (amountCents == null || amountCents <= 0) InvoicePaymentProblem.amount,
  if (paidOn == null || paidOn.isAfter(today)) InvoicePaymentProblem.day,
};

/// What a payment makes of its invoice.
enum InvoicePaymentResult { paid, rest, credit }

/// What a payment of [amountCents] makes of an invoice with [dueCents] still due: paid, or how much stays due, or how
/// much stays the customer's credit. Null while no amount is entered that could be paid.
({InvoicePaymentResult result, int cents})? invoicePaymentLeadsTo(int? amountCents, {required int dueCents}) {
  if (amountCents == null || amountCents <= 0) return null;
  final left = dueCents - amountCents;
  return switch (left) {
    0 => (result: InvoicePaymentResult.paid, cents: 0),
    > 0 => (result: InvoicePaymentResult.rest, cents: left),
    _ => (result: InvoicePaymentResult.credit, cents: -left),
  };
}

/// The way a payment form opens on: the one the invoice names, else the first known one of [used] (the business's
/// recorded payments, the newest first), else the first the app offers.
PaymentMethod proposedPaymentMethod({required String invoiceMethod, required Iterable<Object?> used}) =>
    PaymentMethod.fromWire(invoiceMethod) ??
    used.whereType<String>().map(PaymentMethod.fromWire).nonNulls.firstOrNull ??
    PaymentMethod.displayOrder.first;
