// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Credit notes without VAT, for the test of the formats and for the samples the official validators read.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'building_abroad_documents.dart';

/// Why a document carries no VAT: the category of its lines, the regime of the seller, the reason it states and the
/// country of the customer (the seller's own when null).
typedef NoVatReason = ({String category, String regime, String says, String? buyer});

/// The reasons a business has to charge no VAT.
const Map<String, NoVatReason> noVatReasons = {
  'small business exemption': (category: 'E', regime: 'exempt', says: 'Small business exemption', buyer: null),
  'exempt supply': (category: 'E', regime: 'exempt', says: 'Exempt under art. 132', buyer: null),
  'outside the scope': (category: 'O', regime: 'not_subject', says: 'Outside the scope of VAT', buyer: null),
  'reverse charge': (category: 'AE', regime: 'vat_registered', says: '', buyer: 'DE'),
  'service outside the Union': (category: 'G', regime: 'vat_registered', says: '', buyer: 'US'),
};

/// The document of [lines] a business in [seller] writes for [reason]: an invoice, or a credit note when it comes to less
/// than nothing.
Invoice documentWithoutVat(String seller, NoVatReason reason, List<InvoiceLine> lines, {String number = 'F-1'}) {
  final invoice = abroadInvoice(seller, reason.buyer ?? seller, lines, number: number);
  final outside = reason.regime == 'not_subject';
  return invoice.copyWith(
    sellerParty: invoice.sellerParty!.copyWith(
      vatRegime: reason.regime,
      vatId: outside ? '' : invoice.sellerParty!.vatId,
      legalId: '01234567897',
      taxExemptionReason: reason.says,
      subdivision: seller == 'IT' ? 'MI' : '',
    ),
    // BR-O-02: a document outside the scope of VAT names no VAT number, the customer's neither
    buyerParty: outside ? invoice.buyerParty!.copyWith(vatId: '') : invoice.buyerParty,
  );
}

/// The credit note of a business in [seller] that gives back 100.00 net taxed at [percent] and 40.00 exempt.
Invoice mixedCreditNote(String seller, int percent) {
  final gross = -10000 - 100 * percent;
  final taxed = InvoiceLine(
    kind: 'service',
    label: 'Desk',
    amountCents: gross,
    vatPercent: percent.toDouble(),
    vatCategory: 'S',
  );
  final lines = [taxed, abroadLine(-4000, category: 'E')];
  return documentWithoutVat(seller, noVatReasons['exempt supply']!, lines).copyWith(
    vatTotals: [
      InvoiceVatTotal(
        percent: percent.toDouble(),
        category: 'S',
        grossCents: gross,
        netCents: -10000,
        vatCents: gross + 10000,
      ),
      const InvoiceVatTotal(percent: 0, category: 'E', grossCents: -4000, netCents: -4000, vatCents: 0),
    ],
  );
}

/// What a writer is given for [invoice].
EInvoiceInput inputWithoutVat(Invoice invoice) => EInvoiceInput(
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
  invoice: invoice,
  seller: invoice.sellerParty!,
  buyer: invoice.buyerParty!,
  lineText: (line) => line.label,
  reference: ActiveTaxReference.current,
  preceding: invoice.creditOfInvoiceId == null
      ? null
      : PrecedingInvoice.of(abroadInvoice('IT', 'IT', [abroadLine(20000)], number: 'F-0')),
  creditedLineNote: const ReportStrings().creditedLine,
);

/// The credit notes of the samples by the name their files carry; the national two are written by a business with a VAT
/// number, so what is outside the scope has none there.
const noVatCreditSamples = {
  'small': 'small business exemption',
  'exempt': 'exempt supply',
  'outside': 'outside the scope',
  'reverse': 'reverse charge',
  'world': 'service outside the Union',
};

/// Every sample of a credit note without VAT, and of one mixed with taxed lines, by file name.
Map<String, String> creditNoteWithoutVatSamples() {
  String sent(EInvoiceFormat format, Invoice invoice) => buildChannelEInvoiceXml(format, inputWithoutVat(invoice));
  final notes = {
    for (final MapEntry(:key, :value) in noVatCreditSamples.entries)
      key: (String seller) => documentWithoutVat(seller, noVatReasons[value]!, [
        abroadLine(-4000, category: noVatReasons[value]!.category),
      ]),
    'mixed': (String seller) => mixedCreditNote(seller, seller == 'PL' ? 23 : 22),
  };
  return {
    for (final MapEntry(key: name, value: note) in notes.entries) ...{
      'en16931-ubl-no-vat-credit-$name.xml': buildInvoiceUbl(inputWithoutVat(note('IT'))),
      'en16931-cii-no-vat-credit-$name.xml': buildInvoiceCii(inputWithoutVat(note('IT'))),
      if (name != 'outside') ...{
        'fatturapa-no-vat-credit-$name.xml': sent(EInvoiceFormat.fatturaPa, note('IT')),
        'ksef-fa3-no-vat-credit-$name.xml': sent(EInvoiceFormat.ksefFa3, note('PL')),
      },
    },
  };
}
