// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4736 — an invoice made from a sales order names the order's reference
// (EN 16931 BT-14), frozen with the seller beside the buyer's purchase
// order (BT-13), in both the CII and the UBL invoice.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _seller = InvoiceParty(
  name: 'COWORKONTI',
  street: '4 avenue de Castelnau',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
  legalId: '10825191900016',
  taxExemptionReason: 'Hors champ',
  orderReference: 'CMD-2026-0007',
);
const _buyer = InvoiceParty(
  name: 'Atelier Bleu',
  city: 'Pézenas',
  country: 'FR',
  orderReference: 'PO-88',
);
const _buyerNoOrder = InvoiceParty(
  name: 'Ana Martin',
  city: 'Pézenas',
  country: 'FR',
);

Invoice _invoice(InvoiceParty seller, InvoiceParty buyer) => Invoice(
  id: 'inv-1',
  workspaceId: 'ws-1',
  memberId: 'm-1',
  number: 'INV-2026-0013',
  issuedAt: DateTime(2026, 12, 8),
  title: 'INV-2026-0013',
  lines: const [InvoiceLine(kind: 'service', label: 'Mugs', amountCents: 6000)],
  totalCents: 6000,
  currency: 'EUR',
  memberName: buyer.name,
  memberAddress: '',
  workspaceName: 'COWORKONTI',
  workspaceAddress: '',
  issuerName: '',
  signature: 'sig',
  sellerParty: seller,
  buyerParty: buyer,
);

EInvoiceInput _input(InvoiceParty seller, InvoiceParty buyer) => EInvoiceInput(
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
  invoice: _invoice(seller, buyer),
  seller: seller,
  buyer: buyer,
  lineText: (l) => l.label,
  reference: ActiveTaxReference.current,
);

void main() {
  test("the seller's frozen party reads the sales order's reference", () {
    final seller = InvoiceParty.fromSnapshot({
      'name': 'x',
      'order': 'CMD-2026-0007',
    });
    expect(seller.orderReference, 'CMD-2026-0007');
  });

  group('CII', () {
    test('BT-14 precedes BT-13 after the parties', () {
      final xml = buildInvoiceCii(_input(_seller, _buyer));
      final agreement = XmlDocument.parse(xml)
          .findAllElements('ram:ApplicableHeaderTradeAgreement')
          .single;
      final names = agreement.childElements
          .map((e) => e.name.qualified)
          .toList();
      expect(names.sublist(names.indexOf('ram:BuyerTradeParty') + 1), [
        'ram:SellerOrderReferencedDocument',
        'ram:BuyerOrderReferencedDocument',
      ]);
      expect(
        agreement
            .findElements('ram:SellerOrderReferencedDocument')
            .single
            .findElements('ram:IssuerAssignedID')
            .single
            .innerText,
        'CMD-2026-0007',
      );
    });

    test('an invoice not made from an order names none', () {
      final xml = buildInvoiceCii(
        _input(_seller.copyWith(orderReference: ''), _buyerNoOrder),
      );
      expect(xml, isNot(contains('SellerOrderReferencedDocument')));
    });
  });

  group('UBL', () {
    test(
      "BT-14 is the order reference's SalesOrderID beside the buyer's order",
      () {
        final ref = XmlDocument.parse(buildInvoiceUbl(_input(_seller, _buyer)))
            .findAllElements('cac:OrderReference')
            .single;
        expect(ref.childElements.map((e) => (e.name.qualified, e.innerText)), [
          ('cbc:ID', 'PO-88'),
          ('cbc:SalesOrderID', 'CMD-2026-0007'),
        ]);
      },
    );

    test("without the buyer's order, its ID reads NA", () {
      final ref = XmlDocument.parse(
        buildInvoiceUbl(_input(_seller, _buyerNoOrder)),
      ).findAllElements('cac:OrderReference').single;
      expect(ref.childElements.map((e) => (e.name.qualified, e.innerText)), [
        ('cbc:ID', 'NA'),
        ('cbc:SalesOrderID', 'CMD-2026-0007'),
      ]);
    });

    test('an invoice not made from an order names none', () {
      final xml = buildInvoiceUbl(
        _input(_seller.copyWith(orderReference: ''), _buyerNoOrder),
      );
      expect(xml, isNot(contains('OrderReference')));
    });
  });
}
