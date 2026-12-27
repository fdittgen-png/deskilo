// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How an invoice is paid, in its electronic form: the means code (BT-81) follows the method the order agreed on, and the
// account (BT-84) with its reference is named for a transfer only. A document without a method is byte for byte the one
// written before a method existed: the files under test/goldens were written then.
import 'dart:io';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:test/test.dart';

/// A synthetic invoice of 100.00 net, 20 % VAT, whose order agreed on [method] ('' : none known).
Invoice _invoice([String method = '']) => Invoice(
  id: 'i1',
  workspaceId: 'w1',
  memberId: 'm1',
  number: 'F-2026-0007',
  issuedAt: DateTime(2026, 12, 1),
  title: '2026-12-01',
  lines: const [InvoiceLine(kind: 'service', label: 'Linen apron', amountCents: 12000, vatPercent: 20)],
  totalCents: 12000,
  currency: 'EUR',
  memberName: 'Atelier Lumi',
  memberAddress: '1 rue du Port',
  workspaceName: 'Test Business',
  workspaceAddress: '4 avenue Test',
  issuerName: 'Test Issuer',
  signature: 'f',
  vatTotals: const [InvoiceVatTotal(percent: 20, category: 'S', grossCents: 12000, netCents: 10000, vatCents: 2000)],
  paymentMethod: method,
);

const _seller = InvoiceParty(
  name: 'Test Business',
  street: '4 avenue Test',
  city: 'Testville',
  postalCode: '34120',
  country: 'FR',
  vatId: 'FR40303265045',
  legalId: '30326504500014',
  vatRegime: 'vat_registered',
);

const _buyer = InvoiceParty(name: 'Atelier Lumi', street: '1 rue du Port', city: 'Testville', postalCode: '34120', country: 'FR');

const _iban = 'FR76 3000 6000 0112 3456 7890 189';

EInvoiceInput _input(Invoice invoice, {String iban = _iban}) => EInvoiceInput(
  invoice: invoice,
  seller: _seller,
  buyer: _buyer,
  lineText: (line) => line.label,
  iban: iban,
  dueDate: DateTime(2026, 12, 31),
  paymentTerms: '30 days net',
  reference: const TaxReferenceSet([]),
  paymentReferenceRules: const PaymentReferenceRules(accountCountries: {}),
  nationalRules: const NationalInvoiceRules(
    domesticBuyerLegalIdCountries: {},
    exemptionReasonCodes: {},
    ciusNotesCountries: {},
    legalIdSchemes: {},
    reverseChargeWords: {},
  ),
);

/// The payment means [xml] states: its code, then whether it names the account and the payment's reference.
({String? code, bool account, bool reference}) _stated(String xml) {
  final code = RegExp(
    '<cbc:PaymentMeansCode>(.*?)<|<ram:SpecifiedTradeSettlementPaymentMeans>\\s*<ram:TypeCode>(.*?)<',
  ).firstMatch(xml);
  return (
    code: code?.group(1) ?? code?.group(2),
    account: xml.contains('FR7630006000011234567890189'),
    reference: xml.contains('<cbc:PaymentID>') || xml.contains('<ram:PaymentReference>'),
  );
}

/// The code each method takes; every other word, and none, stays a transfer to the account.
const _codes = {
  'bank_transfer': '30',
  'card': '48',
  'cash': '10',
  'cheque': '20',
  'paypal': '68',
  'twint': '68',
  'wero': '68',
  'lydia': '68',
  'wise': '68',
  'other': '30',
  'a_word_of_a_newer_server': '30',
};

void main() {
  test('a document without a method is byte for byte what it was, in both formats and every profile', () {
    for (final profile in UblProfile.values) {
      expect(
        buildInvoiceUbl(_input(_invoice()), profile: profile),
        File('test/goldens/no_method_${profile.name}.xml').readAsStringSync(),
        reason: profile.name,
      );
    }
    expect(buildInvoiceCii(_input(_invoice())), File('test/goldens/no_method_cii.xml').readAsStringSync());
  });

  for (final MapEntry(key: method, value: code) in _codes.entries) {
    test('$method is stated as $code in both formats, the account for a transfer only', () {
      final transfer = code == '30';
      final input = _input(_invoice(method));
      for (final xml in [buildInvoiceUbl(input), buildInvoiceCii(input)]) {
        expect(_stated(xml), (code: code, account: transfer, reference: transfer));
      }
    });
  }

  test('a transfer states exactly what a document without a method states', () {
    expect(buildInvoiceUbl(_input(_invoice('bank_transfer'))), buildInvoiceUbl(_input(_invoice())));
    expect(buildInvoiceCii(_input(_invoice('bank_transfer'))), buildInvoiceCii(_input(_invoice())));
  });

  test('without an account a transfer states no means, as before, and a card payment still says so', () {
    for (final (method, code) in [('', null), ('bank_transfer', null), ('card', '48')]) {
      final input = _input(_invoice(method), iban: '');
      for (final xml in [buildInvoiceUbl(input), buildInvoiceCii(input)]) {
        expect(_stated(xml), (code: code, account: false, reference: false), reason: method);
      }
    }
  });

  test('XRechnung keeps the transfer for a card, whose details it would demand; the others state every code', () {
    for (final profile in UblProfile.values) {
      for (final MapEntry(key: method, value: code) in _codes.entries) {
        final kept = profile == UblProfile.xrechnung && method == 'card' ? '30' : code;
        final stated = _stated(buildInvoiceUbl(_input(_invoice(method)), profile: profile));
        expect(stated.code, kept, reason: '${profile.name} $method');
        expect(stated.account, kept == '30', reason: '${profile.name} $method');
      }
    }
  });
}
