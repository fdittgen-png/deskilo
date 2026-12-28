// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit invoice and the final invoice that takes it off, in both electronic formats: the type of the document, the
// deduction as a quantity below zero at a price above zero, the reference to the deposit invoice, and totals that add up.
// WRITE_GOLDEN=true in the environment writes the files under test/goldens again.
import 'dart:io';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

import 'support/deposit_documents.dart';

/// The deposit invoice as a later document names it.
PrecedingInvoice _depositOf(List<DepositAmounts> deposit) => PrecedingInvoice.of(depositInvoice(deposit));

/// The final invoice of [goods] less [deposit], with the reference it needs.
EInvoiceInput _final(List<DepositAmounts> goods, List<DepositAmounts> deposit, {String replaces = ''}) =>
    depositInput(finalInvoice(goods, deposit, replaces: replaces), deposits: [_depositOf(deposit)]);

/// The credit note of [original] with the reference it needs.
EInvoiceInput _credit(Invoice original, {bool Function(InvoiceLine line)? only}) =>
    depositInput(creditNoteOf(original, only: only), preceding: PrecedingInvoice.of(original));

/// The texts of every [name] under [xml], whatever its prefix.
List<String> _all(String xml, String name) =>
    [for (final e in XmlDocument.parse(xml).descendantElements.where((e) => e.name.local == name)) e.innerText.trim()];

/// The type code of the document in [xml].
String _type(String xml) => XmlDocument.parse(xml).rootElement.name.local == 'CrossIndustryInvoice'
    ? _all(xml, 'TypeCode').first
    : [..._all(xml, 'InvoiceTypeCode'), ..._all(xml, 'CreditNoteTypeCode')].single;

/// Quantity, unit price and net of every line of [xml], in either format.
List<(String, String, String)> _lines(String xml) {
  String one(XmlElement line, Set<String> names) =>
      line.descendantElements.firstWhere((e) => names.contains(e.name.local)).innerText;
  return [
    for (final line in XmlDocument.parse(xml).descendantElements.where(
      (e) => const {'InvoiceLine', 'CreditNoteLine', 'IncludedSupplyChainTradeLineItem'}.contains(e.name.local),
    ))
      (
        one(line, {'InvoicedQuantity', 'CreditedQuantity', 'BilledQuantity'}),
        one(line, {'PriceAmount', 'ChargeAmount'}),
        one(line, {'LineExtensionAmount', 'LineTotalAmount'}),
      ),
  ];
}

/// Net, tax, gross and what is to be paid, as [xml] states them for the whole document.
List<String> _totals(String xml) {
  final ubl = !xml.contains('CrossIndustryInvoice');
  return [
    for (final name in ubl
        ? const ['TaxExclusiveAmount', 'TaxAmount', 'TaxInclusiveAmount', 'PayableAmount']
        : const ['TaxBasisTotalAmount', 'TaxTotalAmount', 'GrandTotalAmount', 'DuePayableAmount'])
      _all(xml, name).first,
  ];
}

/// Both formats of [input] by name.
Map<String, String> _both(EInvoiceInput input) => {'ubl': buildInvoiceUbl(input), 'cii': buildInvoiceCii(input)};

void main() {
  group('the files, to the byte', () {
    final documents = {
      'deposit_one_rate': depositInput(depositInvoice(oneRateDeposit)),
      'deposit_two_rates': depositInput(depositInvoice(twoRateDeposit)),
      'final_one_rate': _final(oneRateGoods, oneRateDeposit),
      'final_two_rates': _final(twoRateGoods, twoRateDeposit),
    };
    for (final MapEntry(key: name, value: input) in documents.entries) {
      for (final (format, build) in [('ubl', buildInvoiceUbl), ('cii', buildInvoiceCii)]) {
        test('${name}_$format', () {
          final xml = build(input);
          final golden = File('test/goldens/${name}_$format.xml');
          if (Platform.environment['WRITE_GOLDEN'] == 'true') golden.writeAsStringSync(xml);
          expect(xml, golden.readAsStringSync());
        });
      }
    }
  });

  test('a deposit invoice states the day its money came in as the day of the VAT, where it is not its own day', () {
    final received = _both(depositInput(depositInvoice(twoRateDeposit, receivedOn: '2026-11-27')));
    expect(received['ubl'], matches(RegExp(r'</cbc:InvoiceTypeCode>\s*<cbc:TaxPointDate>2026-11-27</cbc:TaxPointDate>\s*<cbc:DocumentCurrencyCode>')));
    final days = RegExp(r'<ram:TaxPointDate>\s*<udt:DateString format="102">20261127</udt:DateString>\s*</ram:TaxPointDate>\s*<ram:RateApplicablePercent>');
    // two rates, one day: the rules of EN 16931 for CII refuse a second one (CII-SR-461)
    expect(received['cii']!.split('<ram:ApplicableTradeTax>').length, greaterThan(2));
    expect(days.allMatches(received['cii']!), hasLength(1));
    for (final input in [depositInput(depositInvoice(twoRateDeposit)), _final(twoRateGoods, twoRateDeposit)]) {
      expect(_both(input).values.join(), isNot(contains('TaxPointDate')));
    }
  });

  test('a deposit invoice is typed 386 where the profile knows the code, else 380', () {
    final input = depositInput(depositInvoice(oneRateDeposit));
    expect(_type(buildInvoiceCii(input)), '386');
    expect({for (final p in UblProfile.values) p: _type(buildInvoiceUbl(input, profile: p))}, {
      UblProfile.en16931: '386',
      UblProfile.peppolBis: '386',
      UblProfile.xrechnung: '380',
      UblProfile.ciusRo: '380',
    });
  });

  test('a corrected deposit invoice stays 384, its credit note 381, the final invoice 380', () {
    for (final (input, type) in [
      (depositInput(depositInvoice(oneRateDeposit, replaces: 'INV-2026-0000')), '384'),
      (_credit(depositInvoice(oneRateDeposit)), '381'),
      (_final(oneRateGoods, oneRateDeposit), '380'),
    ]) {
      expect(_both(input).values.map(_type), [type, type]);
    }
  });

  test('the final invoice of the first example, to the cent', () {
    for (final MapEntry(key: format, value: xml) in _both(_final(oneRateGoods, oneRateDeposit)).entries) {
      expect(_lines(xml), [('1', '3114.00', '3114.00'), ('-1', '934.20', '-934.20')], reason: format);
      expect(_totals(xml), ['2179.80', '435.96', '2615.76', '2615.76'], reason: format);
      expect([..._all(xml, 'PrepaidAmount'), ..._all(xml, 'TotalPrepaidAmount')], isEmpty, reason: format);
    }
  });

  test('the final invoice of the second example, to the cent and per rate', () {
    for (final MapEntry(key: format, value: xml) in _both(_final(twoRateGoods, twoRateDeposit)).entries) {
      expect(_totals(xml).first, '140.00', reason: format);
      expect(_totals(xml).skip(1), ['17.85', '157.85', '157.85'], reason: format);
      expect([..._all(xml, 'TaxableAmount'), ..._all(xml, 'BasisAmount')], ['70.00', '70.00'], reason: format);
    }
  });

  test('the final invoice names its deposit invoice with number and date', () {
    final xml = _both(_final(oneRateGoods, oneRateDeposit));
    final ubl = XmlDocument.parse(xml['ubl']!).findAllElements('cac:InvoiceDocumentReference').single;
    expect(ubl.childElements.map((e) => e.innerText), ['INV-2026-0001', '2026-12-01']);
    final cii = XmlDocument.parse(xml['cii']!).findAllElements('ram:InvoiceReferencedDocument').single;
    expect(cii.childElements.map((e) => e.innerText.trim()), ['INV-2026-0001', '20261201']);
  });

  test('a corrected final invoice names both in UBL; CII has room for one, the invoice it corrects', () {
    final xml = _both(_final(oneRateGoods, oneRateDeposit, replaces: 'INV-2026-0000'));
    expect(
      XmlDocument.parse(xml['ubl']!).findAllElements('cac:InvoiceDocumentReference').map((e) => e.childElements.first.innerText),
      ['INV-2026-0000', 'INV-2026-0001'],
    );
    expect(
      XmlDocument.parse(xml['cii']!).findAllElements('ram:InvoiceReferencedDocument').map((e) => e.innerText.trim()),
      ['INV-2026-0000'],
    );
  });

  test('a final invoice is not written without the reference to its deposit invoice', () {
    final input = depositInput(finalInvoice(oneRateGoods, oneRateDeposit));
    for (final build in <String Function()>[() => buildInvoiceUbl(input), () => buildInvoiceCii(input)]) {
      expect(build, throwsArgumentError);
    }
  });

  test('a deposit taken off at a rate of zero is a line, not money received', () {
    const goods = [(rate: 0, net: 10000, tax: 0)];
    const deposit = [(rate: 0, net: 3000, tax: 0)];
    for (final MapEntry(key: format, value: xml) in _both(_final(goods, deposit)).entries) {
      expect(_lines(xml), [('1', '100.00', '100.00'), ('-1', '30.00', '-30.00')], reason: format);
      expect(_totals(xml), ['70.00', '0.00', '70.00', '70.00'], reason: format);
      expect([..._all(xml, 'PrepaidAmount'), ..._all(xml, 'TotalPrepaidAmount')], isEmpty, reason: format);
    }
  });

  test('the credit note of a final invoice gives the goods back and takes the deduction back', () {
    for (final MapEntry(key: format, value: xml) in _both(_credit(finalInvoice(oneRateGoods, oneRateDeposit))).entries) {
      expect(_type(xml), '381', reason: format);
      expect(_lines(xml), [('1', '3114.00', '3114.00'), ('-1', '934.20', '-934.20')], reason: format);
      expect(_totals(xml), ['2179.80', '435.96', '2615.76', '2615.76'], reason: format);
      expect(xml, contains('Credits line 2 of invoice INV-2026-0002'), reason: format);
      expect([
        for (final name in const ['InvoiceDocumentReference', 'InvoiceReferencedDocument'])
          for (final e in XmlDocument.parse(xml).descendantElements.where((e) => e.name.local == name))
            e.childElements.first.innerText,
      ], ['INV-2026-0002'], reason: format);
    }
  });

  test('a credit note of a total of zero is written in every profile', () {
    final input = _credit(finalInvoice(oneRateDeposit, oneRateDeposit));
    for (final xml in [
      buildInvoiceCii(input),
      for (final p in UblProfile.values) buildInvoiceUbl(input, profile: p),
    ]) {
      expect(_type(xml), '381');
      expect(_lines(xml).map((l) => (l.$1, l.$3)), [('1', '934.20'), ('-1', '-934.20')]);
      expect(_totals(xml), ['0.00', '0.00', '0.00', '0.00']);
    }
    expect(
      checkEInvoiceReadiness(
        invoice: input.invoice,
        seller: input.seller,
        buyer: input.buyer,
        account: InvoiceAccount(
          payment: PaymentAccount(iban: input.iban, rules: input.paymentReferenceRules),
          national: input.nationalRules,
        ),
        reference: input.reference,
      ).blocking,
      isEmpty,
    );
  });
}
