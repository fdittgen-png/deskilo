// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The boxes of the Modelo 303 for sales without VAT count the documents as the libro and the SII do. The documents and the parts
// the server makes of them are those of supabase/tests/database/1451_untaxed_kinds_apart.sql, read from that file.
import 'dart:io';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/vat_return_documents.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/building_abroad_documents.dart';
import 'es_register_support.dart';

final _server = File('supabase/tests/database/1451_untaxed_kinds_apart.sql').readAsStringSync();

/// A line as the server's test writes it: category, what is sold, cents before VAT, rate, country of the building.
InvoiceLine _line(String words) {
  final [category, supply, cents, percent, place] = words.split(' ');
  final net = int.parse(cents);
  final rate = num.parse(percent);
  final gross = (net * (1 + rate / 100)).round();
  return invoiceLineFromSnapshot({
    'kind': 'service',
    'quantity': 1,
    'label': supply,
    'amount_cents': gross,
    'vat_percent': rate,
    'vat_category': category,
    'commercial': {
      'version': 1,
      'line_id': '00000000-0000-4000-8000-000000000001',
      if (net < 0) 'credits_line_id': '00000000-0000-4000-8000-000000000001',
      'position': 1,
      'description': supply,
      'quantity': '1',
      'unit': {'code': 'hour', 'label': 'h', 'un_ece_code': 'HUR'},
      'unit_price': {'amount': (net.abs() / 100).toStringAsFixed(2), 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
      'supply': supply,
      'tax_facts': <String, Object?>{},
      'amounts': {'currency': 'EUR', 'net_minor': '$net', 'tax_minor': '${gross - net}', 'gross_minor': '$gross', 'rule': 'half_up_per_line'},
      if (place != '-') 'place_country': place,
    },
  });
}

/// The documents of the server's test by their number.
final Map<String, Invoice> _documents = {
  for (final m in RegExp(r"^select pg_temp\.invoice\('([^']+)', '([^']+)', '(\w+)', '([^']+)'\);$", multiLine: true).allMatches(_server))
    m[1]!: _document(m[1]!, DateTime.parse(m[2]!), m[3]!, [for (final l in m[4]!.split(', ')) _line(l)]),
};

/// The invoice or credit note [number] of [day] for a customer in [buyer], identified by a number.
Invoice _document(String number, DateTime day, String buyer, List<InvoiceLine> lines) {
  final invoice = abroadInvoice('ES', buyer, lines, number: number);
  return invoice.copyWith(
    issuedAt: day,
    buyerParty: invoice.buyerParty!.copyWith(vatId: buyer == 'CH' ? '123456789' : invoice.buyerParty!.vatId),
  );
}

/// The payments of PARTS, as the server's test records them.
final _paid = [
  for (final m in RegExp(r"\((\d+), date '([\d-]+)'\)").allMatches(_server))
    TaxPointPayment(DateTime.parse(m[2]!), int.parse(m[1]!)),
];

/// The tax points of [invoices] for the return of [country].
List<VatTaxPointAmount> _ledger(Iterable<Invoice> invoices, String country) => vatTaxPointLedger(
  invoices,
  matches: {
    'PARTS': InvoiceMatch(invoiceId: 'PARTS', paidCents: 30103, resolution: 'exact', matchedAt: DateTime(2026, 6, 25)),
  },
  instalments: {'PARTS': _paid},
  basis: vatTaxPointBasis('ES', null, reference: ActiveTaxReference.current).forReturnOf(country),
  reference: ActiveTaxReference.current,
  dayOf: (at) => DateTime(at.year, at.month, at.day),
);

/// The parts of the document [number] in the words of the server's test.
String _parts(String number) {
  final parts = _ledger([_documents[number]!], 'ES')
    ..sort((a, b) {
      if (a.on != b.on) return a.on.compareTo(b.on);
      return a.percent != b.percent ? b.percent.compareTo(a.percent) : a.returnCategory.compareTo(b.returnCategory);
    });
  return [
    for (final a in parts)
      '${a.on.toIso8601String().substring(0, 10)} ${a.percent.round()} '
          '${a.returnCategory.isEmpty ? 'S' : a.returnCategory} ${a.grossCents} ${a.netCents}',
  ].join(', ');
}

/// The net of each box of the form of [country] for [lines].
Map<String, int> _boxes(String country, List<VatDeclarationLine> lines) => {
  for (final b in vatFormBoxes(country, lines, periodEnd: DateTime(2026, 3, 31), reference: ActiveTaxReference.current)) b.code: b.netCents,
};

/// The documents of the first quarter.
final _quarter = [for (final i in _documents.values) if (i.number != 'PARTS') i];

/// The Spanish return of the first quarter.
List<VatDeclarationLine> _spain() => vatDeclarationLinesOf(_ledger(_quarter, 'ES'), DateTime(2026), DateTime(2026, 3, 31));

/// The return line of [net] without VAT in [category], as the server writes it.
VatDeclarationLine _stored(String category, int net) => VatDeclarationLine(
  percent: 0,
  category: category,
  grossCents: net,
  netCents: net,
  vatCents: 0,
  invoiceCount: 1,
);

void main() {
  test('every part the server makes of a document is the one the app makes', () {
    final expected = {
      for (final m in RegExp(r"pg_temp\.parts\('([^']+)'\), '([^']+)'").allMatches(_server)) m[1]!: m[2]!,
    };
    expect(_documents, hasLength(17));
    expect(expected, hasLength(12));
    expect({for (final number in expected.keys) number: _parts(number)}, expected);
  });

  test('the boxes 59, 60, 120 and 122 come to the libro and to the SII', () {
    final boxes = _boxes('ES', _spain());
    expect({for (final code in ['59', '60', '120', '122']) code: boxes[code]}, {'59': 24300, '60': 45000, '120': 60300, '122': 8100});

    // the libro: the sum of each cause, what is sold inside the Union (E5, and N2 for a service) apart from the other N2
    final libro = <String, int>{};
    for (final row in esLibroExpedidas(_quarter, activity: '', reference: ActiveTaxReference.current).rows.skip(2)) {
      final cause = '${row[18]}${row[19]}';
      final box = switch (cause) {
        'E2' => '60',
        'S2' => '122',
        'E5' => '59',
        'N2' => '${row[11]}'.startsWith('SERVICE-UNION') ? '59' : '120',
        _ => cause,
      };
      libro[box] = (libro[box] ?? 0) + ((row[21]! as XlsxAmount).value * 100).round();
    }
    expect(libro, {'59': 24300, '60': 45000, '120': 60300, '122': 8100});

    // the SII: exempt by cause, subject with the reverse charge, not subject by the rules of location
    final sii = <String, int>{};
    void add(String key, String amount) => sii[key] = (sii[key] ?? 0) + (double.parse(amount) * 100).round();
    String text(XmlElement e, String tag) => e.descendantElements.firstWhere((x) => x.name.local == tag).innerText;
    for (final invoice in _quarter) {
      final doc = XmlDocument.parse(
        siiFacturasEmitidasXml([invoice], vatId: 'ESB12345674', name: 'Espacio', reference: ActiveTaxReference.current),
      );
      for (final e in doc.descendantElements) {
        switch (e.name.local) {
          case 'DetalleExenta':
            add(text(e, 'CausaExencion'), text(e, 'BaseImponible'));
          case 'NoExenta':
            add(text(e, 'TipoNoExenta'), text(e, 'BaseImponible'));
          case 'ImporteTAIReglasLocalizacion':
            add('N2', e.innerText);
        }
      }
    }
    expect(sii, {'E2': boxes['60'], 'S2': boxes['122'], 'E5': 13500, 'N2': boxes['59']! - 13500 + boxes['120']!});
  });

  test('the parts of the form of every other country are what they were, and so are its boxes', () {
    for (final country in ['AT', 'BE', 'CA', 'CH', 'DE', 'FR', 'GB', 'IE', 'IT', 'LU', 'NL', 'PL', 'PT', 'RO', 'US']) {
      List<VatDeclarationLine> lines(String of) =>
          vatDeclarationLinesOf(_ledger(_documents.values, of), DateTime(2026), DateTime(2026, 12, 31));
      expect([for (final l in lines(country)) l.toJson()], [for (final l in lines('')) l.toJson()], reason: country);
      expect(_boxes(country, lines(country)), _boxes(country, lines('')), reason: country);
    }
  });

  test('the kinds never change what a document comes to on a day at a rate', () {
    Map<String, (int, int)> sums(String country) {
      final out = <String, (int, int)>{};
      for (final a in _ledger(_documents.values, country)) {
        final key = '${a.invoiceId} ${a.on} ${a.percent}';
        final (gross, net) = out[key] ?? (0, 0);
        out[key] = (gross + a.grossCents, net + a.netCents);
      }
      return out;
    }

    expect(sums('ES'), sums(''));
  });

  test('the documents behind each box are those of its kind', () {
    final stored = VatDeclaration(
      id: 'd',
      workspaceId: 'ws',
      periodStart: DateTime(2026),
      periodEnd: DateTime(2026, 3, 31),
      status: 'prepared',
      lines: _spain(),
      totalNetCents: 137700,
      totalVatCents: 0,
      currency: 'EUR',
      invoiceCount: 16,
      createdAt: DateTime.utc(2026, 4),
    );
    final behind = {
      for (final b in vatBoxDocuments(stored, _ledger(_quarter, 'ES'), country: 'ES', reference: ActiveTaxReference.current))
        b.box.code: {for (final a in b.documents) a.invoiceId},
    };
    expect(behind['60'], {'GOODS-OUT', 'GOODS-OUT-C', 'BOTH', 'BOTH-C'});
    expect(behind['122'], {'HOME', 'HOME-C'});
    expect(behind['59'], {'GOODS-UNION', 'GOODS-UNION-C', 'SERVICE-UNION', 'SERVICE-UNION-C'});
  });

  test('a return stored before the kinds were apart keeps its boxes', () {
    final boxes = _boxes('ES', [_stored('AE', 32400), _stored('G', 72000), _stored('abroad', 33300)]);
    expect((boxes['59'], boxes['120']), (32400, 72000));
    expect((boxes['60'] ?? 0, boxes['122'] ?? 0), (0, 0));
  });
}
