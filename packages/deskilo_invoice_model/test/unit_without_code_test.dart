// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A half day has no UN/ECE unit code: its line is stated in pieces (C62) in both formats, never with an empty code. A unit
// nobody reviewed still blocks the electronic invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:test/test.dart';

/// The electronic invoice of one line of three units [code], priced per [base] of them, whose UN/ECE code is [unEce].
EInvoiceInput _input(String code, String unEce, {String base = '1'}) => EInvoiceInput(
  invoice: Invoice(
    id: 'i1',
    workspaceId: 'w1',
    memberId: 'm1',
    number: 'F-2026-0012',
    issuedAt: DateTime(2026, 12, 1),
    title: '2026-12-01',
    lines: [
      invoiceLineFromSnapshot({
        'kind': 'service',
        'label': 'Studio',
        'quantity': 1,
        'amount_cents': 12000,
        'vat_percent': 20,
        'commercial': {
          'version': 1,
          'line_id': 'L-1',
          'quantity': '3',
          'unit': {'code': code, 'un_ece_code': unEce, 'label': code},
          'unit_price': {'amount': '33.333333', 'currency': 'EUR', 'basis': 'net', 'base_quantity': base},
          'supply': 'property',
          'tax_facts': <String, Object?>{},
          'amounts': {
            'currency': 'EUR',
            'net_minor': '10000',
            'tax_minor': '2000',
            'gross_minor': '12000',
            'rule': 'half_up',
          },
        },
      }),
    ],
    totalCents: 12000,
    currency: 'EUR',
    memberName: 'Atelier Lumi',
    memberAddress: '1 rue du Port',
    workspaceName: 'Test Business',
    workspaceAddress: '4 avenue Test',
    issuerName: 'Test Issuer',
    signature: 'f',
    vatTotals: const [InvoiceVatTotal(percent: 20, category: 'S', grossCents: 12000, netCents: 10000, vatCents: 2000)],
  ),
  seller: const InvoiceParty(
    name: 'Test Business',
    street: '4 avenue Test',
    city: 'Testville',
    postalCode: '34120',
    country: 'FR',
    vatId: 'FR40303265045',
    legalId: '30326504500014',
    vatRegime: 'vat_registered',
  ),
  buyer: const InvoiceParty(name: 'Atelier Lumi', street: '1 rue du Port', city: 'Testville', postalCode: '34120', country: 'FR'),
  lineText: (line) => line.label,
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

/// Every unit code [xml] states, each once.
Set<String> _codes(String xml) => {for (final m in RegExp('unitCode="(.*?)"').allMatches(xml)) m.group(1)!};

void main() {
  for (final (name, build) in [('UBL', buildInvoiceUbl), ('CII', buildInvoiceCii)]) {
    test('$name states a half day in pieces, its price base too', () {
      expect(_codes(build(_input('half_day', ''))), {'C62'});
      expect(_codes(build(_input('half_day', '', base: '2'))), {'C62'});
    });

    test('$name keeps the code a unit has', () {
      expect(_codes(build(_input('day', 'DAY'))), {'DAY'});
    });

    test('$name is not written for another unit without a code', () {
      expect(() => build(_input('job', '')), throwsA(isA<CommercialOutputBlocked>()));
    });
  }
}
