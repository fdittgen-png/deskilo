// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 — what a quote's document prints: the customer in the address window,
// the quote's reference (never an invoice number: nothing was invoiced), its
// date and how long it is valid, its lines and what they come to as the issuer
// froze them when the revision was sent, the VAT per rate, the notes. Pure:
// the words and the formats come in; the amounts are the sent revision's own,
// never worked out again here.
library;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies, isoDay;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:intl/intl.dart';

import '../../../core/i18n/money_format.dart';
import 'customer_quote.dart';
import 'customer_quote_lines.dart';
import 'invoice_line_text.dart' show netOfOneUnit;
import 'no_vat_notes.dart';
import 'previewed_document.dart';
import 'report_data_marks.dart';
import 'standalone_invoice.dart';

/// How the document writes an amount (minor units), a day, an exact decimal
/// (a quantity, a unit price) and the rate of a tax, in the reader's locale.
typedef QuoteFormats = ({
  String Function(int minor) money,
  String Function(DateTime day) date,
  String Function(String decimal) quantity,
  String Function(String decimal) price,
  String Function(double percent) percent,
  // #5281 -- a quantity of a composer unit (hour, day, piece, job) in the document's words and number; null for any other unit
  String? Function(String unitCode, num count) unitQuantity,
  // how many minor units of the currency make one major
  int minorPerMajor,
});

/// The formats of a document written in [language] with the number
/// conventions of [formatLocale], amounts in [currency].
QuoteFormats quoteFormatsFor({
  required String language,
  required String formatLocale,
  required String currency,
  String? Function(String unitCode, num count) unitQuantity = _noUnitWords,
}) {
  final money = moneyFormat(currency, locale: formatLocale);
  final day = DateFormat.yMMMd(language);
  // Exact decimals as entered on the quote: a quantity as it is, a price with
  // the currency's places at least and six at most.
  final quantity = NumberFormat('#,##0.######', formatLocale);
  final rate = NumberFormat.percentPattern(formatLocale)
    ..minimumFractionDigits = 0
    ..maximumFractionDigits = 2;
  return (
    money: money.formatMinor,
    date: day.format,
    quantity: (text) => quantity.format(num.tryParse(text) ?? 0),
    price: (text) => money.formatUnitPrice(num.tryParse(text) ?? 0),
    percent: (percent) => rate.format(percent / 100),
    unitQuantity: unitQuantity,
    minorPerMajor: Currencies.minorPerMajor(currency),
  );
}

String? _noUnitWords(String unitCode, num count) => null;

/// #4855 -- why [revision] charges no tax when its buyer self-assesses it (its frozen lines are reverse-charged): the
/// mention an invoice prints, in the words of [sellerCountry] on the day it was issued and in those of the document's language
/// ([strings]); '' for any other revision.
String quoteExemptionReason(
  ReportStrings strings,
  QuoteRevision revision, {
  required String sellerCountry,
  required TaxReferenceSet reference,
}) => revision.frozen.any((l) => l.vatCategory == uncl5305ReverseCharge)
    ? printedReverseChargeNote(
        strings,
        sellerCountry,
        asOf: isoDay(revision.issuedOn),
        reference: reference,
      )
    : '';

/// The customer as the window and the address block print them.
typedef QuoteCustomer = ({String name, String address});

/// #4715 -- the payment clauses a quote prints, in the words an invoice prints them (`legalMentionData`).
const quotePaymentClauseKeys = ['payment_terms', 'escompte', 'late_penalty', 'recovery_indemnity'];

/// The data of [revision] of [quote] to its customer for the `quote` kind,
/// under [letterhead] (the space's name and address). The payment clauses
/// (#4715, [quotePaymentClauseKeys]) are empty: the print lays the clauses of
/// the terms the revision names, else the customer's, over them.
Map<String, Object?> quoteReportData(
  CustomerQuote quote,
  QuoteRevision revision, {
  required QuoteCustomer customer,
  required QuoteFormats format,
  required String issuedBy,
  Map<String, Object?> letterhead = const {},
}) {
  final lines = revision.lines;
  final amounts = revision.amounts;
  final rows = <Map<String, Object?>>[
    for (final (i, line) in lines.indexed)
      documentRow(line, i < amounts.length ? amounts[i] : null, format),
  ];
  final net = amounts.fold<int>(0, (sum, a) => sum + a.netCents);
  final tax = amounts.fold<int>(0, (sum, a) => sum + a.taxCents);
  final total = revision.totals?.totalCents ?? net + tax;
  return {
    ...letterhead,
    'number': quote.reference ?? '',
    'issued': format.date(revision.issuedOn),
    'valid_until': format.date(revision.validUntil),
    'issued_by': issuedBy,
    'client_name': customer.name,
    'client_address': customer.address,
    'purchase_order': revision.purchaseOrder,
    'buyer_reference': revision.buyerReference,
    ...deliveryTermData(revision.header.handover, lines),
    'lines': rows,
    'net_total': format.money(net),
    'vat_total': format.money(tax),
    'has_vat': tax != 0,
    'vat_lines': tax != 0,
    'vat': documentVatRows(revision.frozen, format),
    'total': format.money(total),
    'note': revision.notes,
    for (final key in quotePaymentClauseKeys) key: '',
  };
}

/// A line as a quote or an order prints it (#4623): its number (#4996, as stored), label, quantity with unit, unit price
/// and net amount.
Map<String, Object?> documentRow(
  StandaloneLine line,
  QuoteLineAmounts? amounts,
  QuoteFormats format,
) => {
  'no': line.lineNo ?? '',
  'label': line.description,
  'qty': _quantityText(line, format),
  'unit_price': format.price(line.unitPrice),
  'unit_net': amounts == null || !line.grossPrice ? format.price(line.unitPrice) : _unitNet(line, amounts, format),
  'amount': amounts == null ? '' : format.money(amounts.netCents),
};

/// What one unit of [line] costs before tax where its price was entered with the tax in it: its net amount over its
/// quantity, to four places at most, which is as far as a reader multiplies it back by hand.
String _unitNet(StandaloneLine line, QuoteLineAmounts amounts, QuoteFormats format) {
  final net = netOfOneUnit(amounts.netCents, line.quantityValue ?? 1, minorPerMajor: format.minorPerMajor);
  return format.price('$net');
}

/// #5281 -- a composer unit in the document's language and number ("2,5 heures"), a unit the business named itself as named.
String _quantityText(StandaloneLine line, QuoteFormats format) {
  final count = line.quantityValue;
  final words = count == null ? null : format.unitQuantity(line.unitCode, count);
  return words ??
      [
        format.quantity(line.quantity),
        if (line.unitLabel.isNotEmpty) line.unitLabel,
      ].join(' ');
}

/// The sums per rate: what the lines freeze, grouped the way the invoice's
/// breakdown is (the highest rate first) -- the one function the conversion
/// preview uses too, and the order confirmation (#4623).
List<Map<String, Object?>> documentVatRows(
  List<InvoiceLine> frozen,
  QuoteFormats format,
) => [
  for (final total in vatTotalsOfLines(frozen))
    {
      'rate': format.percent(total.percent),
      'net': format.money(total.netCents),
      'amount': format.money(total.vatCents),
    },
];
