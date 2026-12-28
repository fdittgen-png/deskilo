// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invoices with work on buildings abroad, for the national formats and the reports.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// A line without VAT of [cents] in [category]: work on a building in [place] when one is named, else a service, or what
/// [supply] says, with the frozen [taxFacts]. A negative amount is a line of a credit note, naming the line it credits as the server always does.
InvoiceLine abroadLine(
  int cents, {
  String category = 'AE',
  String? place,
  String? supply,
  Map<String, Object?> taxFacts = const {},
}) => invoiceLineFromSnapshot({
  'kind': 'service',
  'quantity': 1,
  'label': 'Work',
  'amount_cents': cents,
  'vat_percent': 0,
  'vat_category': category,
  'commercial': {
    'version': 1,
    'line_id': '00000000-0000-4000-8000-000000000001',
    if (cents < 0) 'credits_line_id': '00000000-0000-4000-8000-000000000001',
    'position': 1,
    'description': 'Work',
    'quantity': '1',
    'unit': {'code': 'hour', 'label': 'h', 'un_ece_code': 'HUR'},
    'unit_price': {
      'amount': (cents.abs() / 100).toStringAsFixed(2),
      'currency': 'EUR',
      'basis': 'net',
      'base_quantity': '1',
    },
    'supply': supply ?? (place == null ? 'general' : 'property'),
    'tax_facts': taxFacts,
    'amounts': {'currency': 'EUR', 'net_minor': '$cents', 'tax_minor': '0', 'gross_minor': '$cents', 'rule': 'half_up_per_line'},
    'place_country': ?place,
  },
});

/// A business in [country] with a VAT number of its shape, and none outside the Union.
InvoiceParty abroadParty(String country) => InvoiceParty(
  name: 'Party $country',
  street: 'Street 1',
  city: 'City',
  postalCode: country == 'PL' ? '00-850' : '20121',
  country: country,
  vatRegime: 'vat_registered',
  vatId: switch (country) {
    'IT' => 'IT01234567897',
    'PL' => 'PL5260001246',
    'ES' => 'ESB12345674',
    'DE' => 'DE123456789',
    _ => '',
  },
);

/// An invoice of [lines] from a business in [seller] to one in [buyer], with one total per category as the server freezes them;
/// a credit note when the lines come to less than nothing.
Invoice abroadInvoice(String seller, String buyer, List<InvoiceLine> lines, {String number = 'F-1'}) {
  final sums = <String, int>{};
  for (final line in lines) {
    sums[line.vatCategory] = (sums[line.vatCategory] ?? 0) + line.amountCents;
  }
  final total = lines.fold(0, (sum, l) => sum + l.amountCents);
  return Invoice(
    id: number,
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: number,
    issuedAt: DateTime(2027, 2, 3),
    title: 'Work',
    lines: lines,
    vatTotals: [
      for (final e in sums.entries)
        InvoiceVatTotal(percent: 0, category: e.key, grossCents: e.value, netCents: e.value, vatCents: 0),
    ],
    totalCents: total,
    currency: 'EUR',
    memberName: 'Party $buyer',
    memberAddress: '',
    workspaceName: 'Party $seller',
    workspaceAddress: '',
    issuerName: 'Ana',
    signature: 'a' * 64,
    sellerParty: abroadParty(seller),
    buyerParty: abroadParty(buyer),
    creditOfInvoiceId: total < 0 ? 'credited' : null,
    replacesNumber: total < 0 ? 'F-0' : '',
  );
}
