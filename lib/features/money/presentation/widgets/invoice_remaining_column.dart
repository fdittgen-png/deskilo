// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4854 — what an invoice still owes, as a column of every invoice table
// (the register, my invoices at the desk): the one balance the invoice sheet
// and the statement read, never the total under another name.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/records_table_model.dart';
import '../invoice_status.dart';

/// The "Remaining to pay" column of a table of [all] invoices under
/// [matches]; [all] also holds the credit notes that credit them.
RecordColumn<Invoice> invoiceRemainingColumn(
  BuildContext context, {
  required List<Invoice> all,
  required Map<String, InvoiceMatch> matches,
}) {
  int remaining(Invoice i) =>
      invoiceBalanceOf(i, matches[i.id], all: all, matches: matches).remainingCents;
  return RecordColumn(
    id: 'remaining',
    label: context.l10n.billInvoiceRemaining,
    numeric: true,
    flex: 2,
    sortKey: remaining,
    cell: (context, i) => Text(
      appFormatOf(context).moneyIn(i.currency).formatMinor(remaining(i)),
      key: ValueKey('invoice-remaining-${i.id}'),
    ),
  );
}
