// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4854 — what an invoice still owes, as a column of every invoice table
// (the register, my invoices at the desk): the one balance the invoice sheet
// and the statement read, never the total under another name. Its two sums in
// the footer add the very figures of the column, per currency: what customers
// still have to pay, and apart from it what the business has to give back for
// its credit notes. The first is the amount the page Invoices says is owed.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/kit/records_table_model.dart';
import '../invoice_status.dart';

/// The "Remaining to pay" column of a table of [all] invoices under
/// [matches]; [all] also holds the credit notes that credit them. [forCustomer]: the reader is the one who pays, so the
/// two sums change their names.
RecordColumn<Invoice> invoiceRemainingColumn(
  BuildContext context, {
  required List<Invoice> all,
  required Map<String, InvoiceMatch> matches,
  bool forCustomer = false,
}) {
  InvoiceBalance balance(Invoice i) => invoiceBalanceOf(i, matches[i.id], all: all, matches: matches);
  int remaining(Invoice i) => balance(i).remainingCents;
  final l10n = context.l10n;
  // what nobody can tell of an invoice is not added as a zero
  int? known(Invoice i) => balance(i).remainingUnknown ? null : remaining(i);
  return RecordColumn(
    id: 'remaining',
    label: l10n.billInvoiceRemaining,
    kind: RecordColumnKind.number,
    rank: 2,
    flex: 2,
    sortKey: remaining,
    sums: [
      (
        id: 'remaining',
        label: forCustomer ? l10n.billInvoiceRemaining : l10n.invoicingOwed,
        of: (i) => switch (known(i)) {
          final minor? when minor >= 0 => (currency: i.currency, minor: minor),
          _ => null,
        },
      ),
      (
        id: 'owed-back',
        label: forCustomer ? l10n.customerStatementOwedToYou : l10n.customerPageYouOwe,
        of: (i) => switch (known(i)) {
          final minor? when minor < 0 => (currency: i.currency, minor: -minor),
          _ => null,
        },
      ),
    ],
    cell: (context, i) => Text(
      appFormatOf(context).moneyIn(i.currency).formatMinor(remaining(i)),
      key: ValueKey('invoice-remaining-${i.id}'),
    ),
  );
}
