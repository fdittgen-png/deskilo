// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the event of a payment of an invoice says about the invoice, as the server stored it.
import 'workspace_event.dart';

/// A payment of the invoice [number]. [leftCents] is what was left to pay after it, 0 where nothing was left or the event
/// does not say what was due; [paidBack] tells money given back on a credit note.
typedef InvoicePaymentFacts = ({String number, int leftCents, bool paidBack});

/// The facts of the payment [event], whose resolution [refunded] names money given back.
InvoicePaymentFacts invoicePaymentFromJson(WorkspaceEvent event, {required String refunded}) {
  final payload = event.payload;
  final due = (payload['due_cents'] as num?)?.toInt();
  final paid = (payload['paid_cents'] as num?)?.toInt();
  final left = due == null || paid == null ? 0 : due - paid;
  return (number: payload['number'] as String? ?? '', leftCents: left > 0 ? left : 0, paidBack: payload['resolution'] == refunded);
}
