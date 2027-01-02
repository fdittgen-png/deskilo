// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invoice's lines and totals say before tax, for the shipped paper and
// for every design: the unit price and the heading of a line, the row of each
// tax, and what lines of money took off. Pure, as report_data.dart is.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart' show taxSchemeName;

import '../../../core/i18n/money_format.dart';
import '../../../core/i18n/rate_format.dart';
import 'invoice_line_text.dart';
import 'invoice_sales_tax.dart';

/// What the paper of [invoice] states of [line] besides its own price:
/// `unit_net`, the price of one unit before tax, and `group`, the number of
/// the invoice it was regrouped from, on the first line of each alone.
Map<String, Object?> lineBeforeTaxData(Invoice invoice, InvoiceLine line, MoneyFormat currency) {
  final at = invoice.lines.indexWhere((l) => identical(l, line));
  final before = at > 0 ? invoice.lines[at - 1].sourceNumber : '';
  return {
    'unit_net': lineUnitNetText(line, currency,
        netCents: invoice.isSalesTax ? invoice.quotedCents(line) : line.authoritativeNetCents),
    'group': line.sourceNumber == before ? '' : line.sourceNumber,
  };
}

/// The marks the shipped totals are worded by: `vat_lines`, whether the lines
/// carry a VAT rate (a sales tax is stated under them, never beside), and
/// `taken_off`, what lines of money took off the total, or ''.
Map<String, Object?> invoiceTotalMarks(Invoice invoice, MoneyFormat currency) => {
  'vat_lines': !invoice.isSalesTax && invoice.vatTotals.any((t) => t.vatCents != 0),
  // a document of money alone has no sales to take it off: its total says it
  'taken_off': invoice.takenOffCents == 0 || invoice.chargesCents == 0 ? '' : currency.formatMinor(invoice.takenOffCents),
};

/// The taxes of [invoice] as `vat` iterates them: rate, base and amount. A tax
/// that goes by its own name (a province's, a state's) says it in `caption`,
/// which the word for VAT then does not precede.
List<Map<String, Object?>> invoiceTaxRows(ReportStrings strings, Invoice invoice, MoneyFormat currency) {
  String rate(double percent) => ratePercentText(percent, locale: strings.formatLocale);
  return [
    for (final t in invoice.vatTotals.where((t) => t.vatCents > 0))
      // #2361 — a Canadian total states its GST / HST / QST apart, each on
      // its own base: GST 5 % 50.00, QST 9,975 % 99.75.
      if (t.components.isEmpty)
        {
          'rate': rate(t.percent),
          'net': currency.formatMinor(t.netCents),
          'amount': currency.formatMinor(t.vatCents),
        }
      else
        for (final c in t.components)
          // #2362 -- a sales tax goes by the jurisdiction that levies it.
          if ('${c.name.isNotEmpty ? c.name : taxSchemeName(c.scheme, strings.localeName ?? '')} ${rate(c.percent)}' case final named)
            {
              'rate': named,
              'caption': named,
              'net': currency.formatMinor(c.baseCents),
              'amount': currency.formatMinor(c.taxCents),
            },
  ];
}
