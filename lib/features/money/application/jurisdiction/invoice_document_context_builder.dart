// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3337 (of #3328) -- the one place an invoice of the application becomes the
// neutral context an invoice profile renders from. The figures are computed
// ONCE here (the totals rule UBL and CII read as well), so a profile that
// moves into a jurisdiction package neither sees the invoice model nor the tax
// reference, and the renderings of one invoice cannot disagree.
import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceQueries;

import '../../domain/stamp_duty.dart';
import '../../domain/supply_nature.dart';
import '../../domain/vat_totals_by_due.dart';

DocumentParty _party(InvoiceParty p) => DocumentParty(
  name: p.name,
  street: p.street,
  city: p.city,
  postalCode: p.postalCode,
  // #3649 -- the region's code after the country, through the one mapping.
  subdivision: subdivisionPart(p.country, p.subdivision),
  country: p.country,
  vatId: p.vatId,
  legalId: p.legalId,
  endpointScheme: p.endpointScheme,
  endpointId: p.endpointId,
);

/// How an invoice with [method] is paid, in the contract's words; null where the UBL and CII documents read no means
/// from it either.
DocumentPaymentMeans? _paymentMeans(String method) => switch (PaymentMeans.ofMethod(method)) {
  PaymentMeans.creditTransfer => DocumentPaymentMeans.creditTransfer,
  PaymentMeans.card => DocumentPaymentMeans.card,
  PaymentMeans.cash => DocumentPaymentMeans.cash,
  PaymentMeans.cheque => DocumentPaymentMeans.cheque,
  PaymentMeans.onlineService => DocumentPaymentMeans.onlineService,
  null => null,
};

/// The context of [input]; [transmitterId] and [progressive] are the sender's
/// own routing facts for the channels that want them, [madeOn] the day the file is made (ISO, the business's own).
InvoiceDocumentContext invoiceDocumentContextOf(
  EInvoiceInput input, {
  String transmitterId = '',
  String progressive = '',
  String madeOn = '',
  DateTime? correctedIssuedAt,
}) {
  final invoice = input.invoice;
  refuseCreditNoteWithoutPreceding(input); // #4560 -- BG-3, as CII and UBL
  final totals = eInvoiceTotalsOf(
    invoice: invoice,
    seller: input.seller,
    buyer: input.buyer,
    reference: input.reference,
    rules: input.nationalRules,
  );
  final sign = invoice.isCreditNote ? -1 : 1;
  final gross =
      sign *
      totals.supplyBreakdown.fold<int>(
        0,
        (n, t) => n + t.netCents + t.vatCents,
      );
  return InvoiceDocumentContext(
    number: invoice.number,
    issuedAt: invoice.issuedAt,
    currency: invoice.currency,
    currencyExponent: Currencies.minorDigits(invoice.currency),
    creditNote: invoice.isCreditNote,
    // #4560 -- a credit note names the invoice it credits (BG-3), with its date
    replacesNumber: input.preceding?.number ?? invoice.replacesNumber,
    seller: _party(input.seller),
    buyer: _party(input.buyer),
    lines: [
      for (final line in totals.supplies) _line(input, line),
    ],
    vatBreakdown: [
      for (final (:total, :nature, :whenPaid) in vatTotalsByDue(totals.supplyBreakdown, invoice, totals.regime))
        DocumentVatTotal(
          percent: total.percent,
          category: total.category,
          netMinor: total.netCents,
          vatMinor: total.vatCents,
          nature: nature,
          dueWhenPaid: whenPaid,
        ),
    ],
    payableMinor: invoice.totalCents,
    sellerVatRegistered: totals.regime == VatRegime.vatRegistered,
    sellerCashAccounting: issuedOnCashAccounting(invoice, totals.regime),
    sellerFlatRate: invoice.legalClauses?.flatRateRegime ?? '',
    madeOn: madeOn,
    category: totals.category,
    exemptionText: totals.exemptionText,
    dueDate: input.dueDate,
    iban: input.iban,
    paymentMeans: _paymentMeans(invoice.paymentMethod),
    paymentService: PaymentMeans.serviceNameOf(invoice.paymentMethod),
    stampDutyMinor: stampDutyCents((
      country: input.seller.country,
      currency: invoice.currency,
      day: invoice.issuedAt,
      totals: totals.supplyBreakdown,
      grossCents: gross,
      buyerCountry: input.buyer.country,
    )),
    transmitterId: transmitterId,
    progressive: _progressive(progressive, invoice.number),
    period: invoice.period ?? '',
    correctedIssuedAt: correctedIssuedAt ?? input.preceding?.issuedAt,
    euMemberStates: input.reference.euMembers(),
    euCodeAliases: input.reference.euAliases(),
  );
}

/// The sender's unique id for the file: at most ten basic-latin characters.
/// The invoice number already is unique; a long one is hashed.
String _progressive(String given, String number) {
  final clean = (given.isNotEmpty ? given : number).replaceAll(
    RegExp(r'[^A-Za-z0-9]'),
    '',
  );
  if (clean.isNotEmpty && clean.length <= 10) return clean;
  // The SHA-256 of the number: stable across runs and identical on the
  // web, where integers above 2^53 do not exist.
  return sha256
      .convert(utf8.encode(number))
      .toString()
      .substring(0, 10)
      .toUpperCase();
}

/// #4162 -- one supply position; a commercial line is stated exactly, or
/// refused as in CII and UBL (`structuredCommercialLine`), with the net the
/// server froze, signed as the line is.
DocumentLine _line(EInvoiceInput input, InvoiceLine line) {
  final exact = structuredCommercialLine(
    line,
    creditNote: input.invoice.isCreditNote,
    currency: input.invoice.currency,
  );
  return DocumentLine(
    text: input.lineText(line),
    quantity: line.quantity,
    grossMinor: line.amountCents,
    netMinor: line.authoritativeNetCents,
    vatPercent: line.vatPercent,
    vatCategory: line.vatCategory,
    nature: supplyNatureOf(line),
    placeCountry: line.isWorkAbroad ? line.exactFacts!.placeCountry : '',
    exact: exact == null
        ? null
        : DocumentLineExact(
            quantity: exact.quantity,
            unitCode: exact.unitCode,
            unitLabel: exact.unitLabel,
            unitPrice: exact.unitPrice,
          ),
  );
}
