// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 -- the national profiles (FatturaPA, KSeF FA(3)) and the SAF-T book
// state a commercial line's exact quantity, its unit and its entered net
// price with the net the server froze, never the integer default; a credit
// note of such a line reaches them too (TD04 positive, KOR as the change).
// What CII and UBL refuse, they refuse. Figures are worked out by hand.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _sellerIt = InvoiceParty(
  name: 'Spazio Prova S.r.l.',
  street: 'Via Roma 1',
  city: 'Milano',
  postalCode: '20121',
  country: 'IT',
  subdivision: 'MI',
  vatId: 'IT01234567897',
  vatRegime: 'vat_registered',
);
const _buyerIt = InvoiceParty(
  name: 'Studio Nord S.r.l.',
  street: 'Corso Italia 10',
  city: 'Torino',
  postalCode: '10121',
  country: 'IT',
  vatId: 'IT09876543217',
  endpointId: 'KRRH6B9',
);
const _sellerPl = InvoiceParty(
  name: 'Przestrzen Testowa Sp. z o.o.',
  street: 'ul. Prosta 1',
  city: 'Warszawa',
  postalCode: '00-850',
  country: 'PL',
  vatId: 'PL5260001246',
  vatRegime: 'vat_registered',
);
const _buyerPl = InvoiceParty(
  name: 'Pracownia Polnoc Sp. z o.o.',
  street: 'ul. Dluga 5',
  city: 'Krakow',
  postalCode: '31-147',
  country: 'PL',
  vatId: 'PL6750001923',
);

/// A measured goods line as the server freezes it; a credit note's line
/// (1043:316-318) keeps its quantity positive and negates its amounts.
InvoiceLine _line(
  String id,
  String quantity,
  String price,
  int net,
  int tax, {
  String currency = 'EUR',
  String unitCode = 'KGM',
  String credits = '',
  int percent = 20,
}) => invoiceLineFromSnapshot({
  'kind': 'goods',
  'label': 'Beans',
  'amount_cents': net + tax,
  'vat_percent': percent,
  'vat_category': 'S',
  'commercial': {
    'version': 1,
    'line_id': id,
    if (credits.isNotEmpty) 'credits_line_id': credits,
    'quantity': quantity,
    'unit': {'code': 'kg', 'un_ece_code': unitCode, 'label': 'kg'},
    'unit_price': {
      'amount': price,
      'currency': currency,
      'basis': 'net',
      'base_quantity': '1',
    },
    'supply': 'goods',
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': currency,
      'net_minor': '$net',
      'tax_minor': '$tax',
      'gross_minor': '${net + tax}',
    },
  },
});

Invoice _doc(
  String number,
  List<InvoiceLine> lines, {
  String currency = 'EUR',
  double percent = 20,
  String? creditOf,
}) {
  final net = lines.fold(0, (s, l) => s + l.authoritativeNetCents);
  final gross = lines.fold(0, (s, l) => s + l.amountCents);
  return Invoice(
    id: 'inv-$number',
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: number,
    issuedAt: DateTime(2026, 11, 30),
    title: 'Beans',
    lines: lines,
    vatTotals: [
      InvoiceVatTotal(
        percent: percent,
        category: 'S',
        grossCents: gross,
        netCents: net,
        vatCents: gross - net,
      ),
    ],
    totalCents: gross,
    currency: currency,
    memberName: 'Buyer',
    memberAddress: '',
    workspaceName: 'Seller',
    workspaceAddress: '',
    issuerName: 'Flo',
    signature: 'f' * 64,
    source: 'standalone',
    creditOfInvoiceId: creditOf,
  );
}

EInvoiceInput _input(
  Invoice invoice,
  InvoiceParty seller,
  InvoiceParty buyer, {
  Invoice? preceding,
}) => EInvoiceInput(
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
  invoice: invoice,
  seller: seller,
  buyer: buyer,
  lineText: (line) => invoiceLineText(const ReportStrings(), line),
  reference: ActiveTaxReference.current,
  preceding: preceding == null ? null : PrecedingInvoice.of(preceding),
  creditedLineNote: const ReportStrings().creditedLine,
);

List<String> _children(XmlElement e, List<String> names) => [
  for (final name in names)
    '$name=${e.findElements(name).map((x) => x.innerText).join()}',
];

void main() {
  // 0.75 kg at 12.00 net, 20 %: net 9.00, VAT 1.80.
  final sale = _doc('F-2026-0042', [_line('L-1', '0.75', '12', 900, 180)]);
  // Its credit note of 0.5 kg: net 6.00, VAT 1.20, negated as frozen.
  final credit = _doc('AV-2026-0001', [
    _line('C-1', '0.5', '12', -600, -120, credits: 'L-1'),
  ], creditOf: sale.id);

  group('FatturaPA', () {
    XmlElement line(Invoice invoice, {Invoice? preceding}) => XmlDocument.parse(
      buildChannelEInvoiceXml(
        EInvoiceFormat.fatturaPa,
        _input(invoice, _sellerIt, _buyerIt, preceding: preceding),
      ),
    ).findAllElements('DettaglioLinee').single;

    test('states 0.75 kg at 12.00, never the integer default', () {
      expect(
        _children(line(sale), [
          'Quantita',
          'UnitaMisura',
          'PrezzoUnitario',
          'PrezzoTotale',
        ]),
        [
          'Quantita=0.75',
          'UnitaMisura=kg',
          'PrezzoUnitario=12.00',
          'PrezzoTotale=9.00',
        ],
      );
    });

    test('its TD04 credit note states the 0.5 kg it credits, positive', () {
      final d = XmlDocument.parse(
        buildChannelEInvoiceXml(
          EInvoiceFormat.fatturaPa,
          _input(credit, _sellerIt, _buyerIt, preceding: sale),
        ),
      );
      expect(d.findAllElements('TipoDocumento').single.innerText, 'TD04');
      expect(
        _children(d.findAllElements('DettaglioLinee').single, [
          'Quantita',
          'PrezzoUnitario',
          'PrezzoTotale',
        ]),
        ['Quantita=0.50', 'PrezzoUnitario=12.00', 'PrezzoTotale=6.00'],
      );
      expect(
        d
            .findAllElements('DatiFattureCollegate')
            .single
            .findElements('IdDocumento')
            .single
            .innerText,
        'F-2026-0042',
      );
    });
  });

  group('KSeF FA(3)', () {
    final saleZl = _doc(
      'FV/2026/42',
      [_line('L-1', '0.75', '12', 900, 207, currency: 'PLN', percent: 23)],
      currency: 'PLN',
      percent: 23,
    );
    final kor = _doc(
      'KOR/2026/1',
      [
        _line(
          'C-1',
          '0.5',
          '12',
          -600,
          -138,
          currency: 'PLN',
          percent: 23,
          credits: 'L-1',
        ),
      ],
      currency: 'PLN',
      percent: 23,
      creditOf: saleZl.id,
    );
    XmlDocument doc(Invoice invoice, {Invoice? preceding}) => XmlDocument.parse(
      buildChannelEInvoiceXml(
        EInvoiceFormat.ksefFa3,
        _input(invoice, _sellerPl, _buyerPl, preceding: preceding),
      ),
    );
    List<String> row(XmlDocument d) => _children(
      d.findAllElements('FaWiersz').single,
      ['P_8A', 'P_8B', 'P_9A', 'P_11'],
    );

    test('states 0.75 kg at 12.00, never "szt." and an integer', () {
      expect(row(doc(saleZl)), [
        'P_8A=kg',
        'P_8B=0.75',
        'P_9A=12.00',
        'P_11=9.00',
      ]);
    });

    test('its KOR states the change: -0.5 kg at 12.00, citing the invoice', () {
      final d = doc(kor, preceding: saleZl);
      expect(d.findAllElements('RodzajFaktury').single.innerText, 'KOR');
      expect(row(d), ['P_8A=kg', 'P_8B=-0.5', 'P_9A=12.00', 'P_11=-6.00']);
      expect(
        d.findAllElements('NrFaKorygowanej').single.innerText,
        'FV/2026/42',
      );
    });
  });

  group('SAF-T', () {
    XmlDocument file(Invoice invoice) => XmlDocument.parse(
      buildSafTFile(
        SafTRequest(
          invoices: [invoice],
          matches: const {},
          company: const InvoiceParty(
            name: 'pezenas1',
            street: '2 Place du Marché',
            city: 'Pézenas',
            postalCode: '34120',
            country: 'FR',
            legalId: '812345678',
          ),
          currency: 'EUR',
          softwareVersion: safTSoftwareVersion,
          createdAt: DateTime(2026, 12),
          lineText: (line) => invoiceLineText(const ReportStrings(), line),
          reference: ActiveTaxReference.current,
        ),
      ),
    );
    String amountOf(XmlElement e, String name) =>
        e.findAllElements(name).single.innerText;
    int cents(String text) => (double.parse(text) * 100).round();

    test('a line states its exact quantity, unit and entered price', () {
      final line = file(sale).findAllElements('Line').first;
      expect(
        _children(line, [
          'Quantity',
          'UnitOfMeasure',
          'UnitPrice',
          'CreditAmount',
        ]),
        [
          'Quantity=0.75',
          'UnitOfMeasure=KGM',
          'UnitPrice=12.00',
          'CreditAmount=9.00',
        ],
      );
    });

    test('the lines sum exactly to the totals with decimal quantities', () {
      // 0.75 × 10.01 = 7.5075 → 7.51 (VAT 1.502 → 1.50); 0.333333 × 10.01 =
      // 3.3366… → 3.34 (VAT 0.668 → 0.67); 0.999999 × 0.07 = 0.0699… → 0.07
      // (VAT 0.014 → 0.01). Net 10.92, VAT 2.18.
      final invoice = _doc('F-2026-0043', [
        _line('L-1', '0.75', '10.01', 751, 150),
        _line('L-2', '0.333333', '10.01', 334, 67),
        _line('L-3', '0.999999', '0.07', 7, 1),
      ]);
      final d = file(invoice);
      final lines = d
          .findAllElements('Invoice')
          .single
          .findElements('Line')
          .toList();
      expect(lines.map((l) => amountOf(l, 'Quantity')), [
        '0.75',
        '0.333333',
        '0.999999',
      ]);
      final totals = d.findAllElements('DocumentTotals').single;
      expect(
        lines.fold(0, (s, l) => s + cents(amountOf(l, 'CreditAmount'))),
        cents(amountOf(totals, 'NetTotal')),
      );
      expect(
        lines.fold(0, (s, l) => s + cents(amountOf(l, 'TaxAmount'))),
        cents(amountOf(totals, 'TaxPayable')),
      );
      expect(amountOf(totals, 'NetTotal'), '10.92');
      expect(amountOf(totals, 'TaxPayable'), '2.18');
    });
  });

  test('what CII and UBL refuse, the national profiles and SAF-T refuse', () {
    final noCode = _doc('F-2026-0044', [
      _line('L-1', '0.75', '12', 900, 180, unitCode: ''),
    ]);
    expect(
      () => buildChannelEInvoiceXml(
        EInvoiceFormat.fatturaPa,
        _input(noCode, _sellerIt, _buyerIt),
      ),
      throwsA(isA<CommercialOutputBlocked>()),
    );
    expect(
      () => buildSafTFile(
        SafTRequest(
          invoices: [noCode],
          matches: const {},
          company: _sellerIt,
          currency: 'EUR',
          softwareVersion: safTSoftwareVersion,
          createdAt: DateTime(2026, 12),
          lineText: (line) => line.label,
          reference: ActiveTaxReference.current,
        ),
      ),
      throwsA(isA<CommercialOutputBlocked>()),
    );
  });
}
