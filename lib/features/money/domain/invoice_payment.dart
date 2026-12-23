// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A payment recorded on an invoice in one step (take_invoice_payment_v1): what is sent, and what the server answers.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'payment_method.dart';

/// A payment of an invoice, as a person records it.
class InvoicePaymentRequest {
  const InvoicePaymentRequest({
    required this.requestId,
    required this.workspaceId,
    required this.invoiceId,
    required this.amountCents,
    required this.method,
    this.paidOn,
    this.note = '',
  });

  /// One id per payment, drawn once: sent again after a lost answer it books nothing twice, with other values it is
  /// refused.
  final String requestId;

  final String workspaceId;
  final String invoiceId;

  /// What was paid: less than what is due leaves the rest open, more stays the customer's credit.
  final int amountCents;

  final PaymentMethod method;

  /// The day the money moved; null for today in the business's time zone.
  final DateTime? paidOn;

  final String note;
}

/// Whether a recorded payment counts already.
enum InvoicePaymentState {
  booked('booked'),

  /// A second person decides it: by a rule of the business, or on one's own invoice.
  waiting('waiting'),

  /// A word of a newer server: not [booked], so the app never says "paid" without knowing it.
  unknown('');

  const InvoicePaymentState(this.wire);

  /// The state as the server writes it.
  final String wire;

  /// The state [wire] names, or [unknown].
  static InvoicePaymentState of(String wire) =>
      values.firstWhere((s) => s.wire == wire, orElse: () => InvoicePaymentState.unknown);
}

/// What the server answers for a recorded payment. While it waits, the amounts are those of its approval.
class InvoicePaymentTaken {
  const InvoicePaymentTaken({
    required this.invoiceId,
    required this.state,
    required this.matchedCents,
    required this.dueAfterCents,
    required this.excessCents,
    this.paymentId,
    this.waitingEventId,
    this.replayed = false,
  });

  factory InvoicePaymentTaken.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'take_invoice_payment_v1');
    return InvoicePaymentTaken(
      invoiceId: r.string('invoice_id'),
      paymentId: r.stringOrNull('payment_id'),
      state: InvoicePaymentState.of(r.string('state')),
      waitingEventId: r.stringOrNull('waiting_event_id'),
      matchedCents: r.integer('matched_cents'),
      dueAfterCents: r.integer('due_after_cents'),
      excessCents: r.integer('excess_cents'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String invoiceId;

  /// The payment on the customer's account; null while the payment itself waits to be approved.
  final String? paymentId;

  final InvoicePaymentState state;

  /// The request a second person decides, while the state is [InvoicePaymentState.waiting].
  final String? waitingEventId;

  /// The part of the payment the invoice takes.
  final int matchedCents;

  /// What is still due on the invoice after it.
  final int dueAfterCents;

  /// What was paid above the amount due: it stays the customer's credit.
  final int excessCents;

  /// The same request was answered before: nothing was booked again.
  final bool replayed;

  /// This answer, given again to the same request.
  InvoicePaymentTaken again() => InvoicePaymentTaken(
    invoiceId: invoiceId,
    paymentId: paymentId,
    state: state,
    waitingEventId: waitingEventId,
    matchedCents: matchedCents,
    dueAfterCents: dueAfterCents,
    excessCents: excessCents,
    replayed: true,
  );
}
