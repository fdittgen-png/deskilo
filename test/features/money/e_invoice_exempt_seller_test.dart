// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A small business that charges no VAT is often given no VAT number. EN 16931 asks an exempt seller for one of three
// identifiers (BR-E-02): its VAT number (BT-31), its tax registration (BT-32) or the VAT number of its tax
// representative (BT-63). Both syntaxes state whichever the seller has, and the check before the export accepts each
// and refuses a seller with none.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../parity/parity_golden.dart';

/// A French small business under article 293 B, with its SIREN as people write it and no VAT number.
const _seller = InvoiceParty(
  name: 'Atelier Rosa',
  street: '2 Place du Marché',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
  legalId: '812 345 678',
  vatRegime: 'exempt',
  taxExemptionReason: 'TVA non applicable, art. 293 B du CGI',
);

const _buyer = InvoiceParty(
  name: 'Ana Martin',
  street: '1 Rue Test',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
);

/// Somebody who answers for the seller's VAT.
const _representative = (name: 'Fiscal Partner', vatId: 'DE123456789', country: 'de');

final _invoice = Invoice(
  id: 'inv-1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-2026-0001',
  issuedAt: DateTime(2026, 12, 22),
  title: 'Work',
  lines: const [InvoiceLine(kind: 'standalone', label: 'Work', amountCents: 15000)],
  totalCents: 15000,
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '1 Rue Test',
  workspaceName: 'Atelier Rosa',
  workspaceAddress: '2 Place du Marché',
  issuerName: 'Rosa',
  signature: 'f' * 64,
);

/// What either writer is given for [seller].
EInvoiceInput _input(InvoiceParty seller) => EInvoiceInput(
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
  invoice: _invoice,
  seller: seller,
  buyer: _buyer,
  lineText: (line) => invoiceLineText(const ReportStrings(), line),
  reference: ActiveTaxReference.current,
);

XmlDocument _ubl(InvoiceParty seller) => XmlDocument.parse(buildInvoiceUbl(_input(seller)));
XmlDocument _cii(InvoiceParty seller) => XmlDocument.parse(buildInvoiceCii(_input(seller)));

/// The seller's tax identifiers in the UBL file, each with its scheme.
List<(String, String)> _ublTaxIds(XmlDocument doc) => [
  for (final group in doc.findAllElements('cac:AccountingSupplierParty').single.findAllElements('cac:PartyTaxScheme'))
    (
      group.findElements('cac:TaxScheme').single.findElements('cbc:ID').single.innerText,
      group.findElements('cbc:CompanyID').single.innerText,
    ),
];

/// The seller's tax identifiers in the CII file, each with its scheme.
List<(String?, String)> _ciiTaxIds(XmlDocument doc) => [
  for (final group in doc.findAllElements('ram:SellerTradeParty').single.findAllElements('ram:SpecifiedTaxRegistration'))
    (group.findElements('ram:ID').single.getAttribute('schemeID'), group.findElements('ram:ID').single.innerText),
];

/// The names of [element]'s children, in document order.
List<String> _children(XmlElement element) => [for (final child in element.childElements) child.name.local];

/// The check before the export, on [seller].
EInvoiceReadiness _check(InvoiceParty seller) => checkEInvoiceReadiness(
  account: installedInvoiceAccount(),
  invoice: _invoice,
  seller: seller,
  buyer: _buyer,
  reference: ActiveTaxReference.current,
);

void main() {
  group('an exempt seller without a VAT number states its registration number as BT-32', () {
    test('UBL: a tax scheme that is not VAT, beside the legal registration', () {
      final doc = _ubl(_seller);
      expect(_ublTaxIds(doc), [('FC', '812345678')]);
      final legal = doc.findAllElements('cac:AccountingSupplierParty').single.findAllElements('cac:PartyLegalEntity').single;
      expect(legal.findElements('cbc:CompanyID').single.innerText, '812 345 678', reason: 'BT-30 stays as it was');
      expect(doc.findAllElements('cac:TaxCategory').single.findElements('cbc:ID').single.innerText, 'E');
    });

    test('CII: a tax registration of the scheme FC, beside the legal organisation', () {
      final doc = _cii(_seller);
      expect(_ciiTaxIds(doc), [('FC', '812345678')]);
      final legal = doc.findAllElements('ram:SellerTradeParty').single.findAllElements('ram:SpecifiedLegalOrganization').single;
      expect(legal.findElements('ram:ID').single.innerText, '812345678', reason: 'BT-30 stays as it was');
    });

    test('a national profile writes it too', () {
      final doc = XmlDocument.parse(buildInvoiceUbl(_input(_seller), profile: UblProfile.peppolBis));
      expect(_ublTaxIds(doc), [('FC', '812345678')]);
    });
  });

  test('with a VAT number the file states that number alone, as before', () {
    final seller = _seller.copyWith(vatId: 'FR12812345678');
    expect(_ublTaxIds(_ubl(seller)), [('VAT', 'FR12812345678')]);
    expect(_ciiTaxIds(_cii(seller)), [('VA', 'FR12812345678')]);
  });

  test('outside the scope of VAT no tax identifier goes out (BR-O-02)', () {
    final seller = _seller.copyWith(vatRegime: 'not_subject', taxRepresentative: _representative);
    for (final doc in [_ubl(seller), _cii(seller)]) {
      expect(doc.findAllElements('cac:PartyTaxScheme'), isEmpty);
      expect(doc.findAllElements('ram:SpecifiedTaxRegistration'), isEmpty);
      expect(doc.findAllElements('cac:TaxRepresentativeParty'), isEmpty);
      expect(doc.findAllElements('ram:SellerTaxRepresentativeTradeParty'), isEmpty);
    }
  });

  test('the file of a small business stays the committed one, in both syntaxes', () {
    expectParity(
      dir: 'test/parity/golden/e_invoice_exempt_seller',
      text: {
        'exempt_seller_ubl.xml': buildInvoiceUbl(_input(_seller)),
        'exempt_seller_cii.xml': buildInvoiceCii(_input(_seller)),
      },
    );
  });

  group('a tax representative', () {
    final seller = _seller.copyWith(legalId: '', taxRepresentative: _representative);

    test('UBL: after both parties, with its name, country and VAT number', () {
      final doc = _ubl(seller);
      final party = doc.findAllElements('cac:TaxRepresentativeParty').single;
      expect(_children(party), ['PartyName', 'PostalAddress', 'PartyTaxScheme']);
      expect(party.findAllElements('cbc:Name').single.innerText, 'Fiscal Partner');
      expect(party.findAllElements('cbc:IdentificationCode').single.innerText, 'DE');
      expect(party.findAllElements('cbc:CompanyID').single.innerText, 'DE123456789');
      final order = _children(doc.rootElement);
      expect(order.indexOf('TaxRepresentativeParty'), order.indexOf('AccountingCustomerParty') + 1);
      expect(_ublTaxIds(doc), isEmpty);
    });

    test('CII: after both parties, with its name, country and VAT number', () {
      final doc = _cii(seller);
      final party = doc.findAllElements('ram:SellerTaxRepresentativeTradeParty').single;
      expect(_children(party), ['Name', 'PostalTradeAddress', 'SpecifiedTaxRegistration']);
      expect(party.findAllElements('ram:CountryID').single.innerText, 'DE');
      final id = party.findAllElements('ram:ID').single;
      expect((id.getAttribute('schemeID'), id.innerText), ('VA', 'DE123456789'));
      final order = _children(doc.findAllElements('ram:ApplicableHeaderTradeAgreement').single);
      expect(order.indexOf('SellerTaxRepresentativeTradeParty'), order.indexOf('BuyerTradeParty') + 1);
    });

    test('is read from the frozen party of the invoice', () {
      final party = InvoiceParty.fromSnapshot(const {
        'name': 'Atelier Rosa',
        'tax_representative': {'name': 'Fiscal Partner', 'vat_id': 'DE123456789', 'country': 'de'},
      });
      expect(party.taxRepresentative, _representative);
      expect(InvoiceParty.fromSnapshot(const {'name': 'Atelier Rosa'}).taxRepresentative, isNull);
    });
  });

  group('the check before the export', () {
    test('accepts a VAT number, a registration number or a tax representative', () {
      final bare = _seller.copyWith(legalId: '');
      for (final seller in [
        bare.copyWith(vatId: 'FR12812345678'),
        _seller,
        bare.copyWith(taxRepresentative: _representative),
      ]) {
        expect(_check(seller).blocking, isEmpty);
      }
    });

    test('refuses a seller with none of them and names the registration number', () {
      expect(_check(_seller.copyWith(legalId: '')).blocking, [EInvoiceGap.missingLegalId]);
    });

    test('a representative without a VAT number identifies nobody', () {
      final seller = _seller.copyWith(legalId: '', taxRepresentative: (name: 'Fiscal Partner', vatId: '', country: 'DE'));
      expect(_check(seller).blocking, [EInvoiceGap.missingLegalId]);
    });

    test('a seller that charges VAT still states its VAT number: a registration number is not enough', () {
      expect(_check(_seller.copyWith(vatRegime: 'vat_registered')).blocking, contains(EInvoiceGap.missingVatId));
    });
  });
}
