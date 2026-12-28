// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — the Verifactu record: the huella the AEAT recomputes, the chain
// an inspector walks, the QR the customer scans, and the record XML.
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart' show RegisterProblem, RegisterRefusal;
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../../packages/deskilo_invoice_model/test/support/deposit_documents.dart';
import './es_register_support.dart';

const _seller = InvoiceParty(
  name: 'Espacio Test SL',
  country: 'ES',
  vatId: 'ESB12345674',
  vatRegime: 'vat_registered',
);

const _buyer = InvoiceParty(
  name: 'Taller Norte SL',
  country: 'ES',
  vatId: 'ESA87654321',
);

Invoice _invoice(String number, {int net = 10000, bool credit = false}) {
  final sign = credit ? -1 : 1;
  final vat = net * 21 ~/ 100;
  return Invoice(
    id: number,
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: number,
    issuedAt: DateTime(2027, 2, 3),
    title: '2027-02',
    lines: const [],
    vatTotals: [
      InvoiceVatTotal(
        percent: 21,
        category: 'S',
        grossCents: sign * (net + vat),
        netCents: sign * net,
        vatCents: sign * vat,
      ),
    ],
    totalCents: sign * (net + vat),
    currency: 'EUR',
    memberName: 'Taller Norte SL',
    memberAddress: '',
    workspaceName: 'Espacio Test SL',
    workspaceAddress: '',
    issuerName: 'Ana',
    signature: 'a' * 64,
  );
}

final _at = DateTime(2027, 2, 3, 10, 15, 30);

List<VerifactuRecord> _chain() {
  final records = <VerifactuRecord>[];
  for (final number in ['F-1', 'F-2', 'F-3']) {
    final previous = records.isEmpty ? null : records.last;
    records.add(
      verifactuRecordFor(
        invoice: _invoice(number),
        seller: _seller,
        buyer: _buyer,
        previousHuella: previous?.huella ?? '',
        previousNumber: previous?.number ?? '',
        previousIssueDate: previous?.issueDate ?? '',
        generatedAt: _at,
      ),
    );
  }
  return records;
}

void main() {
  test('the AEAT documentation example reproduces its published huella', () {
    expect(
      verifactuHuella(
        issuerNif: '89890001K',
        number: '12345678/G33',
        issueDate: '01-01-2024',
        type: 'F1',
        taxTotal: '12.35',
        grandTotal: '123.45',
        previousHuella: '',
        generatedAt: '2024-01-01T19:20:30+01:00',
      ),
      '3C464DAF61ACB827C65FDA19F352A4E3BDC2C640E9E9FC4CC058073F38F12F60',
    );
  });

  test('the AEAT documentation examples of a chained alta and an anulación '
      'reproduce their published huellas', () {
    // The second alta of the AEAT's example chain, on the first one's huella.
    expect(
      verifactuHuella(
        issuerNif: '89890001K',
        number: '12345679/G34',
        issueDate: '01-01-2024',
        type: 'F1',
        taxTotal: '12.35',
        grandTotal: '123.45',
        previousHuella:
            '3C464DAF61ACB827C65FDA19F352A4E3BDC2C640E9E9FC4CC058073F38F12F60',
        generatedAt: '2024-01-01T19:20:35+01:00',
      ),
      'F7B94CFD8924EDFF273501B01EE5153E4CE8F259766F88CF6ACB8935802A2B97',
    );
    // Its anulación, on the second alta's huella.
    expect(
      verifactuCancellationHuella(
        issuerNif: '89890001K',
        number: '12345679/G34',
        issueDate: '01-01-2024',
        previousHuella:
            'F7B94CFD8924EDFF273501B01EE5153E4CE8F259766F88CF6ACB8935802A2B97',
        generatedAt: '2024-01-01T19:20:40+01:00',
      ),
      '177547C0D57AC74748561D054A9CEC14B4C4EA23D1BEFD6F2E69E3A388F90C68',
    );
  });

  test('a record hashes exactly the AEAT concatenation of its own fields', () {
    final r = _chain().first;
    final literal =
        'IDEmisorFactura=B12345674&NumSerieFactura=F-1'
        '&FechaExpedicionFactura=03-02-2027&TipoFactura=F1'
        '&CuotaTotal=21.00&ImporteTotal=121.00&Huella='
        '&FechaHoraHusoGenRegistro=${verifactuTimestamp(_at)}';
    expect(
      r.huella,
      sha256.convert(utf8.encode(literal)).toString().toUpperCase(),
    );
    expect(r.huella, hasLength(64));
  });

  test('the cancellation huella hashes the anulación fields', () {
    const literal =
        'IDEmisorFacturaAnulada=B12345674'
        '&NumSerieFacturaAnulada=F-1&FechaExpedicionFacturaAnulada=03-02-2027'
        '&Huella=ABC&FechaHoraHusoGenRegistro=2027-02-03T10:15:30+01:00';
    expect(
      verifactuCancellationHuella(
        issuerNif: 'B12345674',
        number: 'F-1',
        issueDate: '03-02-2027',
        previousHuella: 'ABC',
        generatedAt: '2027-02-03T10:15:30+01:00',
      ),
      sha256.convert(utf8.encode(literal)).toString().toUpperCase(),
    );
  });

  test('the timestamp carries the offset the huella hashes', () {
    final stamp = verifactuTimestamp(_at);
    expect(stamp, matches(RegExp(r'^2027-02-03T10:15:30[+-]\d\d:\d\d$')));
  });

  test('three records chain, and a tampered middle amount breaks it', () {
    final chain = _chain();
    expect(chain[1].previousHuella, chain[0].huella);
    expect(chain[2].previousHuella, chain[1].huella);
    expect(verifactuChainHolds(chain), isTrue);

    final tampered = [
      chain[0],
      chain[1].withTotals(grandTotal: '1.00'),
      chain[2],
    ];
    expect(verifactuChainHolds(tampered), isFalse);
    expect(
      verifactuChainHolds([chain[0], chain[2]]),
      isFalse,
      reason: 'a removed record leaves its successor naming a stranger',
    );
  });

  test('a credit note is an R1 stated with negative amounts', () {
    final r = verifactuRecordFor(
      invoice: _invoice('A-1', credit: true),
      seller: _seller,
      buyer: _buyer,
      previousHuella: '',
      generatedAt: _at,
    );
    expect(r.type, 'R1');
    expect(r.taxTotal, '-21.00');
    expect(r.grandTotal, '-121.00');
  });

  group('a deposit invoice and its final invoice', () {
    const deposit = [(rate: 21, net: 25000, tax: 5250)];
    const goods = [(rate: 21, net: 100000, tax: 21000)];
    // The record of [invoice] as the file the AEAT reads, each element by its name.
    ({VerifactuRecord record, String Function(String) said, XmlDocument xml}) recorded(Invoice invoice, {InvoiceParty buyer = _buyer}) {
      final record = verifactuRecordFor(invoice: invoice, seller: _seller, buyer: buyer, previousHuella: '', generatedAt: _at);
      final xml = XmlDocument.parse(verifactuRecordXml(record, issuerName: 'Espacio Test SL'));
      return (record: record, said: (name) => xml.findAllElements('sum1:$name').map((e) => e.innerText).join('|'), xml: xml);
    }

    test('the deposit is an F1 with the day its money came in, before the description as the schema orders it', () {
      final r = recorded(depositInvoice(deposit, receivedOn: '2026-11-27'));
      expect(['TipoFactura', 'FechaOperacion', 'BaseImponibleOimporteNoSujeto', 'TipoImpositivo', 'CuotaRepercutida', 'CuotaTotal', 'ImporteTotal'].map(r.said),
          ['F1', '27-11-2026', '250.00', '21.00', '52.50', '52.50', '302.50']);
      final names = [for (final e in r.xml.rootElement.childElements) e.name.local];
      expect(names.indexOf('FechaOperacion'), names.indexOf('DescripcionOperacion') - 1);
      expect(names.indexOf('FechaOperacion'), names.indexOf('TipoFactura') + 1);
      expect(r.record.withTotals().operationDate, '27-11-2026');
    });

    test('without a tax number of the customer it is an F2, and one asked before the money names no day', () {
      final r = recorded(depositInvoice(deposit), buyer: const InvoiceParty(name: 'Ana', country: 'ES'));
      expect(['TipoFactura', 'FechaOperacion', 'Destinatarios', 'ImporteTotal'].map(r.said), ['F2', '', '', '302.50']);
    });

    test('the final invoice is an F1 over what is left: its breakdown holds the deposit already taken off', () {
      final r = recorded(finalInvoice(goods, deposit));
      expect(['TipoFactura', 'FechaOperacion', 'BaseImponibleOimporteNoSujeto', 'CuotaRepercutida', 'CuotaTotal', 'ImporteTotal'].map(r.said),
          ['F1', '', '750.00', '157.50', '157.50', '907.50']);
    });

    test('a final invoice whose deposits paid it whole is a record of zero', () {
      final r = recorded(finalInvoice(goods, goods));
      expect(['TipoFactura', 'BaseImponibleOimporteNoSujeto', 'CuotaRepercutida', 'ImporteTotal'].map(r.said), ['F1', '0.00', '0.00', '0.00']);
    });

    test('a credit note of the deposit is an R1 below zero', () {
      final r = recorded(creditNoteOf(depositInvoice(deposit, receivedOn: '2026-11-27')));
      expect(['TipoFactura', 'TipoRectificativa', 'FechaOperacion', 'CuotaTotal', 'ImporteTotal'].map(r.said), ['R1', 'I', '', '-52.50', '-302.50']);
    });
  });

  test('a buyer without any tax id makes it a simplified F2', () {
    final r = verifactuRecordFor(
      invoice: _invoice('F-9'),
      seller: _seller,
      buyer: const InvoiceParty(name: 'Ana', country: 'ES'),
      previousHuella: '',
      generatedAt: _at,
    );
    expect(r.type, 'F2');
    expect(r.buyerNif, isEmpty);
  });

  test('the QR URL encodes the four fields the AEAT checks', () {
    final r = _chain().first;
    final url = verifactuQrUrl(r);
    expect(url.host, 'www2.agenciatributaria.gob.es');
    expect(url.path, '/wlpl/TIKE-CONT/ValidarQR');
    expect(url.queryParameters, {
      'nif': 'B12345674',
      'numserie': 'F-1',
      'fecha': '03-02-2027',
      'importe': '121.00',
    });
    expect(verifactuQrUrl(r, test: true).host, 'prewww2.aeat.es');

    final slashed = verifactuQrUrl(r.withTotals());
    expect(slashed.toString(), contains('numserie=F-1'));
    final odd = verifactuQrUrl(
      const VerifactuRecord(
        issuerNif: 'B1',
        number: '12345678/G33',
        issueDate: '01-01-2024',
        type: 'F1',
        taxTotal: '0.00',
        grandTotal: '1.00',
        previousHuella: '',
        generatedAt: '',
        huella: '',
      ),
    );
    expect(odd.toString(), contains('numserie=12345678%2FG33'));
  });

  test('the legend is the fixed Spanish wording', () {
    expect(verifactuLegend, 'VERI*FACTU');
    expect(
      verifactuMention,
      'Factura verificable en la sede electrónica de la AEAT',
    );
  });

  test(
    'the record XML chains the first record and names the previous after',
    () {
      final chain = _chain();
      XmlDocument parse(VerifactuRecord r) => XmlDocument.parse(
        verifactuRecordXml(r, issuerName: 'Espacio Test SL'),
      );
      String text(XmlDocument d, String name) =>
          d.findAllElements('sum1:$name').first.innerText;

      final first = parse(chain[0]);
      expect(first.rootElement.name.qualified, 'sum1:RegistroAlta');
      expect(text(first, 'PrimerRegistro'), 'S');
      expect(first.findAllElements('sum1:RegistroAnterior'), isEmpty);
      expect(text(first, 'Huella'), chain[0].huella);
      expect(text(first, 'TipoHuella'), '01');
      expect(
        text(first, 'NIF'),
        'A87654321',
        reason: 'a Spanish buyer is named by its NIF',
      );
      expect(text(first, 'CalificacionOperacion'), 'S1');
      expect(text(first, 'CuotaRepercutida'), '21.00');

      final second = parse(chain[1]);
      expect(second.findAllElements('sum1:PrimerRegistro'), isEmpty);
      final previous = second.findAllElements('sum1:RegistroAnterior').single;
      expect(
        previous.findElements('sum1:NumSerieFactura').single.innerText,
        'F-1',
      );
      expect(
        previous.findElements('sum1:Huella').single.innerText,
        chain[0].huella,
      );
    },
  );

  group('the sandbox test record (#3932)', () {
    test('it starts a chain of its own and never touches the live one', () {
      final live = _chain();
      final before = [for (final r in live) r.huella];
      final test = verifactuTestRecordFor(
        preview: _invoice('TEST-20270203101530'),
        seller: _seller,
        buyer: _buyer,
        generatedAt: _at,
      );
      expect(test.isFirst, isTrue);
      expect(test.previousHuella, isEmpty);
      expect(before, isNot(contains(test.huella)));
      expect(verifactuChainHolds([test]), isTrue);
      expect(verifactuChainHolds(live), isTrue);
      expect([for (final r in live) r.huella], before);
      expect(
        test.huella,
        verifactuRecordFor(
          invoice: _invoice('TEST-20270203101530'),
          seller: _seller,
          buyer: _buyer,
          previousHuella: '',
          generatedAt: _at,
        ).huella,
        reason: 'the same record as the first of any chain: nothing of the '
            'live chain enters it',
      );
    });

    test('a test is an ordinary alta: a credit note is refused', () {
      expect(
        () => verifactuTestRecordFor(
          preview: _invoice('TEST-1', credit: true),
          seller: _seller,
          buyer: _buyer,
          generatedAt: _at,
        ),
        throwsArgumentError,
      );
    });

    test('the submission is the SOAP document of one record, issuer named', () {
      final test = verifactuTestRecordFor(
        preview: _invoice('TEST-20270203101530'),
        seller: _seller,
        buyer: _buyer,
        generatedAt: _at,
      );
      final xml = verifactuSubmissionXml(test, issuerName: 'Espacio & Test SL');
      final doc = XmlDocument.parse(xml);
      final envelope = doc.rootElement;
      expect(envelope.name.qualified, 'soapenv:Envelope');
      final body = envelope.getElement('soapenv:Body')!;
      final submission = body.getElement('sum:RegFactuSistemaFacturacion')!;
      final issuer = submission
          .getElement('sum:Cabecera')!
          .getElement('sum1:ObligadoEmision')!;
      expect(issuer.getElement('sum1:NombreRazon')!.innerText, 'Espacio & Test SL');
      expect(issuer.getElement('sum1:NIF')!.innerText, test.issuerNif);
      final wrappers = submission.findElements('sum:RegistroFactura').toList();
      expect(wrappers, hasLength(1), reason: 'a test submits exactly one record');
      final alta = wrappers.single.getElement('sum1:RegistroAlta')!;
      expect(
        alta
            .getElement('sum1:IDFactura')!
            .getElement('sum1:NumSerieFactura')!
            .innerText,
        'TEST-20270203101530',
      );
      expect(
        alta
            .getElement('sum1:Encadenamiento')!
            .getElement('sum1:PrimerRegistro')!
            .innerText,
        'S',
        reason: 'the test record chains to nothing',
      );
      expect(alta.getElement('sum1:Huella')!.innerText, test.huella);
      expect(xml, contains('&amp;'), reason: 'the issuer name is escaped');
    });
  });

  test('#4938 -- a record states euros: a yen or a dinar invoice is refused by name, never converted', () {
    for (final currency in ['JPY', 'BHD']) {
      expect(
        () => verifactuRecordFor(
          invoice: _invoice('F-9').copyWith(currency: currency),
          seller: _seller,
          buyer: _buyer,
          previousHuella: '',
          generatedAt: _at,
        ),
        throwsA(isA<RegisterRefusal>().having((e) => e.problem, 'problem', RegisterProblem.currency)),
        reason: currency,
      );
    }
  });
}
