// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The registers of Spain and Italy hold what the till sold: the answer of the server and the return of the same month are read
// from the proof of the server function (supabase/tests/database/1561_receipts_as_issued.sql), so book and return are compared
// with the same receipts the database was asked about. The month holds two series, two rates and a zero rate, a correction, a sale
// after midnight, a sale in another currency, a receipt without lines, and the invoice F-1 that was paid at the till.
import 'dart:convert' show jsonDecode, utf8;
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/vat_register_files.dart';
import 'package:deskilo/features/money/data/supabase_till_vat_days.dart';
import 'package:deskilo/features/money/domain/till_in_returns.dart';
import 'package:deskilo/features/money/domain/vat_filing_files.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _proof = 'supabase/tests/database/1561_receipts_as_issued.sql';

/// The text of the proof between the mark [from] and the mark [to], without the quotes of SQL.
Object? _pinned(String from, String to) {
  final text = File(_proof).readAsStringSync().split('-- $from\n')[1].split('-- $to')[0].trim();
  return jsonDecode(text.substring(text.indexOf("'") + 1, text.lastIndexOf("'")));
}

/// The receipts of March 2026 as the server answers them.
TillIssued _march() => tillIssuedOf(_pinned('MONTH', 'END OF MONTH'));

/// The return of that month: net and tax of each rate, the invoice F-1 among them.
Map<String, (int, int)> _return() => {
  for (final r in (_pinned('RETURN', 'END OF RETURN')! as List).cast<Map<String, Object?>>())
    '${r['percent']}': (r['net_cents']! as int, (r['gross_cents']! as int) - (r['net_cents']! as int)),
};

/// The invoice of the app that was paid at the till: it is an invoice in the return, and no sale of the till.
final _invoice = Invoice(
  id: 'F-1',
  workspaceId: 'ws-1',
  memberId: 'm-1',
  number: 'F-1',
  title: 'Desk',
  memberName: 'Ana',
  memberAddress: '',
  workspaceName: 'Tienda',
  workspaceAddress: '',
  issuerName: 'Olga',
  signature: 'x',
  currency: 'EUR',
  issuedAt: DateTime(2026, 3, 11, 9),
  lines: const [InvoiceLine(label: 'Desk', amountCents: 12100, vatPercent: 21)],
  vatTotals: const [InvoiceVatTotal(percent: 21, category: 'S', grossCents: 12100, netCents: 10000, vatCents: 2100)],
  totalCents: 12100,
  buyerParty: const InvoiceParty(name: 'Ana', company: 'Cliente SL', country: 'ES', vatId: 'ESB87654321'),
);

/// The files of a business in [country] whose till answers [sold]; without it nobody tells a till.
VatRegisterFiles _files(String country, {Future<TillIssued> Function(DateTime from, DateTime to)? sold}) => VatRegisterFiles(
  party: VatFilingParty(
    countryCode: country,
    name: 'Tienda',
    street: '',
    postalCode: '',
    city: '',
    vatId: country == 'ES' ? 'ESB12345678' : 'IT01234567890',
    legalId: '',
  ),
  invoices: () async => [_invoice],
  declarations: () async => const [],
  reference: ActiveTaxReference.current,
  till: sold == null ? null : (workspaceId: 'ws-1', read: sold, inUse: true),
);

final _start = DateTime(2026, 3), _end = DateTime(2026, 3, 31);

/// The rows of the libro under its two headers, each cell by the letter of its column.
Future<List<Map<String, String>>> _libro(VatRegisterFiles files) async {
  final file = (await files.esLibro(end: _end, activity: 'A038612'))!;
  final zip = ZipDecoder().decodeBytes(file.bytes);
  XmlDocument part(String name) => XmlDocument.parse(utf8.decode(zip.findFile(name)!.content as List<int>));
  final shared = zip.findFile('xl/sharedStrings.xml') == null
      ? const <String>[]
      : [for (final s in part('xl/sharedStrings.xml').findAllElements('si')) s.innerText];
  return [
    for (final row in part('xl/worksheets/sheet1.xml').findAllElements('row').skip(2))
      {
        for (final c in row.findElements('c'))
          c.getAttribute('r')!.replaceAll(RegExp(r'\d'), ''): c.getAttribute('t') == 's' ? shared[int.parse(c.innerText)] : c.innerText,
      },
  ];
}

/// Whether this machine has xmllint.
bool _hasXmllint() {
  try {
    return Process.runSync('xmllint', ['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// An amount in major units as cents.
int _cents(String? major) => (double.parse(major!) * 100).round();

/// The sums of [lines] at each rate, in the form of [_return].
Map<String, (int, int)> _byRate(Iterable<({String percent, int net, int tax})> lines) {
  final sums = <String, (int, int)>{};
  for (final l in lines) {
    final rate = double.parse(l.percent).toStringAsFixed(0);
    final (net, tax) = sums[rate] ?? (0, 0);
    sums[rate] = (net + l.net, tax + l.tax);
  }
  return sums;
}

/// The records of the SII message.
Future<List<XmlElement>> _sii(VatRegisterFiles files) async => XmlDocument.parse(
  utf8.decode((await files.esSii(start: _start, end: _end))!.bytes),
).findAllElements('siiLR:RegistroLRFacturasEmitidas').toList();

/// The text of the element [tag] of [record]; empty where it is missing.
String _text(XmlElement record, String tag) => record.findAllElements('sii:$tag').map((e) => e.innerText).join('+');

void main() {
  final spain = _files('ES', sold: (_, _) async => _march());

  test('the libro comes to the return at each rate, with the invoice paid at the till in it once', () async {
    final rows = await _libro(spain);
    expect(_byRate([for (final r in rows) (percent: r['W']!, net: _cents(r['V']), tax: _cents(r['X']))]), _return());
    expect(rows.where((r) => r['L'] == 'F-1'), hasLength(1));
  });

  test('the libro names the runs, the single sales and the correction, in the order of the days', () async {
    final entries = <String>[];
    for (final r in await _libro(spain)) {
      final entry = '${r['I']} ${r['F']} ${r['L']}${r['M'] == null ? '' : '..${r['M']}'}';
      if (entries.lastOrNull != entry) entries.add(entry);
    }
    expect(entries, [
      '10/03/2026 F4 A2026-0001..A2026-0002',
      '10/03/2026 F4 A2026-0004..A2026-0005',
      '11/03/2026 F2 A2026-0006',
      '11/03/2026 R5 A2026-0007',
      '11/03/2026 F2 A2026-0008',
      '11/03/2026 F4 B-0009..B-0010',
      '11/03/2026 F1 F-1',
      '31/03/2026 F2 B-0013',
    ]);
  });

  test('a receipt names no customer: the tax number stays empty and the name is the one of the design', () async {
    for (final r in await _libro(spain)) {
      if (r['L'] == 'F-1') continue;
      expect([for (final c in ['N', 'O', 'P']) r[c] ?? ''], ['', '', ''], reason: r['L']);
      expect(r['Q'], 'VENTAS A CONSUMIDOR FINAL');
    }
  });

  test('the SII message comes to the return at each rate', () async {
    final records = await _sii(spain);
    expect(
      _byRate([
        for (final r in records) ...[
          for (final d in r.findAllElements('sii:DetalleIVA'))
            (percent: _text(d, 'TipoImpositivo'), net: _cents(_text(d, 'BaseImponible')), tax: _cents(_text(d, 'CuotaRepercutida'))),
          for (final d in r.findAllElements('sii:DetalleExenta')) (percent: '0', net: _cents(_text(d, 'BaseImponible')), tax: 0),
        ],
      ]),
      _return(),
    );
    expect(records.where((r) => _text(r, 'NumSerieFacturaEmisor') == 'F-1'), hasLength(1));
  });

  test('the SII message names the last number of a run, and what a correction takes back, by differences', () async {
    final records = await _sii(spain);
    XmlElement of(String number) =>
        records.singleWhere((r) => r.findAllElements('sii:NumSerieFacturaEmisor').first.innerText == number);
    final run = of('A2026-0001');
    expect([_text(run, 'TipoFactura'), _text(run, 'NumSerieFacturaEmisorResumenFin')], ['F4', 'A2026-0002']);
    expect(_text(run, 'DescripcionOperacion'), 'VENTAS A CONSUMIDOR FINAL');
    expect(run.findAllElements('sii:Contraparte'), isEmpty);
    final single = of('A2026-0006');
    expect([_text(single, 'TipoFactura'), _text(single, 'NumSerieFacturaEmisorResumenFin')], ['F2', '']);
    final correction = of('A2026-0007');
    expect([_text(correction, 'TipoFactura'), _text(correction, 'TipoRectificativa')], ['R5', 'I']);
    expect(_text(correction, 'ImporteTotal'), '-4.03');
    final corrected = correction.findAllElements('sii:IDFacturaRectificada').single;
    expect([_text(corrected, 'NumSerieFacturaEmisor'), _text(corrected, 'FechaExpedicionFacturaEmisor')], ['A2026-0002', '10-03-2026']);
    expect(_text(correction, 'BaseImponible'), '-3.33');
    expect(_text(correction, 'CuotaRepercutida'), '-0.70');
  });

  test('the SII message with the till validates against the schema of the agency', () async {
    final folder = Directory.systemTemp.createTempSync('sii');
    addTearDown(() => folder.deleteSync(recursive: true));
    final message = File('${folder.path}/sii.xml')..writeAsBytesSync((await spain.esSii(start: _start, end: _end))!.bytes);
    final said = Process.runSync('xmllint', [
      '--nonet', '--noout', '--schema', 'test/fixtures/vat_filing/es_sii/SuministroLR.xsd', message.path, //
    ]);
    expect(said.exitCode, 0, reason: '${said.stderr}');
  }, skip: _hasXmllint() ? false : 'xmllint is not installed; the samples of vat_registers_es_it_test.dart are read in CI');

  test('the 347 of the year is the one without a till, and asks for none', () async {
    final files = _files('ES', sold: (_, _) => throw StateError('no answer'));
    final file = await files.es347(year: 2026, immediateSupply: false);
    expect(file?.bytes, (await _files('ES').es347(year: 2026, immediateSupply: false))?.bytes);
  });

  test('the libro asks for the till of the year so far, the message for the one of its period', () async {
    final asked = <(DateTime, DateTime)>[];
    final files = _files('ES', sold: (from, to) async {
      asked.add((from, to));
      return const TillIssued();
    });
    await files.esLibro(end: _end, activity: '');
    await files.esSii(start: _start, end: _end);
    expect(asked, [(DateTime(2026), _end), (_start, _end)]);
  });

  test('a till that cannot be read makes no file', () async {
    Future<TillIssued> refused(DateTime from, DateTime to) => throw StateError('no answer');
    await expectLater(_files('ES', sold: refused).esLibro(end: _end, activity: ''), throwsStateError);
    await expectLater(_files('ES', sold: refused).esSii(start: _start, end: _end), throwsStateError);
    await expectLater(_files('IT', sold: refused).itCorrispettivi(start: _start, end: _end), throwsStateError);
  });

  test('a till that sold nothing leaves the files of Spain as they are, to the byte', () async {
    final empty = _files('ES', sold: (_, _) async => const TillIssued()), none = _files('ES');
    expect((await empty.esLibro(end: _end, activity: ''))!.bytes, (await none.esLibro(end: _end, activity: ''))!.bytes);
    expect((await empty.esSii(start: _start, end: _end))!.bytes, (await none.esSii(start: _start, end: _end))!.bytes);
  });

  test('the takings of an Italian business come to what its return takes of the till', () async {
    final italy = _files('IT', sold: (_, _) async => _march());
    final file = (await italy.itCorrispettivi(start: _start, end: _end))!;
    expect(file.fileName, 'corrispettivi-2026-03-01.csv');
    final [header, ...rows] = utf8.decode(file.bytes).trimRight().split('\r\n');
    expect(header, 'data;primo_numero;ultimo_numero;imponibile;aliquota;imposta;natura;totale;valuta;numero_rettificato');
    final cells = [for (final r in rows) r.split(';')];
    final ofInvoice = _invoice.vatTotals.single;
    final (net, tax) = _return()['21']!;
    expect(_byRate([for (final c in cells) (percent: c[4], net: _cents(c[3]), tax: _cents(c[5]))]), {
      ..._return(),
      '21': (net - ofInvoice.netCents, tax - ofInvoice.vatCents),
    });
    expect(rows, contains('2026-03-10;"A2026-0001";"A2026-0002";13.33;21.00;2.80;;16.13;EUR;""'));
    expect(rows, contains('2026-03-11;"B-0009";"B-0010";7.00;0.00;0.00;N4;7.00;EUR;""'));
    expect(rows, contains('2026-03-11;"A2026-0007";"A2026-0007";-3.33;21.00;-0.70;;-4.03;EUR;"A2026-0002"'));
    expect(rows.join(), isNot(contains('F-1')));
  });

  test('the Italian register of issued invoices is the same to the byte, and asks for no till', () async {
    final sold = _files('IT', sold: (_, _) => throw StateError('no answer'));
    expect(
      (await sold.itRegistro(start: _start, end: _end))!.bytes,
      (await _files('IT').itRegistro(start: _start, end: _end))!.bytes,
    );
  });

  test('what the files leave out is known with its number and its sum, and is in none of them', () async {
    final march = _march();
    expect([for (final l in march.leftOut) (l.currency, l.sales, l.salesMinor)], [('CHF', 1, 605)]);
    expect([for (final u in march.unsplit) (u.number, u.totalMinor)], [('B-0012', 840)]);
    final numbers = {for (final r in await _libro(spain)) r['L']};
    expect(numbers.intersection({'B-0011', 'B-0012'}), isEmpty);
  });

  test("the Demo's receipts as issued come to its return at each rate, in runs without a gap", () {
    final fixture = DemoFixture.build();
    final money = fixture.space(DemoSpaceKey.home).money;
    DemoTills.on(fixture).join(DemoSpaceKey.home, money);
    final till = money.till()!;
    final issued = till.issued(DateTime(2000), DateTime(2100));
    final returned = _byRate([for (final t in till.taxPoints) (percent: '${t.percent}', net: t.grossCents - t.vatCents, tax: t.vatCents)]);
    expect(returned, isNotEmpty);
    expect(
      _byRate([
        for (final e in issued.inReturn)
          for (final r in e.rates) (percent: '${r.percent}', net: r.netCents, tax: r.grossCents - r.netCents),
      ]),
      returned,
    );
    int count(String number) => int.parse(number.replaceAll(RegExp(r'\D'), ''));
    for (final e in issued.entries) {
      expect(count(e.last) - count(e.number) + 1, e.receipts, reason: e.number);
      if (e.reverses.isNotEmpty) expect(e.reversedOn, isNotNull, reason: e.number);
    }
  });

  test('an amount the server does not name is no zero', () {
    final answer = _pinned('MONTH', 'END OF MONTH')! as Map<String, Object?>;
    final entry = (answer['entries']! as List).cast<Map<String, Object?>>().first;
    (entry['rates']! as List).cast<Map<String, Object?>>().first.remove('net_cents');
    expect(() => tillIssuedOf(answer), throwsA(isA<JsonShapeException>()));
  });
}
