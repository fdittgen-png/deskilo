// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3429 (of #3328) -- what a registers add-on is given: the issued documents
// as neutral data, who keeps the register, the period, the EU member states of
// the workspace's tax reference and, for a kind that draws a line, that
// `threshold` row of the reference. The host reads the reference; the add-on
// holds no figure.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:meta/meta.dart';

import '../../domain/supply_nature.dart';
import '../../domain/till_issued.dart';
import '../../domain/vat_filing_files.dart' show VatFilingParty;

/// The day the return states each deposit invoice of [invoices], and each credit note of one, on, by its id, read from the
/// return's own amounts [taxPoints]: so a deposit whose month was closed before its invoice was made stands in the open
/// period in the registers too, and a credit note in the period its money went back in.
Map<String, DateTime> _depositDays(Iterable<Invoice> invoices, Iterable<VatTaxPointAmount> taxPoints) {
  final deposits = {for (final i in invoices) if (i.lines.any((l) => l.asksDeposit)) i.id};
  final days = <String, DateTime>{};
  for (final a in taxPoints) {
    if (!deposits.contains(a.invoiceId)) continue;
    final known = days[a.invoiceId];
    if (known == null || a.on.isBefore(known)) days[a.invoiceId] = DateTime(a.on.year, a.on.month, a.on.day);
  }
  return days;
}

/// The register's view of [invoice]. [depositDay] is the day the return states a deposit on; without it the day its money
/// came in, as the document names it, stands for it. [creditedOn] is the day of the operation of the deposit it credits.
@visibleForTesting
RegisterDocument registerDocumentOf(Invoice invoice, {DateTime? depositDay, DateTime? creditedOn}) {
  final buyer = invoice.buyerParty;
  return RegisterDocument(
    number: invoice.number,
    issuedAt: invoice.issuedAt,
    currency: invoice.currency,
    totalCents: invoice.totalCents,
    title: invoice.title,
    memberName: invoice.memberName,
    replacesNumber: invoice.replacesNumber,
    correctionReason: invoice.correctionReason,
    voided: invoice.isVoided,
    operationOn: creditedOn ?? invoice.depositReceivedOn,
    vatFallsDueOn: depositDay ?? invoice.depositReceivedOn,
    vatTotals: [
      for (final (:total, :nature) in vatTotalsByNature(invoice.vatTotals, invoice.lines))
        RegisterVatLine(
          percent: total.percent,
          category: total.category,
          grossCents: total.grossCents,
          netCents: total.netCents,
          vatCents: total.vatCents,
          nature: nature,
        ),
    ],
    buyerParty: buyer == null
        ? null
        : RegisterParty(
            name: buyer.name,
            company: buyer.company,
            country: buyer.country,
            vatId: buyer.vatId,
            legalId: buyer.legalId,
            postalCode: buyer.postalCode,
          ),
  );
}

/// The register's view of [invoices], each deposit on the day the return states it on in its own amounts [taxPoints].
///
/// The credit note of a deposit stands in the period in which the return takes the deposit back, and names the day of the
/// operation of the deposit: AEAT, "Preguntas frecuentes SII (versión 1.1)" of 25 Nov 2026, answers 3.12 and 2.13. While the
/// return still counts the deposit in full because the money has not gone back, its credit note is left out. Where the
/// return counts neither, because the payment was taken back, both stand by their own days and come to nothing.
List<RegisterDocument> registerDocumentsOf(Iterable<Invoice> invoices, Iterable<VatTaxPointAmount> taxPoints) {
  final days = _depositDays(invoices, taxPoints);
  final deposits = {for (final i in invoices) if (i.isDepositInvoice) i.id: i};
  return [
    for (final i in invoices)
      if (deposits[i.creditOfInvoiceId] case final credited)
        if (credited == null || days.containsKey(i.id) || !days.containsKey(credited.id))
          registerDocumentOf(
            i,
            depositDay: days[i.id],
            creditedOn: credited == null ? null : credited.depositReceivedOn ?? credited.issuedAt,
          ),
  ];
}

/// The register's view of the receipts [till] holds: the ones the return counts, no other. The tax of each rate is what its
/// receipts froze.
List<RegisterDocument> registerReceiptsOf(TillIssued till) => [
  for (final e in till.inReturn)
    RegisterDocument(
      number: e.number,
      issuedAt: e.day,
      currency: e.currency,
      totalCents: e.grossCents,
      receipts: RegisterReceipts(last: e.last, count: e.receipts, corrects: e.reverses, correctedOn: e.reversedOn),
      vatTotals: [
        for (final r in e.rates)
          RegisterVatLine(
            percent: r.percent,
            category: r.category,
            grossCents: r.grossCents,
            netCents: r.netCents,
            vatCents: r.grossCents - r.netCents,
          ),
      ],
    ),
];

/// The context of a register of the space [party] keeps, for `[from, to)`.
/// [thresholdKey] names the `threshold` row of the party's country to read,
/// in force on the last day of the period; null for a kind with no line.
RegisterContext registerContextOf(
  Iterable<Invoice> invoices, {
  required TaxReferenceSet reference,
  required VatFilingParty party,
  required DateTime from,
  required DateTime to,
  String? thresholdKey,
  String activity = '',
  bool monthly = false,
  bool immediateSupply = false,
}) {
  RegisterThreshold? threshold;
  if (thresholdKey != null) {
    final last = DateTime(to.year, to.month, to.day - 1);
    final value = reference
        .resolved(isoDay(last))
        .lookup(TaxDomain.threshold, party.countryCode, thresholdKey)
        ?.value;
    if (value is ThresholdValue) {
      threshold = RegisterThreshold(
        cents: value.cents,
        currency: value.currency,
      );
    }
  }
  return RegisterContext(
    documents: [for (final i in invoices) registerDocumentOf(i)],
    from: from,
    to: to,
    sellerVatId: party.vatId,
    sellerName: party.name,
    activity: activity,
    monthly: monthly,
    immediateSupply: immediateSupply,
    threshold: threshold,
    euMemberStates: reference.euMembers(),
    euCodeAliases: reference.euAliases(),
  );
}
