// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments of the Demo that left an invoice open, as the server keeps them on the payment (claim_outcome, left_out) and
// lists them while the invoice waits (payments_left_open_v1).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../features/events/domain/left_out_invoice.dart';
import '../../../../features/money/domain/payment_left_open.dart';
import '../../../../features/workspace/domain/workspace_permission.dart';
import '../../../codes/pg_code.dart';
import '../bank_line_receipts.dart' show demoPartsOf;
import '../demo_money.dart';
import 'demo_payment_apply.dart';

/// One invoice a payment named and did not reach, with the server's word for the reason.
typedef DemoLeftOut = ({String invoiceId, String number, String reason});

/// Why a payment of [amountCents] does not reach each invoice of [claim] it cannot pay, in the order the server takes them:
/// the oldest first, each with what is due on it. Asked before the payment is applied.
List<DemoLeftOut> demoLeftOutOf(DemoMoney money, Iterable<String> claim, int amountCents) {
  final named = [
    for (final i in money.invoices)
      if (claim.contains(i.id)) i,
  ]..sort((a, b) => a.issuedAt.compareTo(b.issuedAt));
  var left = amountCents;
  final out = <DemoLeftOut>[];
  for (final invoice in named) {
    final due = demoStillDue(money, invoice);
    final reason = left <= 0
        ? 'payment_used'
        : invoice.currency != money.invoiceCommands.currency
        ? 'other_currency'
        : _closedBy(invoice, due);
    if (reason == null) {
      left -= due;
    } else {
      out.add((invoiceId: invoice.id, number: invoice.number, reason: reason));
    }
  }
  return out;
}

/// Why [invoice], on which [due] is due, can be matched no more; null while it can.
String? _closedBy(Invoice invoice, int due) => invoice.isVoided
    ? 'voided'
    : invoice.settledByInvoiceId != null
    ? 'settled'
    : due <= 0
    ? 'matched'
    : null;

/// The outcome of a claim as the server writes it on the payment.
Map<String, Object?> demoClaimOutcome(List<DemoLeftOut> leftOut) => {
  'left_out': [
    for (final o in leftOut) {'invoice_id': o.invoiceId, 'number': o.number, 'reason': o.reason},
  ],
};

/// The list of the Demo: what its payments left out, for somebody who may match payments, as long as the invoice waits.
class DemoPaymentsLeftOpen implements PaymentsLeftOpenReader {
  DemoPaymentsLeftOpen(this._money, this._rights);

  final DemoMoney _money;

  /// The rights of who looks at the Demo.
  final Future<Set<String>> Function() _rights;

  @override
  Future<List<PaymentLeftOpen>> leftOpen(String workspaceId) async {
    if (!(await _rights()).contains(WorkspacePermission.issueInvoices.wireName)) {
      throw const PostgrestException(message: 'you may not match payments', code: PgCode.insufficientPrivilege);
    }
    return [
      for (final entry in _money.ledger)
        if (_money.leftOutByPayment[entry.id] case final kept?)
          for (final o in kept.leftOut)
            if (_waits(entry.id, o.invoiceId))
              PaymentLeftOpen(
                invoiceId: o.invoiceId,
                number: o.number,
                paymentId: entry.id,
                payerId: entry.memberId,
                reason: LeftOutReason.fromWire(o.reason),
                amountCents: entry.amountCents,
                leftCents: entry.amountCents - (_money.usedPaymentCents[entry.id] ?? 0),
                currency: _money.invoiceCommands.currency,
                paidOn: entry.occurredOn ?? entry.createdAt,
                online: kept.online,
              ),
    ];
  }

  /// Whether the invoice [invoiceId] still waits for money, and nothing of the payment [paymentId] reached it since.
  bool _waits(String paymentId, String invoiceId) {
    final invoice = _money.invoices.where((i) => i.id == invoiceId).firstOrNull;
    return invoice != null &&
        _closedBy(invoice, demoStillDue(_money, invoice)) == null &&
        demoPartsOf(_money, paymentId).every((p) => p.invoiceId != invoiceId);
  }
}
