// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4970 -- the invoices the till offers to pay: those still due, in the business's currency, of the sale's customer when
// one is named, oldest issued first. The server stays the authority (counter_invoice_payment_v1); this only keeps the
// till from offering what it will refuse.
import 'receivables.dart';

/// The open invoices of [all] the till may take a payment for.
List<Receivable> tillPayableInvoices(Iterable<Receivable> all, {required String currency, String? customerId}) => [
  for (final r in all)
    if (r.openMinor > 0 && r.currency == currency && (customerId == null || r.customerId == customerId)) r,
]..sort((a, b) => a.issuedOn.compareTo(b.issuedOn));

/// Why an amount typed for a payment is not taken.
enum TillInvoiceAmountProblem { notAnAmount, aboveDue }

/// The amount [minor] (null when the text was not an amount) checked against what [due] is still open.
TillInvoiceAmountProblem? tillInvoiceAmountProblem(int? minor, int due) => switch (minor) {
  null || <= 0 => TillInvoiceAmountProblem.notAnAmount,
  final m when m > due => TillInvoiceAmountProblem.aboveDue,
  _ => null,
};
