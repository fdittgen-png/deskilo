// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoices an approved payment did not reach. A payment names the invoices it pays, and the server keeps on it what it
// applied and what it left out, with the reason.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'workspace_event.dart';

/// Why a payment did not reach an invoice it named.
enum LeftOutReason {
  /// Nothing was left of the payment when it came to this invoice.
  used,

  /// The payment is in another currency than the invoice.
  currency,

  /// The invoice could not be matched at that time: matched already, cancelled, carried by another invoice, nothing due.
  closed,

  /// It could not be matched, and the server said no more, or a reason this app does not know.
  other;

  /// The reason the server wrote as [wire].
  static LeftOutReason fromWire(String? wire) => switch (wire) {
    'payment_used' => used,
    'other_currency' => currency,
    'matched' || 'voided' || 'settled' || 'nothing_due' || 'unknown' => closed,
    _ => other,
  };
}

/// One invoice a payment named and did not reach, and why.
@immutable
class LeftOutInvoice {
  const LeftOutInvoice({required this.invoiceId, required this.number, required this.reason});

  final String invoiceId;
  final String number;
  final LeftOutReason reason;
}

/// Whether the payment [event] named invoices it is to pay.
bool namesInvoices(WorkspaceEvent event) =>
    event.type == EventType.payment && JsonReader.of(event.payload, context: 'payment').raw('claim') is List;

/// What the payment [event] left out, as its outcome says it: nothing while it waits, and nothing for an outcome without it.
List<LeftOutInvoice> leftOutInvoicesOf(WorkspaceEvent event) {
  final outcome = JsonReader.of(event.payload, context: 'payment').raw('claim_outcome');
  if (event.type != EventType.payment || outcome is! Map) return const [];
  return [
    for (final row in JsonReader.of(outcome, context: 'payment').list('left_out'))
      if (JsonReader.of(row, context: 'payment') case final r)
        LeftOutInvoice(
          invoiceId: r.stringOr('invoice_id'),
          number: r.stringOr('number'),
          reason: LeftOutReason.fromWire(r.stringOrNull('reason')),
        ),
  ];
}
