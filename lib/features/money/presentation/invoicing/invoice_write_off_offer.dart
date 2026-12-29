// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Giving up the rest of an invoice, as its page offers it: when it can be asked for, and why not while a payment waits.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../events/domain/workspace_event.dart';
import '../../../events/providers/event_providers.dart';
import '../../application/receivables.dart';
import '../invoice_actions.dart';
import '../invoice_journey.dart';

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

/// Whether a further payment of [invoice] waits for its approval, as far as the feed was read: with the feed unread
/// nothing is claimed, and the server refuses with words of its own.
bool furtherPaymentWaits(WidgetRef ref, Invoice invoice) =>
    invoicePartWaits(invoice.id, ref.watch(eventsProvider).value ?? const <WorkspaceEvent>[]);
