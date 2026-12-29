// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods sold to a business in another member state without VAT: the structured invoice says the number of both sides, the day of
// delivery and the country, the return and the books state the sale on the day the line froze, and what is missing is named.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/goods_abroad.dart';
import 'package:deskilo/features/money/domain/no_vat_notes.dart';
import 'package:deskilo/features/money/presentation/standalone/line_no_vat_reason.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'support/datev_collective.dart';

const _seller = InvoiceParty(
  name: 'COWORKONTI',
  street: '4 avenue de Castelnau',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
  legalId: '10825191900016',
  vatId: 'FR40303265045',
);
const _buyer = InvoiceParty(
  name: 'Kunde GmbH',
  company: 'Kunde GmbH',
  street: 'Hauptstr. 1',
  city: 'Berlin',
  postalCode: '10115',
  country: 'DE',
  vatId: 'DE123456789',
);
const _mark = <String, Object?>{
  'kind': 'union', 'from': 'FR', 'to': 'DE', 'sender': 'business', 'delivered_on': '2026-09-04', 'day': '2026-09-06', //
};

/// A line of goods of ten euros in [category] with the frozen facts [mark].
InvoiceLine _line({Map<String, Object?>? mark = _mark, String category = 'K', int cents = 1000}) => invoiceLineFromSnapshot({
  'kind': 'service',
  'label': 'Mugs',
  'quantity': 1,
  'amount_cents': cents,
  'vat_percent': category == 'S' ? 20 : 0,
  'vat_category': category,
  'commercial': {
    'version': 1,
    'line_id': 'L-1',
    'quantity': cents < 0 ? '-1' : '1',
    'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
    'unit_price': {'amount': '10', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
    'supply': 'goods',
    'tax_facts': {'free_of_vat': ?mark},
    'amounts': {'currency': 'EUR', 'net_minor': '$cents', 'tax_minor': '0', 'gross_minor': '$cents'},
  },
});

/// An invoice of the 6th of September with [lines], all of them without VAT.
Invoice _invoice(List<InvoiceLine> lines) {
  final cents = lines.fold(0, (sum, l) => sum + l.amountCents);
  return Invoice(
    id: 'inv-1',
    workspaceId: 'ws-1',
    memberId: 'm1',
    number: 'F-2026-0001',
    issuedAt: DateTime(2026, 9, 6),
    title: 'T',
    lines: lines,
    totalCents: cents,
    currency: 'EUR',
    memberName: 'Kunde GmbH',
    memberAddress: '',
    workspaceName: 'COWORKONTI',
    workspaceAddress: '',
    issuerName: 'Flo',
    signature: 'f' * 64,
    sellerParty: _seller,
    buyerParty: _buyer,
    vatTotals: [
      InvoiceVatTotal(percent: 0, category: 'K', grossCents: cents, netCents: cents, vatCents: 0,
          exemptionReason: 'Exonération de TVA, article 262 ter, I du CGI'),
    ],
  );
}

/// What the structured invoice is written from.
EInvoiceInput _input(Invoice invoice) => EInvoiceInput(
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
  invoice: invoice,
  seller: _seller,
  buyer: _buyer,
  lineText: (l) => l.label,
  reference: ActiveTaxReference.current,
);

/// What the check names for [invoice] and [buyer].
List<EInvoiceGap> _gaps(Invoice invoice, {InvoiceParty buyer = _buyer}) => checkEInvoiceReadiness(
  account: installedInvoiceAccount(),
  invoice: invoice,
  seller: _seller,
  buyer: buyer,
  reference: ActiveTaxReference.current,
).gaps;

/// The text of every [name] below [node].
List<String> _texts(XmlNode node, String name) => [for (final e in node.findAllElements(name, namespace: '*')) e.innerText.trim()];

void main() {
  test('the check passes with both numbers, the day and the country, and names each that is missing', () {
    expect(_gaps(_invoice([_line()])).where((g) => g.isBlocking), isEmpty);
    expect(
      _gaps(_invoice([_line()]), buyer: const InvoiceParty(name: 'Kunde GmbH', street: 'Hauptstr. 1', city: 'Berlin', postalCode: '10115', country: 'DE')),
      contains(EInvoiceGap.missingBuyerVatId),
    );
    for (final gone in ['to', 'delivered_on']) {
      expect(_gaps(_invoice([_line(mark: {..._mark}..remove(gone))])), contains(EInvoiceGap.missingUnionDelivery), reason: gone);
    }
    expect(_gaps(_invoice([_line(), _line(mark: {..._mark, 'to': 'AT'})])), contains(EInvoiceGap.missingUnionDelivery),
        reason: 'one document states one country');
    expect(EInvoiceGap.missingUnionDelivery.isBlocking, isTrue);
  });

  test('UBL states the category, its code, the last day of delivery and the country', () {
    final doc = XmlDocument.parse(buildInvoiceUbl(_input(_invoice([_line(), _line(mark: {..._mark, 'delivered_on': '2026-09-02'})]))));
    expect(_texts(doc, 'TaxExemptionReasonCode'), ['VATEX-EU-IC']);
    expect(_texts(doc, 'TaxExemptionReason'), ['Exonération de TVA, article 262 ter, I du CGI']);
    final delivery = doc.findAllElements('Delivery', namespace: '*').single;
    expect([_texts(delivery, 'ActualDeliveryDate'), _texts(delivery, 'IdentificationCode')], [['2026-09-04'], ['DE']]);
    final order = [for (final e in doc.rootElement.childElements) e.name.local];
    expect(order.indexOf('Delivery'), greaterThan(order.indexOf('AccountingCustomerParty')));
    expect(order.indexOf('Delivery'), lessThan(order.indexOf('TaxTotal')));
  });

  test('CII states the same', () {
    final doc = XmlDocument.parse(buildInvoiceCii(_input(_invoice([_line()]))));
    expect(_texts(doc, 'ExemptionReasonCode').toSet(), {'VATEX-EU-IC'});
    final delivery = doc.findAllElements('ApplicableHeaderTradeDelivery', namespace: '*').single;
    expect([_texts(delivery, 'DateTimeString'), _texts(delivery, 'CountryID')], [['20260904'], ['DE']]);
  });

  test('the printed invoice keeps the sentence of the goods beside the note of its services, once', () {
    const sentence = 'Exonération de TVA, article 262 ter, I du CGI';
    final goods = goodsReasonsOf(_invoice([_line()]));
    expect(goods, [sentence]);
    Object? said(String reason) => withGoodsReasons({'exemption_reason': reason, 'other': 'x'}, goods)['exemption_reason'];
    expect([said('Autoliquidation'), said(sentence), said('')], ['Autoliquidation\n$sentence', sentence, sentence]);
  });

  test('the DATEV file names the VAT number of the customer beside the sale', () {
    final rows = buildDatevFile(DatevRequest(
      currency: 'EUR',
      detail: datevCollective,
      invoices: [_invoice([_line()])],
      matches: const {},
      accounts: DatevAccounts(reference: ActiveTaxReference.current, chartCountry: 'DE'),
      from: DateTime(2026),
      to: DateTime(2026, 12, 31),
      generatedAt: DateTime(2027, 1, 5),
      consultantNumber: '1001',
      clientNumber: '20002',
      dayOf: WorkspaceTime.dateOf,
    )).split('\r\n').skip(2).where((l) => l.isNotEmpty).map((l) => l.split(';'));
    expect([for (final r in rows) (r[0], r[39])], [('10,00', '"DE123456789"')]);
  });

  test('a line says why it has no VAT', () {
    final l = AppLocalizationsEn();
    expect(lineNoVatReason(l, _line()), contains('another EU country'));
    expect(lineNoVatReason(l, _line(category: 'G', mark: {..._mark, 'kind': 'export', 'to': 'CH'}..remove('day'))), contains('leave the EU'));
  });

  test('the two answers without VAT can be invoiced, and a word of a later server allows nothing', () {
    expect([for (final word in ['ok', 'free_union', 'free_export', 'home_vat', 'territory']) GoodsAbroadAnswer.of(word).invoiced],
        [true, true, true, false, false]);
  });

  test('the sale is stated on the day it froze, whatever rule the return follows', () {
    for (final rule in VatTaxPointRule.values) {
      final points = taxPointsOf(_invoice([_line(mark: {..._mark, 'day': '2026-09-15'})]), const [],
          basis: VatTaxPointBasis(rule).forReturnOf('FR'), reference: ActiveTaxReference.current, dayOf: (d) => d);
      expect([for (final p in points) (p.on, p.netCents, p.category)], [(DateTime(2026, 9, 15), 1000, 'K')], reason: rule.name);
    }
  });
}
