// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1449 — what a VAT period declares, and what the platform said back.
//
// **The basis.** A period holds the tax points that fall inside it
// (#2355, `vat_tax_point.dart`): issued, paid, or performed, as the
// seller's country and option say — and the difference is not only the
// line totals but WHICH DOCUMENTS stand behind them, because the count
// printed on the form must be counted on the same date as the money. A
// voided invoice is behind nothing; a document counts once.
//
// **The server's figures (#2357).** The declaration stores what the
// server computes (`compute_vat_return`, 0402, the SQL twin of this
// engine); [vatDeclarationDraft] stays the Dart side of that pair, which
// the VAT report reads and `vat_return_parity_test.dart` pins.
//
// **Filed** is what the owner records after filing with the authority,
// with the receipt it gave: no upload marks a return filed.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:meta/meta.dart';

import '../domain/accounting_view.dart';
import '../domain/invoice_queries.dart';
import '../domain/tax_reporting_repository.dart';
import '../domain/vat_report.dart';

/// The numbers one filing period declares.
@visibleForTesting
class VatDeclarationDraft {
  const VatDeclarationDraft({
    required this.lines,
    required this.totalNetCents,
    required this.totalVatCents,
    required this.invoiceCount,
  });

  final List<VatDeclarationLine> lines;
  final int totalNetCents;
  final int totalVatCents;

  /// How many documents stand behind [lines] — counted on the SAME date
  /// the lines were, so the form's count and its money cannot disagree.
  final int invoiceCount;
}

/// The draft for [period], on the declared [basis] (#2355: the country's tax
/// point, or the option the workspace chose), on the [workspace]'s own tax
/// reference and day. [instalments] are the payments recorded one by one per
/// invoice.
VatDeclarationDraft vatDeclarationDraft({
  required Iterable<Invoice> invoices,
  required Map<String, InvoiceMatch> matches,
  Map<String, List<TaxPointPayment>> instalments = const {},
  required ({DateTime start, DateTime end}) period,
  required VatTaxPointBasis basis,
  required ({TaxReferenceSet reference, DateTime Function(DateTime) dayOf})
  workspace,
}) {
  final periodStart = period.start;
  final periodEnd = period.end;
  final (:reference, :dayOf) = workspace;
  final amounts = vatTaxPointLedger(
    invoices,
    matches: matches,
    instalments: instalments,
    basis: basis,
    reference: reference,
    dayOf: dayOf,
  );
  final lines = vatDeclarationLinesOf(amounts, periodStart, periodEnd);
  var net = 0;
  var vat = 0;
  for (final line in lines.where((l) => !l.isAbroad)) {
    net += line.netCents;
    vat += line.vatCents;
  }
  final ids = {
    for (final a in amounts)
      if (!a.abroad && a.within(periodStart, periodEnd)) a.invoiceId,
  };
  return VatDeclarationDraft(
    lines: lines,
    totalNetCents: net,
    totalVatCents: vat,
    invoiceCount: ids.length,
  );
}

/// Declaring VAT, as the decisions behind it.
class VatDeclarations {
  const VatDeclarations(this._money, this._invoices);

  final TaxReportingRepository _money;
  final InvoiceQueries _invoices;

  /// Prepares the period's return: the server computes its figures.
  Future<void> declare({
    required String workspaceId,
    required DateTime periodStart,
    required DateTime periodEnd,
  }) =>
      _money.saveVatDeclaration(
        workspaceId: workspaceId,
        periodStart: periodStart,
        periodEnd: periodEnd,
      );

  /// [matches] with the parts in which the credit notes of [workspaceId] were paid back; as they are where no business
  /// is open.
  Future<Map<String, InvoiceMatch>> _withRefunds(String workspaceId, Map<String, InvoiceMatch> matches) async =>
      workspaceId.isEmpty ? matches : matchesWithRefunds(matches, await _invoices.fetchCreditNoteRefunds(workspaceId));

  /// What the tax counts of [issued] and [matches]: a grouping stands as the invoices it holds, each with its share of
  /// every payment, and a credit note with the parts paid back.
  Future<({List<Invoice> invoices, Map<String, InvoiceMatch> matches, Map<String, List<TaxPointPayment>> instalments})>
  _counted(String workspaceId, List<Invoice> issued, Map<String, InvoiceMatch> matches) async {
    final view = accountingView(issued, matches);
    return (
      invoices: view.invoices,
      matches: await _withRefunds(workspaceId, view.matches),
      instalments: workspaceId.isEmpty
          ? const <String, List<TaxPointPayment>>{}
          : accountingInstalments(issued, matches, await _invoices.fetchInvoiceInstalments(workspaceId)),
    );
  }

  /// [invoices] and [matches] are as issued and paid: a grouping counts here through its invoices.
  ///
  /// #2355 — the VAT report of [start]..[end] on [basis]: the same tax
  /// points, from the same payments, the declaration sums.
  Future<VatReport> report({
    required String workspaceId,
    required Iterable<Invoice> invoices,
    required Map<String, InvoiceMatch> matches,
    required DateTime start,
    required DateTime end,
    required String zeroCategory,
    required VatTaxPointBasis basis,
    required TaxReferenceSet reference,
    required DateTime Function(DateTime instant) dayOf,
  }) async {
    final counted = await _counted(workspaceId, invoices.toList(), matches);
    return buildVatReport(counted.invoices, matches: counted.matches, instalments: counted.instalments,
      reference: reference,
      dayOf: dayOf,
      start: start,
      end: end,
      zeroCategory: zeroCategory,
      basis: basis,
    );
  }

  /// The owner filed it with the authority (its portal, or through their
  /// accountant) and records the [receipt] reference it gave. The channel
  /// is `manual` because nothing in the app carried it.
  Future<void> fileByHand(String declarationId, {required String receipt}) =>
      _money.markVatDeclarationSubmitted(
        declarationId: declarationId,
        channel: 'manual',
        receipt: receipt,
      );
}
