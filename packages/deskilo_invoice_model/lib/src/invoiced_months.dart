// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which invoices count as invoiced, and in which month: the one rule of every
// figure that says what a business invoiced, on the server (`invoice_month`
// and `invoiced_in`) and here for the pages and the Demo.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'invoice.dart';
import 'invoice_day.dart';
import 'invoice_kind.dart';

/// The month (`2026-05`) the invoice [i] counts in: its billing month, else the
/// month it was issued ([InvoiceDay.issuedOn], a day of the business). A credit
/// note counts in the month it was issued, whatever month its invoice is for.
String countedMonthOf(Invoice i) {
  if (i.period case final month? when month.isNotEmpty && i.creditOfInvoiceId == null) return month;
  return yearMonth(i.issuedOn.year, i.issuedOn.month);
}

/// Those of [all] that count as invoiced: neither a voided invoice nor a credit
/// note of one, and no settlement, for the invoices it carries count.
Iterable<Invoice> countedInvoices(Iterable<Invoice> all) {
  final voided = {for (final i in all) if (i.isVoided) i.id};
  return all.where((i) =>
      !i.isVoided && i.kind != InvoiceKind.settlement && !voided.contains(i.creditOfInvoiceId));
}

/// Those of [all] that count as invoiced from the month [from] to the month
/// [to] (`YYYY-MM`), each with its month.
List<({Invoice invoice, String month})> invoicedIn(
  Iterable<Invoice> all, {
  required String from,
  required String to,
}) => [
  for (final i in countedInvoices(all))
    if (countedMonthOf(i) case final month
        when month.compareTo(from) >= 0 && month.compareTo(to) <= 0)
      (invoice: i, month: month),
];
