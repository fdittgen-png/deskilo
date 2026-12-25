// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4970 -- an open invoice paid at the till: the server makes a receipt of kind payment, credits the invoice's customer and
// settles the invoice by that much, confirmed at once (the cash is in the drawer). It adds no revenue: the invoice carries
// it. Each partial payment is its own receipt; the same request again is a replay. The server decides; the till only says
// what it answered (counter_invoice_payment_v1, docs/design/counter-receipt-contract.md).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// How the customer pays at the till.
enum TillInvoiceTender { cash, other }

/// What the server answered for a payment.
class TillInvoicePaid {
  const TillInvoicePaid({required this.receiptId, required this.number, required this.dueAfterMinor, this.replayed = false});

  factory TillInvoicePaid.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_invoice_payment_v1');
    return TillInvoicePaid(
      receiptId: r.string('receipt_id'),
      number: r.string('number'),
      dueAfterMinor: int.parse(r.string('due_after_minor')),
      replayed: r.isTrue('replayed'),
    );
  }

  final String receiptId;

  /// The receipt's number.
  final String number;

  /// What is still due on the invoice after this payment.
  final int dueAfterMinor;

  /// The same request was answered before: nothing was taken twice.
  final bool replayed;
}

abstract interface class TillInvoicePaymentPort {
  /// Pays [amountMinor] of [invoiceId] at the till session [sessionId] (null where the business runs no till sessions),
  /// in one [tender].
  Future<TillInvoicePaid> pay(
    String workspaceId, {
    required String requestId,
    required String? sessionId,
    required String invoiceId,
    required int amountMinor,
    required TillInvoiceTender tender,
  });

  /// #5031 -- reverses the payment receipt [receiptId] at the till session [sessionId]: a receipt of kind payment that
  /// corrects it, the same tenders paid back out of the drawer, and what it paid due again on its invoice. The answer is
  /// the reversal's receipt and what is due after it. [approvalId] is the approval of a second person, where the business
  /// asked for one.
  Future<TillInvoicePaid> reverse(
    String workspaceId, {
    required String requestId,
    required String? sessionId,
    required String receiptId,
    String? approvalId,
  });
}
