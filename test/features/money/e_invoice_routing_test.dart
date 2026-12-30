// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where an EN 16931 export has to GO. The XML alone answered nothing: the
// routing table names the channel and the syntax per country, and says
// honestly where this file is NOT the accepted one.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/e_invoice_routing.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show CustomerCapacity, InvoiceLegal;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('outside the EU there is no route at all', () {
    expect(eInvoiceRouteFor('CH', reference: ActiveTaxReference.current), isNull);
    expect(eInvoiceRouteFor('US', reference: ActiveTaxReference.current), isNull);
    expect(eInvoiceRouteFor('', reference: ActiveTaxReference.current), isNull);
  });

  test('France routes through an accredited platform, Chorus Pro for B2G',
      () {
    final route = eInvoiceRouteFor('fr', reference: ActiveTaxReference.current)!;
    expect(route.transport, EInvoiceTransport.accredited);
    expect(route.publicChannel, contains('Chorus Pro'));
    expect(route.ublAccepted, isTrue,
        reason: 'UBL is one of the reform\'s three accepted syntaxes');
  });

  test('Belgium is the Peppol mandate', () {
    final route = eInvoiceRouteFor('BE', reference: ActiveTaxReference.current)!;
    expect(route.transport, EInvoiceTransport.peppol);
    expect(route.businessChannel, 'Peppol');
  });

  test('clearance countries take their own syntax, not this file', () {
    for (final code in ['IT', 'PL', 'RO']) {
      final route = eInvoiceRouteFor(code, reference: ActiveTaxReference.current)!;
      expect(route.transport, EInvoiceTransport.clearance,
          reason: '$code puts a national platform in the path');
      expect(route.ublAccepted, isFalse,
          reason: '$code mandates its own syntax — the sheet must warn');
    }
  });

  test('Germany imposes no channel but expects an EN 16931 syntax', () {
    final route = eInvoiceRouteFor('DE', reference: ActiveTaxReference.current)!;
    expect(route.transport, EInvoiceTransport.bilateral);
    expect(route.businessFormat, contains('XRechnung'));
    expect(route.ublAccepted, isTrue);
  });

  test('an EU country without its own mandate falls back to Peppol', () {
    final route = eInvoiceRouteFor('IE', reference: ActiveTaxReference.current)!;
    expect(route.transport, EInvoiceTransport.bilateral);
    expect(route.businessChannel, 'Peppol');
    expect(route.publicChannel, 'Peppol',
        reason: 'Directive 2014/55/EU: every public buyer can receive one');
  });

  test('a bill may go out electronically unless its buyer is a private person or its country has no channel', () {
    final reference = ActiveTaxReference.current;
    bool may(String country, CustomerCapacity buyer) =>
        billMayGoElectronically(sellerCountry: country, buyer: buyer, reference: reference);
    expect(may('FR', CustomerCapacity.business), isTrue);
    expect(may('FR', CustomerCapacity.consumer), isFalse);
    for (final country in ['IT', 'PL', 'RO']) {
      expect(may(country, CustomerCapacity.consumer), isTrue, reason: '$country: the platform of the state receives the bill first');
    }
    expect(may('CH', CustomerCapacity.business), isFalse);
    expect(may('CH', CustomerCapacity.consumer), isFalse);
    expect(may('FR', CustomerCapacity.unknown), isTrue, reason: 'nobody said that it is a private person');
    expect(may(' ', CustomerCapacity.business), isTrue, reason: 'an unknown country is not one without a channel');
    expect(
      billMayGoElectronically(sellerCountry: 'CH', buyer: CustomerCapacity.business, reference: null),
      isTrue,
      reason: 'the table of the countries was not read yet',
    );
  });

  test('what a customer said of themselves goes before what the business says of its customers', () {
    CustomerCapacity stated(String? own, String most) =>
        CustomerCapacity.stated(own, legal: InvoiceLegal.fromJson({'customer_capacity': most}));
    expect(stated('business', 'consumer'), CustomerCapacity.business);
    expect(stated(null, 'consumer'), CustomerCapacity.consumer);
    expect(stated('', ''), CustomerCapacity.unknown);
  });
}
