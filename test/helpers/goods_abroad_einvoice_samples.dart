// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods sold to another country without VAT, for the samples the official validators read.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'building_abroad_documents.dart';
import 'credit_note_without_vat_documents.dart' show inputWithoutVat;

/// The words each kind of sale is without VAT by, as a business in Germany states them.
const _says = {
  'K': 'Steuerfreie innergemeinschaftliche Lieferung (§ 4 Nr. 1 Buchst. b, § 6a UStG)',
  'G': 'Steuerfreie Ausfuhrlieferung (§ 4 Nr. 1 Buchst. a, § 6 UStG)',
};

/// Goods of [cents] that went to [to] in [category], with the way the server froze on the line.
InvoiceLine _goods(int cents, {required String category, required String to}) => abroadLine(
  cents,
  category: category,
  supply: 'goods',
  taxFacts: {
    'free_of_vat': {
      'kind': category == 'K' ? 'union' : 'export',
      'from': 'DE',
      'to': to,
      'sender': 'carrier_business',
      'delivered_on': '2027-02-01',
      if (category == 'K') 'day': '2027-02-03',
    },
  },
);

/// The document of [lines] from a business in Germany to one in [buyer], each total with the reason it has no VAT.
Invoice _document(String buyer, List<InvoiceLine> lines) {
  final invoice = abroadInvoice('DE', buyer, lines);
  return invoice.copyWith(
    vatTotals: [
      for (final t in invoice.vatTotals)
        InvoiceVatTotal(
          percent: 0,
          category: t.category,
          grossCents: t.grossCents,
          netCents: t.netCents,
          vatCents: 0,
          exemptionReason: _says[t.category] ?? '',
        ),
    ],
  );
}

/// Every sample by the name its file carries: goods to a business in the Union, the same beside a service the customer owes
/// the VAT of, goods that left the Union, and the credit note of the first and the last.
final Map<String, Invoice> goodsAbroadDocuments = {
  'union': _document('PL', [_goods(95000, category: 'K', to: 'PL')]),
  'union-service': _document('PL', [_goods(95000, category: 'K', to: 'PL'), abroadLine(4000)]),
  'export': _document('CH', [_goods(95000, category: 'G', to: 'CH')]),
  'union-credit': _document('PL', [_goods(-95000, category: 'K', to: 'PL')]),
  'export-credit': _document('CH', [_goods(-95000, category: 'G', to: 'CH')]),
};

/// The documents in both syntaxes of the European standard, by file name.
Map<String, String> goodsAbroadSamples() => {
  for (final MapEntry(key: name, value: invoice) in goodsAbroadDocuments.entries) ...{
    'en16931-ubl-goods-$name.xml': buildInvoiceUbl(inputWithoutVat(invoice)),
    'en16931-cii-goods-$name.xml': buildInvoiceCii(inputWithoutVat(invoice)),
  },
};
