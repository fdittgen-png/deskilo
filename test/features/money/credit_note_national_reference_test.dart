// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4560 -- a credit note names the invoice it credits in the national
// profiles too: Verifactu's R1 states FacturasRectificadas (AEAT Validaciones
// v1.2.2 §4) without touching the huella, and FatturaPA's TD04 states
// DatiFattureCollegate with IdDocumento and Data (AdE guide v1.9, 2.1.6).
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import './es_register_support.dart';

Invoice _invoice({
  required String id,
  required String number,
  required int gross,
  required double percent,
  required DateTime issuedAt,
  String? creditOf,
  String replacesNumber = '',
}) {
  final net = (gross.abs() * 100 / (100 + percent)).round();
  final signedNet = gross < 0 ? -net : net;
  return Invoice(
    id: id,
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: number,
    issuedAt: issuedAt,
    title: 'Mugs',
    lines: [
      InvoiceLine(
        kind: 'goods',
        label: 'Mugs',
        amountCents: gross,
        vatPercent: percent,
        vatCategory: 'S',
      ),
    ],
    vatTotals: [
      InvoiceVatTotal(
        percent: percent,
        category: 'S',
        grossCents: gross,
        netCents: signedNet,
        vatCents: gross - signedNet,
      ),
    ],
    totalCents: gross,
    currency: 'EUR',
    memberName: 'Studio Nord',
    memberAddress: '',
    workspaceName: 'Spazio Prova',
    workspaceAddress: '',
    issuerName: 'Flo',
    signature: 'f' * 64,
    source: 'standalone',
    creditOfInvoiceId: creditOf,
    replacesNumber: replacesNumber,
  );
}

void main() {
  group('Verifactu: an R1 credit note names the invoice it rectifies', () {
    const seller = InvoiceParty(
      name: 'Espacio Test SL',
      country: 'ES',
      vatId: 'ESB12345674',
      vatRegime: 'vat_registered',
    );
    const buyer = InvoiceParty(
      name: 'Taller Norte SL',
      country: 'ES',
      vatId: 'ESA87654321',
    );
    final at = DateTime(2027, 2, 3, 10, 15, 30);
    final credit = verifactuRecordFor(
      invoice: _invoice(
        id: 'cn-1',
        number: 'R-2027-0001',
        gross: -1210,
        percent: 21,
        issuedAt: DateTime(2027, 2, 3),
        creditOf: 'inv-1',
      ),
      seller: seller,
      buyer: buyer,
      previousHuella: '',
      generatedAt: at,
    );
    final cited = credit.rectifying(
      number: 'F-2027-0042',
      issuedAt: DateTime(2027, 1, 28),
    );

    test('its huella is the same with and without the block', () {
      expect(credit.type, 'R1');
      expect(cited.huella, credit.huella);
    });

    test('FacturasRectificadas follows TipoRectificativa, with the NIF, number and date', () {
      final record = XmlDocument.parse(
        verifactuRecordXml(cited, issuerName: seller.name),
      ).rootElement;
      final names = [for (final e in record.childElements) e.localName];
      final at = names.indexOf('FacturasRectificadas');
      expect(names[at - 1], 'TipoRectificativa');
      expect(names.indexOf('DescripcionOperacion'), greaterThan(at));
      final id = record.findAllElements('sum1:IDFacturaRectificada').single;
      expect(
        [for (final e in id.childElements) '${e.localName}=${e.innerText}'],
        [
          'IDEmisorFactura=B12345674',
          'NumSerieFactura=F-2027-0042',
          'FechaExpedicionFactura=28-01-2027',
        ],
      );
    });

    test('a record that names none writes no block; an F1 cannot name one', () {
      final plain = XmlDocument.parse(
        verifactuRecordXml(credit, issuerName: seller.name),
      );
      expect(plain.findAllElements('sum1:FacturasRectificadas'), isEmpty);
      final invoice = verifactuRecordFor(
        invoice: _invoice(
          id: 'inv-1',
          number: 'F-2027-0042',
          gross: 12100,
          percent: 21,
          issuedAt: DateTime(2027, 1, 28),
        ),
        seller: seller,
        buyer: buyer,
        previousHuella: '',
        generatedAt: at,
      );
      expect(
        () => invoice.rectifying(number: 'X', issuedAt: DateTime(2027)),
        throwsArgumentError,
      );
    });
  });

  group('FatturaPA: a TD04 credit note names the invoice it credits', () {
    const seller = InvoiceParty(
      name: 'Spazio Prova S.r.l.',
      street: 'Via Roma 1',
      city: 'Milano',
      postalCode: '20121',
      country: 'IT',
      subdivision: 'MI',
      vatId: 'IT01234567897',
      vatRegime: 'vat_registered',
    );
    const buyer = InvoiceParty(
      name: 'Studio Nord S.r.l.',
      street: 'Corso Italia 10',
      city: 'Torino',
      postalCode: '10121',
      country: 'IT',
      vatId: 'IT09876543217',
      endpointId: 'KRRH6B9',
    );
    final credit = _invoice(
      id: 'cn-1',
      number: 'NC-2026/0001',
      gross: -1220,
      percent: 22,
      issuedAt: DateTime(2026, 10, 2),
      creditOf: 'inv-1',
    );

    EInvoiceInput input(Invoice invoice, {PrecedingInvoice? preceding}) =>
        EInvoiceInput(
          paymentReferenceRules: installedPaymentReferenceRules,
          nationalRules: installedNationalInvoiceRules,
          invoice: invoice,
          seller: seller,
          buyer: buyer,
          lineText: (line) => invoiceLineText(const ReportStrings(), line),
          reference: ActiveTaxReference.current,
          preceding: preceding,
        );

    test('DatiFattureCollegate carries IdDocumento and Data', () {
      final d = XmlDocument.parse(
        buildChannelEInvoiceXml(
          EInvoiceFormat.fatturaPa,
          input(
            credit,
            preceding: PrecedingInvoice(
              number: 'IT-2026/0042',
              issuedAt: DateTime(2026, 9, 30),
            ),
          ),
        ),
      );
      expect(d.findAllElements('TipoDocumento').single.innerText, 'TD04');
      final linked = d.findAllElements('DatiFattureCollegate').single;
      expect(
        [for (final e in linked.childElements) '${e.localName}=${e.innerText}'],
        ['IdDocumento=IT-2026/0042', 'Data=2026-09-30'],
      );
    });

    test('is never built without the invoice it credits', () {
      expect(
        () => buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, input(credit)),
        throwsArgumentError,
      );
    });

    test(
      'a replacement still names the invoice it replaces, without a date',
      () {
        final d = XmlDocument.parse(
          buildChannelEInvoiceXml(
            EInvoiceFormat.fatturaPa,
            input(
              _invoice(
                id: 'inv-2',
                number: 'IT-2026/0043',
                gross: 24400,
                percent: 22,
                issuedAt: DateTime(2026, 10, 2),
                replacesNumber: 'IT-2026/0042',
              ),
            ),
          ),
        );
        final linked = d.findAllElements('DatiFattureCollegate').single;
        expect(
          [for (final e in linked.childElements) e.localName],
          ['IdDocumento'],
        );
      },
    );
  });
}
