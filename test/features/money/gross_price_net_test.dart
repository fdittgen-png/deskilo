// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 -- a price entered GROSS gets a structured NET unit price: the fewest
// places, from the currency's own up to eight, whose quantity × price / base
// rounds back to the net the server froze; else the line is refused. The
// fixtures follow the producer, 0996:297-301: gross = round(qty × price /
// base) in minor units, net = round(gross × 100 / (100 + rate)), tax = gross
// − net. Every figure is worked out by hand.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _seller = InvoiceParty(
  name: 'Spazio Prova S.r.l.',
  street: 'Via Roma 1',
  city: 'Milano',
  postalCode: '20121',
  country: 'IT',
  subdivision: 'MI',
  vatId: 'IT01234567897',
  vatRegime: 'vat_registered',
);
const _buyer = InvoiceParty(
  name: 'Studio Nord S.r.l.',
  street: 'Corso Italia 10',
  city: 'Torino',
  postalCode: '10121',
  country: 'IT',
  vatId: 'IT09876543217',
  endpointId: 'KRRH6B9',
);

/// A line as 0996 freezes it from a GROSS price.
InvoiceLine _gross(
  String quantity,
  String price,
  int net,
  int gross, {
  String credits = '',
  double percent = 20,
}) {
  final sign = credits.isEmpty ? 1 : -1;
  return invoiceLineFromSnapshot({
    'kind': 'service',
    'label': 'Desk hours',
    'amount_cents': sign * gross,
    'vat_percent': percent,
    'vat_category': 'S',
    'commercial': {
      'version': 1,
      'line_id': credits.isEmpty ? 'L-1' : 'C-1',
      if (credits.isNotEmpty) 'credits_line_id': credits,
      'quantity': quantity,
      'unit': {'code': 'hour', 'un_ece_code': 'HUR', 'label': 'h'},
      'unit_price': {
        'amount': price,
        'currency': 'EUR',
        'basis': 'gross',
        'base_quantity': '1',
      },
      'supply': 'general',
      'tax_facts': <String, Object?>{},
      'amounts': {
        'currency': 'EUR',
        'net_minor': '${sign * net}',
        'tax_minor': '${sign * (gross - net)}',
        'gross_minor': '${sign * gross}',
      },
    },
  });
}

Invoice _doc(List<InvoiceLine> lines, {String? creditOf}) {
  final gross = lines.fold(0, (s, l) => s + l.amountCents);
  final net = lines.fold(0, (s, l) => s + l.authoritativeNetCents);
  return Invoice(
    id: creditOf == null ? 'inv-1' : 'inv-2',
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: creditOf == null ? 'F-2026-0050' : 'NC-2026-0002',
    issuedAt: DateTime(2026, 12),
    title: 'Hours',
    lines: lines,
    vatTotals: [
      InvoiceVatTotal(
        percent: 20,
        category: 'S',
        grossCents: gross,
        netCents: net,
        vatCents: gross - net,
      ),
    ],
    totalCents: gross,
    currency: 'EUR',
    memberName: 'Buyer',
    memberAddress: '',
    workspaceName: 'Seller',
    workspaceAddress: '',
    issuerName: 'Flo',
    signature: 'f' * 64,
    source: 'standalone',
    creditOfInvoiceId: creditOf,
  );
}

EInvoiceInput _input(Invoice invoice, {Invoice? preceding}) => EInvoiceInput(
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
  invoice: invoice,
  seller: _seller,
  buyer: _buyer,
  lineText: (line) => line.label,
  reference: ActiveTaxReference.current,
  preceding: preceding == null ? null : PrecedingInvoice.of(preceding),
  creditedLineNote: const ReportStrings().creditedLine,
);

String _one(XmlNode d, String name) =>
    d.findAllElements(name, namespace: '*').first.innerText;

void main() {
  group('the net price of a gross price', () {
    test('3 × 12.00 gross at 20 %: net 30.00, so 10.00 at two places', () {
      expect(
        netPriceOfGross(
          net: 3000,
          quantity: '3',
          baseQuantity: '1',
          exponent: 2,
        ),
        '10.00',
      );
    });

    test('3 × 10.00 gross at 20 %: net 25.00 needs three places, 8.333', () {
      // 8.33 × 3 = 24.99 misses; 8.333 × 3 = 24.999 rounds to 25.00.
      expect(
        netPriceOfGross(
          net: 2500,
          quantity: '3',
          baseQuantity: '1',
          exponent: 2,
        ),
        '8.333',
      );
    });

    test(
      'a yen price has no minor places of its own: 7 × 110 gross at 10 %',
      () {
        // gross 770, net round(770 / 1.1) = 700, so 100 per unit, no decimals.
        expect(
          netPriceOfGross(
            net: 700,
            quantity: '7',
            baseQuantity: '1',
            exponent: 0,
          ),
          '100',
        );
      },
    );

    test('a net no price of eight places reproduces is refused (null)', () {
      // 3 000 000 × 0.01 gross at 20 %: gross 30 000.00, net 25 000.00; at
      // eight places 0.00833333 × 3 000 000 = 24 999.99, and 0.00833334
      // gives 25 000.02: no price states the net back.
      expect(
        netPriceOfGross(
          net: 2500000,
          quantity: '3000000',
          baseQuantity: '1',
          exponent: 2,
        ),
        isNull,
      );
    });
  });

  group('the structured invoices state it', () {
    // 1.5 h at 24.40 gross, 22 %: gross round(36.60) = 3660, net
    // round(3660 / 1.22) = 3000, so 20.00 net per hour.
    final sale = _doc([_gross('1.5', '24.4', 3000, 3660, percent: 22)]);

    test('CII and UBL: 20.00 net per hour, never the gross 24.40', () {
      final cii = XmlDocument.parse(buildInvoiceCii(_input(sale)));
      expect(_one(cii, 'ChargeAmount'), '20.00');
      expect(
        cii.findAllElements('GrossPriceProductTradePrice', namespace: '*'),
        isEmpty,
      );
      final ubl = XmlDocument.parse(buildInvoiceUbl(_input(sale)));
      expect(_one(ubl, 'PriceAmount'), '20.00');
      expect(_one(ubl, 'LineExtensionAmount'), '30.00');
    });

    test('FatturaPA: PrezzoUnitario 20.00 × 1.50 = PrezzoTotale 30.00', () {
      final d = XmlDocument.parse(
        buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, _input(sale)),
      );
      expect(_one(d, 'Quantita'), '1.50');
      expect(_one(d, 'PrezzoUnitario'), '20.00');
      expect(_one(d, 'PrezzoTotale'), '30.00');
    });

    test('its credit note states the |net| price too', () {
      // 1 h of it credited: gross round(24.40) = 2440, net round(2440 / 1.22) = 2000.
      final credit = _doc([
        _gross('1', '24.4', 2000, 2440, credits: 'L-1', percent: 22),
      ], creditOf: sale.id);
      final d = XmlDocument.parse(
        buildInvoiceUbl(_input(credit, preceding: sale)),
      );
      expect(_one(d, 'PriceAmount'), '20.00');
      expect(_one(d, 'LineExtensionAmount'), '20.00');
    });

    test('a gross price whose net cannot be stated is refused, in CII and FatturaPA', () {
      final huge = _doc([_gross('3000000', '0.01', 2500000, 3000000)]);
      expect(
        () => buildInvoiceCii(_input(huge)),
        throwsA(isA<CommercialOutputBlocked>()),
      );
      expect(
        () => buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, _input(huge)),
        throwsA(isA<CommercialOutputBlocked>()),
      );
    });
  });
}
