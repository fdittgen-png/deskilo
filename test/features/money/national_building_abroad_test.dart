// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Work on a building abroad, services and goods for a customer abroad in the national formats: each names its own reason for the
// missing VAT, on the line and in the totals of the document. Work on a building does so whatever the country of the customer.
import 'dart:io';

import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/stamp_duty.dart';
import 'package:deskilo/features/money/domain/vat_register_it.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/building_abroad_documents.dart';
import 'es_register_support.dart';

/// The channel document of [invoice] in [format], parsed.
XmlDocument _channel(EInvoiceFormat format, Invoice invoice) => XmlDocument.parse(
  buildChannelEInvoiceXml(
    format,
    EInvoiceInput(
      paymentReferenceRules: installedPaymentReferenceRules,
      nationalRules: installedNationalInvoiceRules,
      invoice: invoice,
      seller: invoice.sellerParty!,
      buyer: invoice.buyerParty!,
      lineText: (line) => line.label,
      reference: ActiveTaxReference.current,
      preceding: invoice.creditOfInvoiceId == null
          ? null
          : PrecedingInvoice.of(abroadInvoice('IT', 'IT', [abroadLine(14000)], number: 'F-0')),
      creditedLineNote: const ReportStrings().creditedLine,
    ),
  ),
);

/// The texts of the elements [tag] below [node], in document order.
List<String> _all(XmlNode node, String tag) => [
  for (final e in node.descendantElements)
    if (e.name.local == tag) e.innerText,
];

/// What a FatturaPA says: the Natura and the INVCONT note of each line, and the Natura and amount of each total.
({List<String> lines, List<String> totals}) _sdi(Invoice invoice) {
  final doc = _channel(EInvoiceFormat.fatturaPa, invoice);
  String said(XmlElement e) => [..._all(e, 'Natura'), ..._all(e, 'TipoDato')].join(' ');
  return (
    lines: [for (final e in doc.findAllElements('DettaglioLinee')) said(e)],
    totals: [
      for (final e in doc.findAllElements('DatiRiepilogo')) '${said(e)} ${_all(e, 'ImponibileImporto').single}',
    ],
  );
}

/// What an FA(3) says: P_12 of each line, the totals of sales without VAT, and P_18.
({List<String> lines, Map<String, String> totals, String reverse}) _ksef(Invoice invoice) {
  final doc = _channel(EInvoiceFormat.ksefFa3, invoice);
  return (
    lines: _all(doc, 'P_12'),
    totals: {
      for (final e in doc.descendantElements)
        if (e.name.local.startsWith('P_13_')) e.name.local: e.innerText,
    },
    reverse: _all(doc, 'P_18').single,
  );
}

/// Why [invoice] charges no VAT, as its printed document says it.
String _printedReason(Invoice invoice) =>
    '${invoiceReportData(const ReportStrings(), invoice, reference: ActiveTaxReference.current, proforma: false, copy: false)['exemption_reason']}';

/// The Verifactu breakdown of [invoice]: the regime key, the qualification or the cause of the exemption, the rate and tax where
/// stated, and the amount.
List<String> _verifactu(Invoice invoice) {
  final record = verifactuRecordFor(
    invoice: invoice,
    seller: invoice.sellerParty!,
    buyer: invoice.buyerParty!,
    previousHuella: '',
    generatedAt: DateTime(2027, 2, 3, 10),
  );
  final doc = XmlDocument.parse(verifactuRecordXml(record, issuerName: 'Espacio'));
  return [
    for (final e in doc.descendantElements.where((e) => e.name.local == 'DetalleDesglose'))
      [
        for (final tag in _verifactuTags) ..._all(e, tag),
      ].join(' '),
  ];
}

/// What [_verifactu] reads of one entry of the breakdown.
const _verifactuTags = [
  'ClaveRegimen',
  'CalificacionOperacion',
  'OperacionExenta',
  'TipoImpositivo',
  'CuotaRepercutida',
  'BaseImponibleOimporteNoSujeto',
];

/// The SII message of [invoice].
String _siiXml(Invoice invoice) =>
    siiFacturasEmitidasXml([invoice], vatId: 'ESB12345674', name: 'Espacio', reference: ActiveTaxReference.current);

/// The SII message of [invoice]: the kind of its subject sales, and what is not subject by the rules of location.
({List<String> subject, List<String> elsewhere}) _sii(Invoice invoice) {
  final doc = XmlDocument.parse(_siiXml(invoice));
  return (subject: _all(doc, 'TipoNoExenta'), elsewhere: _all(doc, 'ImporteTAIReglasLocalizacion'));
}

/// The regime keys of the SII message of [invoice], the first one first, and what each kind of operation says: its name, the cause
/// of an exemption, and the amounts that are exempt or not subject.
({List<String> keys, List<String> operations}) _siiOperations(Invoice invoice) {
  final doc = XmlDocument.parse(_siiXml(invoice));
  return (
    keys: [
      for (final e in doc.descendantElements)
        if (e.name.local.startsWith('ClaveRegimenEspecialOTrascendencia')) e.innerText,
    ],
    operations: [
      for (final e in doc.descendantElements)
        if (const {'DesgloseFactura', 'PrestacionServicios', 'Entrega'}.contains(e.name.local))
          [
            e.name.local,
            for (final tag in ['CausaExencion', 'BaseImponible', 'ImporteTAIReglasLocalizacion']) ..._all(e, tag),
          ].join(' '),
    ],
  );
}

/// [invoice] with a customer who names itself by a number of its own country, as the SII asks of one abroad.
Invoice _identified(Invoice invoice) => invoice.copyWith(buyerParty: invoice.buyerParty!.copyWith(vatId: '123456789'));

/// A line of exported goods of [cents].
InvoiceLine _exported(int cents) => abroadLine(cents, category: 'G', supply: 'goods');

/// The Natura and net of each row of the registro IVA for [invoice].
List<String> _registro(Invoice invoice) => [
  for (final row in registroFattureEmesseCsv([invoice], from: DateTime(2026), to: DateTime(2028)).trim().split('\r\n').skip(1))
    '${row.split(';')[7]} ${row.split(';')[4]}',
];

/// What xmllint says against [xml] by the schema of the SII kept in the repository; null when it is valid.
String? _siiSchemaFault(String xml) {
  final dir = Directory.systemTemp.createTempSync('sii');
  try {
    final message = File('${dir.path}/sii.xml')..writeAsStringSync(xml);
    final said = Process.runSync('xmllint', ['--nonet', '--noout', '--schema', 'test/fixtures/vat_filing/es_sii/SuministroLR.xsd', message.path]);
    return said.exitCode == 0 ? null : '${said.stderr}';
  } finally {
    dir.deleteSync(recursive: true);
  }
}

/// Whether this machine has xmllint.
bool _hasXmllint() {
  try {
    return Process.runSync('xmllint', ['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  group('Italy', () {
    test('a building in the Union is N2.1 with the note, whoever the customer is', () {
      for (final buyer in ['IT', 'DE', 'US']) {
        final invoice = abroadInvoice('IT', buyer, [abroadLine(10000, place: 'FR')]);
        expect(_sdi(invoice), (lines: ['N2.1 INVCONT'], totals: ['N2.1 100.00']).asMatcher, reason: buyer);
        expect(_registro(invoice), ['N2.1 100.00'], reason: buyer);
      }
    });

    test('a building outside the Union is N2.1 without the note, whoever the customer is', () {
      for (final buyer in ['IT', 'DE', 'US']) {
        final invoice = abroadInvoice('IT', buyer, [abroadLine(10000, category: 'G', place: 'CH')]);
        expect(_sdi(invoice), (lines: ['N2.1'], totals: ['N2.1 100.00']).asMatcher, reason: buyer);
        expect(_registro(invoice), ['N2.1 100.00'], reason: buyer);
      }
    });

    test('a reverse charge set by hand for a building outside the Union has no note', () {
      final invoice = abroadInvoice('IT', 'DE', [abroadLine(10000, place: 'CH')]);
      expect(_sdi(invoice).lines, ['N2.1']);
    });

    test('a reverse charge at home beside a building abroad keeps its own Natura and total', () {
      final invoice = abroadInvoice('IT', 'IT', [abroadLine(4000), abroadLine(10000, place: 'FR')]);
      expect(_sdi(invoice), (lines: ['N6.9', 'N2.1 INVCONT'], totals: ['N6.9 40.00', 'N2.1 100.00']).asMatcher);
      expect(_registro(invoice), ['N6.9 40.00', 'N2.1 100.00']);
    });

    test('one Natura is one total: buildings inside and outside the Union add up', () {
      final invoice = abroadInvoice('IT', 'IT', [abroadLine(4000, place: 'FR'), abroadLine(10000, category: 'G', place: 'CH')]);
      expect(_sdi(invoice), (lines: ['N2.1 INVCONT', 'N2.1'], totals: ['N2.1 140.00']).asMatcher);
      expect(_registro(invoice), ['N2.1 140.00']);
    });

    test('a service to a business in the Union carries the note too, one at home does not', () {
      expect(_sdi(abroadInvoice('IT', 'DE', [abroadLine(10000)])).lines, ['N2.1 INVCONT']);
      expect(_sdi(abroadInvoice('IT', 'IT', [abroadLine(10000)])).lines, ['N6.9']);
    });

    test('a service to a business outside the Union is N2.1 without the note, exported goods stay N3.1', () {
      final service = abroadInvoice('IT', 'US', [abroadLine(4000, category: 'G')]);
      expect(_sdi(service), (lines: ['N2.1'], totals: ['N2.1 40.00']).asMatcher);
      expect(_registro(service), ['N2.1 40.00']);
      final goods = abroadInvoice('IT', 'US', [_exported(10000)]);
      expect(_sdi(goods), (lines: ['N3.1'], totals: ['N3.1 100.00']).asMatcher);
      expect(_registro(goods), ['N3.1 100.00']);
    });

    test('a service and goods for a customer outside the Union stand in two totals', () {
      final invoice = abroadInvoice('IT', 'US', [_exported(10000), abroadLine(4000, category: 'G')]);
      expect(_sdi(invoice), (lines: ['N3.1', 'N2.1'], totals: ['N2.1 40.00', 'N3.1 100.00']).asMatcher);
      expect(_registro(invoice), ['N2.1 40.00', 'N3.1 100.00']);
    });

    test('a credit note states what it gives back under the same Natura', () {
      final invoice = abroadInvoice('IT', 'IT', [abroadLine(-4000), abroadLine(-10000, place: 'FR')]);
      expect(_sdi(invoice).totals, ['N6.9 40.00', 'N2.1 100.00']);
      expect(_registro(invoice), ['N6.9 -40.00', 'N2.1 -100.00']);
    });

    test('no stamp duty is owed on it', () {
      expect(stampDutyMention(abroadInvoice('IT', 'IT', [abroadLine(10000, place: 'FR')])), isNull);
    });
  });

  group('Poland', () {
    test('a building abroad is np I in P_13_8, whoever the customer is', () {
      for (final buyer in ['PL', 'DE', 'US']) {
        for (final (category, place, reverse) in [('AE', 'FR', '1'), ('G', 'CH', '2')]) {
          final said = _ksef(abroadInvoice('PL', buyer, [abroadLine(10000, category: category, place: place)]));
          expect(said.lines, ['np I'], reason: '$buyer $place');
          expect(said.totals, {'P_13_8': '100.00'}, reason: '$buyer $place');
          expect(said.reverse, reverse, reason: '$buyer $place');
        }
      }
    });

    test('a line at home and one abroad of the same category stand in two totals', () {
      final home = _ksef(abroadInvoice('PL', 'PL', [abroadLine(4000), abroadLine(10000, place: 'FR')]));
      expect(home.lines, ['oo', 'np I']);
      expect(home.totals, {'P_13_8': '100.00', 'P_13_10': '40.00'});
      final union = _ksef(abroadInvoice('PL', 'DE', [abroadLine(4000), abroadLine(10000, place: 'FR')]));
      expect(union.lines, ['np II', 'np I']);
      expect(union.totals, {'P_13_8': '100.00', 'P_13_9': '40.00'});
    });

    test('a service to a business outside the Union is np I in P_13_8, exported goods stay 0 EX in P_13_6_3', () {
      final service = _ksef(abroadInvoice('PL', 'US', [abroadLine(4000, category: 'G')]));
      expect([service.lines, service.totals], [['np I'], {'P_13_8': '40.00'}]);
      final goods = _ksef(abroadInvoice('PL', 'US', [_exported(10000)]));
      expect([goods.lines, goods.totals], [['0 EX'], {'P_13_6_3': '100.00'}]);
      final both = _ksef(abroadInvoice('PL', 'US', [_exported(10000), abroadLine(4000, category: 'G')]));
      expect([both.lines, both.totals], [['0 EX', 'np I'], {'P_13_6_3': '100.00', 'P_13_8': '40.00'}]);
    });

    test('P_18 is 1 exactly where the printed invoice says that the customer owes the VAT', () {
      for (final (buyer, line, owes) in [
        ('PL', abroadLine(4000), true),
        ('DE', abroadLine(4000), true),
        ('DE', abroadLine(4000, supply: 'goods'), true),
        ('DE', abroadLine(4000, place: 'FR'), true),
        ('DE', _exported(4000), false),
        ('US', abroadLine(4000, category: 'G'), false),
        ('US', _exported(4000), false),
      ]) {
        final invoice = abroadInvoice('PL', buyer, [line]);
        final reason = '$buyer ${line.vatCategory} ${line.exactFacts?.supply}';
        expect(_printedReason(invoice).contains('odwrotne obciążenie'), owes, reason: 'printed, $reason');
        expect(_ksef(invoice).reverse, owes ? '1' : '2', reason: reason);
      }
    });
  });

  group('Spain', () {
    test('a building abroad is N2 without rate and tax, whoever the customer is', () {
      for (final buyer in ['ES', 'DE', 'US']) {
        for (final (category, place) in [('AE', 'FR'), ('G', 'CH')]) {
          final invoice = abroadInvoice('ES', buyer, [abroadLine(10000, category: category, place: place)]);
          expect(_verifactu(invoice), ['01 N2 100.00'], reason: '$buyer $place');
          expect(_sii(invoice), (subject: <String>[], elsewhere: ['100.00']).asMatcher, reason: '$buyer $place');
        }
      }
    });

    test('every service to a business abroad is N2, one at home stays S2', () {
      expect(_verifactu(abroadInvoice('ES', 'DE', [abroadLine(10000)])), ['01 N2 100.00']);
      expect(_verifactu(abroadInvoice('ES', 'US', [abroadLine(10000, category: 'G')])), ['01 N2 100.00']);
      expect(_verifactu(abroadInvoice('ES', 'ES', [abroadLine(10000)])), ['01 S2 0.00 0.00 100.00']);
    });

    test('exported goods are an exempt export under key 02, the same in Verifactu and in the SII', () {
      final goods = _identified(abroadInvoice('ES', 'US', [_exported(10000)]));
      expect(_verifactu(goods), ['02 E2 100.00']);
      expect(_siiOperations(goods), (keys: ['02'], operations: ['Entrega E2 100.00']).asMatcher);
      final unnamed = abroadInvoice('ES', 'US', [_exported(10000)]);
      expect(_siiOperations(unnamed), (keys: ['02'], operations: ['DesgloseFactura E2 100.00']).asMatcher);
    });

    test('a service beside exported goods keeps its own entry, and the SII names both keys', () {
      final both = _identified(abroadInvoice('ES', 'US', [_exported(10000), abroadLine(4000, category: 'G')]));
      expect(_verifactu(both), ['01 N2 40.00', '02 E2 100.00']);
      expect(
        _siiOperations(both),
        (keys: ['02', '01'], operations: ['PrestacionServicios 40.00', 'Entrega E2 100.00']).asMatcher,
      );
    });

    test('a sale at a zero rate and goods delivered inside the Union name one cause in Verifactu and in the SII', () {
      final zero = abroadInvoice('ES', 'ES', [abroadLine(10000, category: 'Z')]);
      expect(_verifactu(zero), ['02 E2 100.00']);
      expect(_siiOperations(zero), (keys: ['02'], operations: ['DesgloseFactura E2 100.00']).asMatcher);
      for (final category in ['K', uncl5305ReverseCharge]) {
        final delivered = abroadInvoice('ES', 'DE', [abroadLine(10000, category: category, supply: 'goods')]);
        expect(_verifactu(delivered), ['01 E5 100.00'], reason: category);
        expect(_siiOperations(delivered), (keys: ['01'], operations: ['Entrega E5 100.00']).asMatcher, reason: category);
        expect(_siiSchemaFault(_siiXml(delivered)), isNull, reason: category);
      }
    }, skip: _hasXmllint() ? false : 'xmllint is not installed');

    test('goods beside a service for one customer in the Union keep a cause each', () {
      final both = abroadInvoice('ES', 'DE', [abroadLine(10000, supply: 'goods'), abroadLine(4000)]);
      expect(_verifactu(both), ['01 N2 40.00', '01 E5 100.00']);
      expect(_siiOperations(both), (keys: ['01'], operations: ['PrestacionServicios 40.00', 'Entrega E5 100.00']).asMatcher);
    });

    test('goods under a reverse charge at home are owed by the customer', () {
      final sold = abroadInvoice('ES', 'ES', [abroadLine(10000, supply: 'goods')]);
      expect(_verifactu(sold), ['01 S2 0.00 0.00 100.00']);
      expect(_sii(sold), (subject: ['S2'], elsewhere: <String>[]).asMatcher);
    });

    test('exported goods stay out of the 347, as exports do', () {
      final sold = abroadInvoice('ES', 'ES', [_exported(900000)]);
      expect(modelo347Lines([sold], year: 2027, reference: ActiveTaxReference.current, immediateSupply: false)!.lines, isEmpty);
    });

    test('the SII message holds to its schema for a customer at home, in the Union and outside it', () {
      for (final buyer in ['ES', 'DE', 'US']) {
        final invoice = abroadInvoice('ES', buyer, [abroadLine(4000), abroadLine(10000, place: 'FR'), abroadLine(500, category: 'G', place: 'CH')]);
        expect(_siiSchemaFault(_siiXml(invoice)), isNull, reason: buyer);
      }
      final goods = [_exported(10000)];
      final both = [...goods, abroadLine(4000, category: 'G')];
      for (final lines in [goods, both]) {
        expect(_siiSchemaFault(_siiXml(_identified(abroadInvoice('ES', 'US', lines)))), isNull, reason: '${lines.length} lines');
      }
    }, skip: _hasXmllint() ? false : 'xmllint is not installed');

    test('a reverse charge at home beside a building abroad stands apart', () {
      final invoice = abroadInvoice('ES', 'ES', [abroadLine(4000), abroadLine(10000, place: 'FR')]);
      expect(_verifactu(invoice), ['01 S2 0.00 0.00 40.00', '01 N2 100.00']);
      expect(_sii(invoice), (subject: ['S2'], elsewhere: ['100.00']).asMatcher);
    });
  });
}

/// Records with lists compare by identity; as text they compare by what they say.
extension on Record {
  /// Matches a record that prints as this one.
  Matcher get asMatcher => predicate<Object?>((other) => '$other' == '$this', '$this');
}
