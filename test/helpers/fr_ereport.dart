// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French sales report of some days straight from the documents, as the export makes it in two steps.
import 'package:deskilo/features/money/domain/fr_ereporting.dart';
import 'package:deskilo/features/money/domain/fr_ereporting_events.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

/// The e-reporting of [start]..[end] (both inclusive days) for a French
/// seller, from the accounting view's [invoices], [matches] and
/// [instalments] — the arguments of [vatTaxPointLedger].
///
/// [basis].onReceipts is whether the seller's VAT on services falls due on
/// receipt (the French default; false after the option for the débits),
/// which is what makes the payment data of services owed; that of a deposit
/// always is. What stands on which day is said in `fr_ereporting_events.dart`.
FrEReport frEReport(
  Iterable<Invoice> invoices, {
  required DateTime start,
  required DateTime end,
  required TaxReferenceSet reference,
  required DateTime Function(DateTime instant) dayOf,
  Map<String, InvoiceMatch> matches = const {},
  Map<String, List<TaxPointPayment>> instalments = const {},
  required EReportingBasis basis,
  String currency = 'EUR',
}) {
  final events = FrReportEvents.of(
    invoices,
    matches: matches,
    instalments: instalments,
    basis: basis,
    reference: reference,
    dayOf: dayOf,
  );
  return frEReportOf(events, start: start, end: end, currency: currency);
}
