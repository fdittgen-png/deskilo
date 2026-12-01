// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 -- a credit note's structured invoice (CII and UBL, type 381) states
// its lines (EN 16931 BR-16) as what it credits, positive, and each line names
// the line of the invoice it credits (BT-127) in the document's language.
// What it cannot cite is refused, never stated without its source. Expected
// figures are worked out by hand: one mug at 20.00 net, 20 % VAT.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _seller = InvoiceParty(
  name: 'pezenas1',
  street: '2 Place du Marché',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
  vatId: 'FR12812345678',
  legalId: '812345678',
  vatRegime: 'vat_registered',
);
const _buyer = InvoiceParty(
  name: 'Ana Martin',
  street: '1 Rue Test',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
);

/// A goods line as the server freezes it; a credit note's line (1043) keeps
/// its quantity positive and negates its amounts.
InvoiceLine _line(
  String id,
  String quantity,
  int net, {
  String credits = '',
  String price = '20',
}) {
  final tax = net ~/ 5;
  return invoiceLineFromSnapshot({
    'kind': 'goods',
    'label': 'Mugs',
    'amount_cents': net + tax,
    'vat_percent': 20,
    'vat_category': 'S',
    'commercial': {
      'version': 1,
      'line_id': id,
      if (credits.isNotEmpty) 'credits_line_id': credits,
      'quantity': quantity,
      'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
      'unit_price': {
        'amount': price,
        'currency': 'EUR',
        'basis': 'net',
        'base_quantity': '1',
      },
      'supply': 'goods',
      'tax_facts': <String, Object?>{},
      'amounts': {
        'currency': 'EUR',
        'net_minor': '$net',
        'tax_minor': '$tax',
        'gross_minor': '${net + tax}',
      },
    },
  });
}

Invoice _doc(String id, String number, List<InvoiceLine> lines) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: number,
  issuedAt: DateTime(2026, 11, 30),
  title: 'Mugs',
  lines: lines,
  totalCents: lines.fold(0, (s, l) => s + l.amountCents),
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '1 Rue Test',
  workspaceName: 'pezenas1',
  workspaceAddress: '2 Place du Marché',
  issuerName: 'Flo',
  signature: 'f' * 64,
  source: 'standalone',
);

final _sale = _doc('inv-sale', 'F-2026-0042', [
  _line('l-1', '3', 6000),
  _line('l-2', '1', 2000),
]);

Invoice _credit(List<InvoiceLine> lines) => _doc(
  'inv-credit',
  'AV-2026-0001',
  lines,
).copyWith(issuedAt: DateTime(2026, 12, 2), creditOfInvoiceId: _sale.id);

EInvoiceInput _input(
  Invoice invoice, {
  PrecedingInvoice? preceding,
  bool words = true,
}) => EInvoiceInput(
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
  invoice: invoice,
  seller: _seller,
  buyer: _buyer,
  lineText: (line) => line.label,
  reference: ActiveTaxReference.current,
  preceding: preceding ?? PrecedingInvoice.of(_sale),
  creditedLineNote: words ? const ReportStrings().creditedLine : null,
);

String _one(XmlNode d, String name) =>
    d.findAllElements(name, namespace: '*').single.innerText;

void main() {
  final credit = _credit([_line('c-1', '1', -2000, credits: 'l-2')]);

  test(
    'the preceding invoice numbers its stated lines as its own document does',
    () {
      expect(PrecedingInvoice.of(_sale).lineIds, ['l-1', 'l-2']);
    },
  );

  group('CII 381', () {
    late XmlDocument d;
    setUp(() => d = XmlDocument.parse(buildInvoiceCii(_input(credit))));

    test('states the line it credits, positive, with its source line (BR-16, BT-127)', () {
      expect(
        _one(
          d.findAllElements('ExchangedDocument', namespace: '*').single,
          'TypeCode',
        ),
        '381',
      );
      final line = d
          .findAllElements('IncludedSupplyChainTradeLineItem', namespace: '*')
          .single;
      expect(_one(line, 'Content'), 'Credits line 2 of invoice F-2026-0042');
      final qty = line.findAllElements('BilledQuantity', namespace: '*').single;
      expect([qty.innerText, qty.getAttribute('unitCode')], ['1', 'C62']);
      expect(_one(line, 'ChargeAmount'), '20.00');
      expect(_one(line, 'LineTotalAmount'), '20.00');
    });

    test('its totals are what it credits: 20.00 net, 4.00 VAT, 24.00, nothing prepaid', () {
      final sum = d
          .findAllElements(
            'SpecifiedTradeSettlementHeaderMonetarySummation',
            namespace: '*',
          )
          .single;
      expect(_one(sum, 'LineTotalAmount'), '20.00');
      expect(_one(sum, 'TaxBasisTotalAmount'), '20.00');
      expect(_one(sum, 'TaxTotalAmount'), '4.00');
      expect(_one(sum, 'GrandTotalAmount'), '24.00');
      expect(_one(sum, 'DuePayableAmount'), '24.00');
      expect(
        sum.findAllElements('TotalPrepaidAmount', namespace: '*'),
        isEmpty,
      );
      final tax = d
          .findAllElements('ApplicableHeaderTradeSettlement', namespace: '*')
          .single
          .findElements('ram:ApplicableTradeTax')
          .single;
      expect(_one(tax, 'CalculatedAmount'), '4.00');
      expect(_one(tax, 'BasisAmount'), '20.00');
    });

    test('still names the invoice it credits (BG-3)', () {
      final cited = d
          .findAllElements('InvoiceReferencedDocument', namespace: '*')
          .single;
      expect(_one(cited, 'IssuerAssignedID'), 'F-2026-0042');
    });
  });

  test('UBL CreditNote: the same line, its source line and its totals', () {
    final d = XmlDocument.parse(buildInvoiceUbl(_input(credit)));
    expect(d.rootElement.name.local, 'CreditNote');
    final line = d.findAllElements('cac:CreditNoteLine').single;
    expect([for (final e in line.childElements) e.localName].take(3), [
      'ID',
      'Note',
      'CreditedQuantity',
    ], reason: 'BT-127 sits where the schema orders it');
    expect(_one(line, 'Note'), 'Credits line 2 of invoice F-2026-0042');
    expect(_one(line, 'CreditedQuantity'), '1');
    expect(_one(line, 'LineExtensionAmount'), '20.00');
    expect(_one(line, 'PriceAmount'), '20.00');
    final total = d.findAllElements('cac:LegalMonetaryTotal').single;
    expect(_one(total, 'TaxExclusiveAmount'), '20.00');
    expect(_one(total, 'TaxInclusiveAmount'), '24.00');
    expect(_one(total, 'PayableAmount'), '24.00');
  });

  test('the note is in the words given: the document language', () {
    final d = XmlDocument.parse(
      buildInvoiceCii(
        EInvoiceInput(
          paymentReferenceRules: installedPaymentReferenceRules,
          nationalRules: installedNationalInvoiceRules,
          invoice: credit,
          seller: _seller,
          buyer: _buyer,
          lineText: (line) => line.label,
          reference: ActiveTaxReference.current,
          preceding: PrecedingInvoice.of(_sale),
          creditedLineNote: (line, number) =>
              'Avoir sur la ligne $line de la facture $number',
        ),
      ),
    );
    expect(
      _one(d, 'Content'),
      'Avoir sur la ligne 2 de la facture F-2026-0042',
    );
  });

  test('a legacy avoir now states its line too, positive (BR-16)', () {
    final avoir = _doc('inv-av', 'AV-2026-0002', const [
      InvoiceLine(
        kind: 'credit',
        label: 'Avoir',
        amountCents: -3000,
        vatPercent: 20,
      ),
    ]).copyWith(replacesNumber: 'INV-2026-0007');
    final d = XmlDocument.parse(
      buildInvoiceCii(
        EInvoiceInput(
          paymentReferenceRules: installedPaymentReferenceRules,
          nationalRules: installedNationalInvoiceRules,
          invoice: avoir,
          seller: _seller,
          buyer: _buyer,
          lineText: (line) => line.label,
          reference: ActiveTaxReference.current,
        ),
      ),
    );
    final line = d
        .findAllElements('IncludedSupplyChainTradeLineItem', namespace: '*')
        .single;
    expect(line.findAllElements('IncludedNote', namespace: '*'), isEmpty);
    expect(_one(line, 'LineTotalAmount'), '25.00');
    expect(_one(d, 'GrandTotalAmount'), '30.00');
    expect(_one(d, 'DuePayableAmount'), '30.00');
  });

  test('a negative month that nets payments keeps its charges-and-prepaid statement', () {
    final month = _doc('inv-m', 'INV-2026-0009', const [
      InvoiceLine(
        kind: 'subscription',
        label: '50',
        amountCents: 6000,
        vatPercent: 20,
      ),
      InvoiceLine(kind: 'payment', label: 'Virement', amountCents: -9000),
    ]);
    final d = XmlDocument.parse(
      buildInvoiceCii(
        EInvoiceInput(
          paymentReferenceRules: installedPaymentReferenceRules,
          nationalRules: installedNationalInvoiceRules,
          invoice: month,
          seller: _seller,
          buyer: _buyer,
          lineText: (line) => line.label,
          reference: ActiveTaxReference.current,
        ),
      ),
    );
    expect(_one(d, 'GrandTotalAmount'), '60.00');
    expect(_one(d, 'TotalPrepaidAmount'), '90.00');
    expect(_one(d, 'DuePayableAmount'), '-30.00');
  });

  group('what cannot be cited is refused, never stated without its source', () {
    final cases = <String, EInvoiceInput>{
      'a line the cited invoice does not have': _input(
        _credit([_line('c-1', '1', -2000, credits: 'l-9')]),
      ),
      'no words for the note': _input(credit, words: false),
      'a credit-note line that credits no line': _input(
        _credit([_line('c-1', '1', -2000)]),
      ),
      'a credit-note line with a positive net': _input(
        _credit([
          _line('c-1', '1', 2000, credits: 'l-2'),
          _line('c-2', '1', -4000, credits: 'l-1'),
        ]),
      ),
      'an invoice line that names a credited line': _input(
        _doc('inv-x', 'F-2026-0043', [_line('l-3', '1', 2000, credits: 'l-1')]),
      ),
    };
    for (final MapEntry(:key, :value) in cases.entries) {
      test(key, () {
        expect(
          () => buildInvoiceCii(value),
          throwsA(isA<CommercialOutputBlocked>()),
          reason: 'CII',
        );
        expect(
          () => buildInvoiceUbl(value),
          throwsA(isA<CommercialOutputBlocked>()),
          reason: 'UBL',
        );
      });
    }
  });
}
