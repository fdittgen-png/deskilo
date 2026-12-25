// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the reference business's French platform handed over: the electricity bill, which waits and files itself when
// the inbox is opened, and an invoice made out to another company. Whether each belongs here is not written down but
// decided by the Demo's repository, from the number the business holds.
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../data/einvoice_inbox_repository.dart';
import '../demo_einvoice_seed.dart';
import '../demo_people_seed.dart';

/// The step the documents' days are counted in.
const _day = Duration(days: 1);

/// How long a supplier gives to pay.
const _toPay = Duration(days: 30);

/// Puts the arrived documents into [inbox], whose own numbers are known already; [legalId] is the business's.
void seedDemoArrivedEInvoices(FakeEInvoiceInboxRepository inbox, DateTime now, {required String legalId}) {
  final asked = demoPlatformLastAsked(now);
  final other = _invoice(
    number: 'PH-2207',
    day: now.subtract(_day * 4),
    supplier: (name: 'Papeterie des Halles', vatId: 'FR19876123450'),
    buyer: (name: 'Atelier du Port', legalId: '87654321900012'),
    subject: 'Papier et enveloppes',
    netCents: 6450,
  );
  inbox.deliveries.addAll([
    DemoDelivery.xml(
      _invoice(
        number: 'EL-55871',
        day: now.subtract(_day),
        supplier: (name: 'Énergie du Languedoc', vatId: 'FR55123456789'),
        buyer: (name: demoSpaceName, legalId: legalId),
        subject: 'Électricité',
        netCents: 24000,
      ),
      id: 'demo-delivery-energy',
      arrivedAt: asked,
      fileName: 'EL-55871.xml',
    ),
    DemoDelivery.xml(
      other,
      id: 'demo-delivery-other',
      arrivedAt: asked.subtract(_day * 3),
      fileName: 'PH-2207.xml',
    ),
  ]);
  // Somebody opened the inbox since that one came: the repository says itself why it stands apart. It works in memory
  // and has decided when the call returns.
  unawaited(inbox.readDelivery('demo-delivery-other'));
}

/// A supplier's invoice of one line as its supplier sends it, in the UBL form, with 20 % VAT and due in 30 days.
String _invoice({
  required String number,
  required DateTime day,
  required ({String name, String vatId}) supplier,
  required ({String name, String legalId}) buyer,
  required String subject,
  required int netCents,
}) {
  final tax = netCents ~/ 5;
  String euros(int cents) => '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';
  String amount(String element, int cents) => '<cbc:$element currencyID="EUR">${euros(cents)}</cbc:$element>';
  const vat = '<cac:TaxScheme><cbc:ID>VAT</cbc:ID></cac:TaxScheme>';
  const rate = '<cbc:ID>S</cbc:ID><cbc:Percent>20</cbc:Percent>$vat';
  return '''
<?xml version="1.0" encoding="UTF-8"?>
<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"
  xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
  xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">
  <cbc:CustomizationID>urn:cen.eu:en16931:2017</cbc:CustomizationID>
  <cbc:ID>$number</cbc:ID>
  <cbc:IssueDate>${isoDay(day)}</cbc:IssueDate>
  <cbc:DueDate>${isoDay(day.add(_toPay))}</cbc:DueDate>
  <cbc:InvoiceTypeCode>380</cbc:InvoiceTypeCode>
  <cbc:DocumentCurrencyCode>EUR</cbc:DocumentCurrencyCode>
  <cac:AccountingSupplierParty><cac:Party>
    <cac:PartyTaxScheme><cbc:CompanyID>${supplier.vatId}</cbc:CompanyID>$vat</cac:PartyTaxScheme>
    <cac:PartyLegalEntity><cbc:RegistrationName>${supplier.name}</cbc:RegistrationName></cac:PartyLegalEntity>
  </cac:Party></cac:AccountingSupplierParty>
  <cac:AccountingCustomerParty><cac:Party>
    <cac:PartyLegalEntity>
      <cbc:RegistrationName>${buyer.name}</cbc:RegistrationName>
      <cbc:CompanyID schemeID="0009">${buyer.legalId}</cbc:CompanyID>
    </cac:PartyLegalEntity>
  </cac:Party></cac:AccountingCustomerParty>
  <cac:TaxTotal>${amount('TaxAmount', tax)}
    <cac:TaxSubtotal>${amount('TaxableAmount', netCents)}${amount('TaxAmount', tax)}
      <cac:TaxCategory>$rate</cac:TaxCategory>
    </cac:TaxSubtotal>
  </cac:TaxTotal>
  <cac:LegalMonetaryTotal>
    ${amount('LineExtensionAmount', netCents)}
    ${amount('TaxExclusiveAmount', netCents)}
    ${amount('TaxInclusiveAmount', netCents + tax)}
    ${amount('PayableAmount', netCents + tax)}
  </cac:LegalMonetaryTotal>
  <cac:InvoiceLine><cbc:ID>1</cbc:ID><cbc:InvoicedQuantity unitCode="C62">1</cbc:InvoicedQuantity>
    ${amount('LineExtensionAmount', netCents)}
    <cac:Item><cbc:Name>$subject</cbc:Name>
      <cac:ClassifiedTaxCategory>$rate</cac:ClassifiedTaxCategory></cac:Item>
    <cac:Price>${amount('PriceAmount', netCents)}</cac:Price>
  </cac:InvoiceLine>
</Invoice>
''';
}
