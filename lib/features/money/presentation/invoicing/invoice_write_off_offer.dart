// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Giving up the rest of an invoice, as its page offers it: when it can be asked for, and why not while a payment waits.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../application/receivables.dart';
import '../../providers/money_providers.dart';
import '../../providers/pay_back_providers.dart';
import '../invoice_actions.dart';

/// A write-off is offered on a part-paid invoice while none already waits for
/// its approval (one at a time).
bool invoiceWriteOffOffered(Receivable? r) =>
    r != null &&
    r.stage == ReceivableStage.partlyPaid &&
    !r.awaitingSecondApproval;

/// The line of the More menu that gives up the rest of [invoice], standing as [r]: its key, its words and what it does.
/// There is none while a payment waits, which the server would refuse: the page's own line says why.
List<(String, String?, VoidCallback?)> writeOffEntries(
  BuildContext context,
  WidgetRef ref,
  Invoice invoice,
  Receivable? r,
) {
  if (!invoiceWriteOffOffered(r) || furtherPaymentWaits(ref, invoice)) return const [];
  return [
    (
      'invoice-more-writeoff',
      context.l10n.invoicePageMoreWriteOff,
      () => requestInvoiceWriteoffDialog(context, ref, invoice),
    ),
  ];
}

/// Whether a further payment of [invoice] is known to wait for its approval.
bool furtherPaymentWaits(WidgetRef ref, Invoice invoice) =>
    ref.watch(furtherPaymentsKnownProvider).contains(invoice.id);

/// Whether the first payment of [invoice] is known to wait for its approval: its match stands and counts for nothing yet.
bool firstPaymentWaits(WidgetRef ref, Invoice invoice) =>
    invoice.totalCents > 0 && (ref.watch(invoiceMatchesProvider).settled?[invoice.id]?.pending ?? false);

/// Whether a payment of [invoice], the first or a further one, waits: the server then sends no reminder.
bool waitingPaymentHolds(WidgetRef ref, Invoice invoice) =>
    firstPaymentWaits(ref, invoice) || furtherPaymentWaits(ref, invoice);
