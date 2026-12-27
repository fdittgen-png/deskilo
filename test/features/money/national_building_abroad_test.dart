// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Work on a building abroad in the national formats: each names the place of supply as the reason for the missing VAT, whatever
// the country of the customer, on the line and in the totals of the document.
import 'dart:io';

import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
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

/// The Verifactu breakdown of [invoice]: the qualification, the rate and tax where stated, and the amount.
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
        for (final tag in ['ClaveRegimen', 'CalificacionOperacion', 'TipoImpositivo', 'CuotaRepercutida', 'BaseImponibleOimporteNoSujeto'])
          ..._all(e, tag),
      ].join(' '),
  ];
}

/// The SII message of [invoice]: the kind of its subject sales, and what is not subject by the rules of location.
({List<String> subject, List<String> elsewhere}) _sii(Invoice invoice) {
  final doc = XmlDocument.parse(
    siiFacturasEmitidasXml([invoice], vatId: 'ESB12345674', name: 'Espacio', reference: ActiveTaxReference.current),
  );
  return (subject: _all(doc, 'TipoNoExenta'), elsewhere: _all(doc, 'ImporteTAIReglasLocalizacion'));
}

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

    test('goods are no service: they keep the entry they had', () {
      final goods = abroadLine(10000, category: 'G', supply: 'goods');
      expect(_verifactu(abroadInvoice('ES', 'US', [goods])), ['01 S1 0.00 0.00 100.00']);
      expect(
        _verifactu(abroadInvoice('ES', 'US', [goods, abroadLine(4000, category: 'G')])),
        ['01 N2 40.00', '01 S1 0.00 0.00 100.00'],
      );
    });

    test('the SII message holds to its schema for a customer at home, in the Union and outside it', () {
      for (final buyer in ['ES', 'DE', 'US']) {
        final invoice = abroadInvoice('ES', buyer, [abroadLine(4000), abroadLine(10000, place: 'FR'), abroadLine(500, category: 'G', place: 'CH')]);
        final xml = siiFacturasEmitidasXml([invoice], vatId: 'ESB12345674', name: 'Espacio', reference: ActiveTaxReference.current);
        expect(_siiSchemaFault(xml), isNull, reason: buyer);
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
