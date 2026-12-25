// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — the supplier inbox reads UBL and CII. The round trips parse what
// our own generators write; the hand-written documents pin the figures,
// the credit note and every refusal.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/inbound_einvoice.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
final _invoice = Invoice(
  id: 'inv-1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'RE-2026-0042',
  issuedAt: DateTime(2026, 9, 30),
  period: '2026-09',
  title: '2026-09',
  lines: const [
    InvoiceLine(
      kind: 'subscription',
      label: '50',
      amountCents: 11900,
      vatPercent: 19,
      vatCategory: 'S',
    ),
  ],
  vatTotals: const [
    InvoiceVatTotal(
      percent: 19,
      category: 'S',
      grossCents: 11900,
      netCents: 10000,
      vatCents: 1900,
    ),
  ],
  totalCents: 11900,
  currency: 'EUR',
  memberName: 'B',
  memberAddress: '',
  workspaceName: 'S',
  workspaceAddress: '',
  issuerName: 'Flo',
  signature: 'f' * 64,
);

const _seller = InvoiceParty(
  name: 'Test Space GmbH',
  street: 'Hauptstraße 1',
  city: 'Berlin',
  postalCode: '10115',
  country: 'DE',
  vatId: 'DE123456789',
  vatRegime: 'vat_registered',
  endpointId: 'billing@test.example',
  endpointScheme: 'EM',
);

const _buyer = InvoiceParty(
  name: 'Buyer',
  city: 'Berlin',
  postalCode: '10178',
  country: 'DE',
);

String _lineText(InvoiceLine l) => invoiceLineText(const ReportStrings(), l);

void _expectOurInvoice(InboundEInvoice p, InboundEInvoiceSyntax syntax) {
  expect(p.syntax, syntax);
  expect(p.number, 'RE-2026-0042');
  expect(p.issueDate, '2026-09-30');
  expect(p.dueDate, '2026-10-30');
  expect(p.currency, 'EUR');
  expect(p.supplierName, 'Test Space GmbH');
  expect(p.supplierVatId, 'DE123456789');
  expect(p.netCents, 10000);
  expect(p.taxCents, 1900);
  expect(p.grossCents, 11900);
  expect(p.documentType, '380');
  expect(p.isCreditNote, isFalse);
}

void main() {
  test('reads the UBL our generator writes', () {
    final xml = buildInvoiceUbl(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: _invoice,
      seller: _seller,
      buyer: _buyer,
      lineText: _lineText,
      dueDate: DateTime(2026, 10, 30),
      paymentTerms: '30 days net', reference: ActiveTaxReference.current),
      profile: UblProfile.peppolBis);
    final p = parseInboundEInvoice(xml);
    _expectOurInvoice(p, InboundEInvoiceSyntax.ubl);
    expect(p.supplierEndpoint, 'billing@test.example');
  });

  test('reads the CII our generator writes', () {
    final xml = buildInvoiceCii(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: _invoice,
      seller: _seller,
      buyer: _buyer,
      lineText: _lineText,
      dueDate: DateTime(2026, 10, 30),
      paymentTerms: '30 days net', reference: ActiveTaxReference.current));
    _expectOurInvoice(parseInboundEInvoice(xml), InboundEInvoiceSyntax.cii);
  });

  test('a UBL credit note is 381 and keeps its figures', () {
    const xml = '''<?xml version="1.0"?>
<CreditNote xmlns="urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2"
  xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
  xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">
  <cbc:ID>AV-7</cbc:ID><cbc:IssueDate>2026-08-01</cbc:IssueDate>
  <cbc:DocumentCurrencyCode>CHF</cbc:DocumentCurrencyCode>
  <cac:AccountingSupplierParty><cac:Party>
    <cac:PartyName><cbc:Name>Papeterie SA</cbc:Name></cac:PartyName>
  </cac:Party></cac:AccountingSupplierParty>
  <cac:LegalMonetaryTotal>
    <cbc:TaxExclusiveAmount currencyID="CHF">12.5</cbc:TaxExclusiveAmount>
    <cbc:TaxInclusiveAmount currencyID="CHF">13.50</cbc:TaxInclusiveAmount>
  </cac:LegalMonetaryTotal>
</CreditNote>''';
    final p = parseInboundEInvoice(xml);
    expect(p.isCreditNote, isTrue);
    expect(p.supplierName, 'Papeterie SA');
    expect(p.dueDate, isNull);
    expect(p.netCents, 1250);
    expect(p.grossCents, 1350);
    // No TaxTotal: the tax is what separates the two totals.
    expect(p.taxCents, 100);
  });

  group('the buyer named in the document', () {
    /// A UBL invoice whose customer party holds [party].
    InboundEInvoice ubl(String party) => parseInboundEInvoice('''<Invoice><ID>1</ID><IssueDate>2026-01-01</IssueDate>
<DocumentCurrencyCode>EUR</DocumentCurrencyCode>
<AccountingSupplierParty><Party><PartyTaxScheme><CompanyID>FR83404833048</CompanyID></PartyTaxScheme>
<PartyLegalEntity><RegistrationName>S</RegistrationName><CompanyID>404833048</CompanyID></PartyLegalEntity></Party></AccountingSupplierParty>
<AccountingCustomerParty><Party>$party</Party></AccountingCustomerParty>
<LegalMonetaryTotal><TaxExclusiveAmount>1</TaxExclusiveAmount><TaxInclusiveAmount>1</TaxInclusiveAmount></LegalMonetaryTotal></Invoice>''');

    /// A CII invoice whose buyer party holds [party].
    InboundEInvoice cii(String party) => parseInboundEInvoice('''<CrossIndustryInvoice>
<ExchangedDocument><ID>1</ID><TypeCode>380</TypeCode><IssueDateTime><DateTimeString format="102">20260101</DateTimeString></IssueDateTime></ExchangedDocument>
<SupplyChainTradeTransaction><ApplicableHeaderTradeAgreement>
<SellerTradeParty><Name>S</Name><SpecifiedLegalOrganization><ID schemeID="0002">404833048</ID></SpecifiedLegalOrganization>
<SpecifiedTaxRegistration><ID schemeID="VA">FR83404833048</ID></SpecifiedTaxRegistration></SellerTradeParty>
<BuyerTradeParty>$party</BuyerTradeParty></ApplicableHeaderTradeAgreement>
<ApplicableHeaderTradeSettlement><InvoiceCurrencyCode>EUR</InvoiceCurrencyCode>
<SpecifiedTradeSettlementHeaderMonetarySummation><TaxBasisTotalAmount>1</TaxBasisTotalAmount><GrandTotalAmount>1</GrandTotalAmount>
</SpecifiedTradeSettlementHeaderMonetarySummation></ApplicableHeaderTradeSettlement></SupplyChainTradeTransaction></CrossIndustryInvoice>''');

    test('UBL: its VAT number and its register number reach the server', () {
      final p = ubl('<PartyTaxScheme><CompanyID>FR40303265045</CompanyID><TaxScheme><ID>VAT</ID></TaxScheme></PartyTaxScheme>'
          '<PartyLegalEntity><CompanyID schemeID="0002">303265045</CompanyID></PartyLegalEntity>');
      expect(p.buyerVatId, 'FR40303265045');
      expect(p.buyerLegalId, '303265045');
      expect(p.toRpc(), containsPair('buyer_vat_id', 'FR40303265045'));
      expect(p.toRpc(), containsPair('buyer_legal_id', '303265045'));
    });

    test('CII: its VAT number and its register number reach the server', () {
      final p = cii('<SpecifiedLegalOrganization><ID schemeID="0009">30326504500014</ID></SpecifiedLegalOrganization>'
          '<SpecifiedTaxRegistration><ID schemeID="VA">FR40303265045</ID></SpecifiedTaxRegistration>');
      expect(p.buyerVatId, 'FR40303265045');
      expect(p.buyerLegalId, '30326504500014');
      expect(p.supplierVatId, 'FR83404833048');
    });

    test('without a number of its own the document names none, never the supplier\'s', () {
      for (final p in [ubl(''), cii('')]) {
        expect(p.buyerVatId, '');
        expect(p.buyerLegalId, '');
      }
    });

    test('a number that is not a VAT number or not of a register is not taken for one', () {
      final u = ubl('<PartyTaxScheme><CompanyID>30/123/4</CompanyID><TaxScheme><ID>LOC</ID></TaxScheme></PartyTaxScheme>'
          '<PartyLegalEntity><CompanyID schemeID="0088">3012345678900</CompanyID></PartyLegalEntity>');
      final c = cii('<SpecifiedLegalOrganization><ID schemeID="0060">123456789</ID></SpecifiedLegalOrganization>'
          '<SpecifiedTaxRegistration><ID schemeID="FC">30/123/4</ID></SpecifiedTaxRegistration>');
      for (final p in [u, c]) {
        expect(p.buyerVatId, '');
        expect(p.buyerLegalId, '');
      }
    });
  });

  test('every refusal carries its reason', () {
    InboundEInvoiceProblem problem(String xml) {
      try {
        parseInboundEInvoice(xml);
      } on InboundEInvoiceException catch (e) {
        return e.problem;
      }
      fail('accepted');
    }

    expect(problem('not xml <<'), InboundEInvoiceProblem.notXml);
    expect(problem('<html/>'), InboundEInvoiceProblem.unsupportedRoot);
    expect(problem('<Invoice/>'), InboundEInvoiceProblem.missingField);
    const badAmount = '''<Invoice><ID>1</ID><IssueDate>2026-01-01</IssueDate>
<DocumentCurrencyCode>EUR</DocumentCurrencyCode>
<AccountingSupplierParty><Party><PartyName><Name>S</Name></PartyName></Party></AccountingSupplierParty>
<LegalMonetaryTotal><TaxExclusiveAmount>1.005</TaxExclusiveAmount>
<TaxInclusiveAmount>1.005</TaxInclusiveAmount></LegalMonetaryTotal></Invoice>''';
    // #4938 -- a euro amount with three decimals is named for what it is, never rounded
    expect(problem(badAmount), InboundEInvoiceProblem.tooManyDecimals);
    expect(
      problem(
        badAmount
            .replaceAll('1.005', '1.00')
            .replaceAll('2026-01-01', '2026-02-30'),
      ),
      InboundEInvoiceProblem.missingField,
    );
  });

  group('#4938 -- amounts at the document currency\'s grain, never rounded', () {
    String note(String currency, String net, String gross) => '''<?xml version="1.0"?>
<CreditNote xmlns="urn:oasis:names:specification:ubl:schema:xsd:CreditNote-2"
  xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
  xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">
  <cbc:ID>AV-8</cbc:ID><cbc:IssueDate>2026-08-01</cbc:IssueDate>
  <cbc:DocumentCurrencyCode>$currency</cbc:DocumentCurrencyCode>
  <cac:AccountingSupplierParty><cac:Party>
    <cac:PartyName><cbc:Name>Supplier</cbc:Name></cac:PartyName>
  </cac:Party></cac:AccountingSupplierParty>
  <cac:LegalMonetaryTotal>
    <cbc:TaxExclusiveAmount currencyID="$currency">$net</cbc:TaxExclusiveAmount>
    <cbc:TaxInclusiveAmount currencyID="$currency">$gross</cbc:TaxInclusiveAmount>
  </cac:LegalMonetaryTotal>
</CreditNote>''';
    InboundEInvoiceProblem? problem(String xml) {
      try {
        parseInboundEInvoice(xml);
      } on InboundEInvoiceException catch (e) {
        return e.problem;
      }
      return null;
    }

    test('a yen amount has no decimals', () {
      final p = parseInboundEInvoice(note('JPY', '1500', '1650'));
      expect((p.netCents, p.grossCents, p.taxCents), (1500, 1650, 150));
    });
    test('a dinar amount has three', () {
      final p = parseInboundEInvoice(note('BHD', '1.250', '1.375'));
      expect((p.netCents, p.grossCents, p.taxCents), (1250, 1375, 125));
    });
    test('trailing zeros add no precision', () {
      expect(parseInboundEInvoice(note('EUR', '12.500', '13.50')).netCents, 1250);
    });
    test('more decimals than the currency has are refused, by name', () {
      expect(problem(note('JPY', '1500.5', '1650')), InboundEInvoiceProblem.tooManyDecimals);
      expect(problem(note('EUR', '12.345', '13.50')), InboundEInvoiceProblem.tooManyDecimals);
      expect(problem(note('BHD', '1.2345', '1.375')), InboundEInvoiceProblem.tooManyDecimals);
    });
    test('a currency the app does not know is refused, by name', () {
      expect(problem(note('XYZ', '12.50', '13.50')), InboundEInvoiceProblem.unknownCurrency);
    });
  });
}
