// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A payment that was recorded for an invoice and did not reach it, as long as that invoice waits for its money. The invoice
// decides: matched, paid another way, carried by another invoice or cancelled, it is no longer in the list.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../events/domain/left_out_invoice.dart';

/// Reads the payments that left an invoice open.
abstract interface class PaymentsLeftOpenReader {
  /// The payments of the business [workspaceId] beside an invoice that is still open, the oldest first; refused for
  /// somebody who may not match payments.
  Future<List<PaymentLeftOpen>> leftOpen(String workspaceId);
}

/// One payment, the invoice it was to pay, and why it did not reach it.
@immutable
class PaymentLeftOpen {
  const PaymentLeftOpen({
    required this.invoiceId,
    required this.number,
    required this.paymentId,
    required this.payerId,
    required this.reason,
    required this.amountCents,
    required this.leftCents,
    required this.currency,
    this.paidOn,
    this.online = false,
  });

  /// One row of payments_left_open_v1.
  factory PaymentLeftOpen.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'payment left open');
    return PaymentLeftOpen(
      invoiceId: r.string('invoice_id'),
      number: r.stringOr('number'),
      paymentId: r.string('payment_id'),
      payerId: r.string('payer_member_id'),
      reason: LeftOutReason.fromWire(r.stringOrNull('reason')),
      amountCents: r.integer('amount_cents'),
      leftCents: r.integer('left_cents'),
      currency: r.string('currency'),
      paidOn: DateTime.tryParse(r.stringOr('paid_on')),
      online: r.stringOrNull('way') == 'online',
    );
  }

  final String invoiceId;
  final String number;

  /// The entry of the payment in the account of its payer.
  final String paymentId;

  /// Whose payment it is: under this customer it waits to be matched.
  final String payerId;
  final LeftOutReason reason;
  final int amountCents;

  /// What no invoice has taken of the payment yet.
  final int leftCents;

  /// The currency of the payment, which may be another one than the invoice's.
  final String currency;
  final DateTime? paidOn;

  /// Whether it was paid online, where nobody approved it.
  final bool online;

  /// The payment and the invoice together: what one row is known by.
  String get key => '$paymentId:$invoiceId';
}
