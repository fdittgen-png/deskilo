// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370, #4934 -- the DSFinV-K export of a German shop's week, byte-identical to its goldens table by table, and the
// same bytes when exported again. The writer is chosen by each record's RECORDING date: 2.4 up to 31 December 2028
// (2027 and 2028 alike: the early, optional 3.0 is not taken), 3.0 after it; a period crossing the boundary gives one
// folder per version; an unknown version is refused. A TSE replaced in the week is listed with both serials and each
// transaction names its own. The export reconciles with the receipts and the TSE: a sale, a correction (the void of a
// sale) and its refund, the tax, a mixed payment, cash paid in and out, a payment of an invoice and the day closes.
// Regenerate the goldens only when the export is MEANT to change: `--dart-define=WRITE_GOLDEN=true`, and say so.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:deskilo/core/demo/data/demo_dsfinvk.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_export.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_period.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_rows.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_version.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_writer.dart';
import 'package:flutter_test/flutter_test.dart';

const _write = bool.fromEnvironment('WRITE_GOLDEN');

DsfinvkArchive _export(Map<String, Object?> json, {DsfinvkProviderExport? provider}) =>
    dsfinvkExport(DsfinvkPeriod.fromJson(json), software: '3.0.0', provider: provider);

Map<String, String> _files(DsfinvkArchive a) => {
  for (final f in ZipDecoder().decodeBytes(a.bytes).files)
    if (f.isFile && !f.name.startsWith('tse/')) f.name: utf8.decode(f.content as List<int>),
};

List<List<String>> _rows(String csv) => [for (final l in csv.split('\r\n').skip(1)) if (l.isNotEmpty) l.split(',')];

/// The column [name] of [csv], each row's cell.
List<String> _column(String csv, String name) {
  final header = csv.split('\r\n').first.split(',');
  return [for (final r in _rows(csv)) r[header.indexOf(name)]];
}

int _cents(String amount) => (num.parse(amount) * 100).round();

/// Every line of [folder]: its quantity times its price is what `lines_vat.csv` has for it, within half a cent.
void _expectLinesAddUp(Map<String, String> files, String folder) {
  final lines = files['$folder/lines.csv']!;
  final gross = _column(files['$folder/lines_vat.csv']!, 'POS_BRUTTO').map(num.parse).toList();
  final prices = _column(lines, 'STK_BR').map(num.parse).toList();
  for (final (i, quantity) in _column(lines, 'MENGE').map(num.parse).indexed) {
    expect(quantity * prices[i], closeTo(gross[i], 0.005), reason: '$folder, line ${i + 1}');
    expect(prices[i], greaterThanOrEqualTo(0), reason: '$folder, line ${i + 1}: the minus is in the quantity');
  }
}

void main() {
  setUpAll(() => WorkspaceTime.install('Europe/Berlin'));
  tearDownAll(WorkspaceTime.reset);

  test('the shop\'s week: every table byte-identical to its golden, and the same bytes when exported again', () {
    final a = _export(demoDsfinvkWeek());
    expect(a.versions, [DsfinvkVersion.v24]);
    final files = _files(a);
    for (final MapEntry(:key, :value) in files.entries) {
      final golden = File('test/features/money/goldens/dsfinvk_week/${key.replaceAll('/', '__')}');
      if (_write) golden..createSync(recursive: true)..writeAsStringSync(value);
      expect(value, golden.readAsStringSync(), reason: '$key changed: the export is not byte-identical to its golden');
    }
    final again = _export(demoDsfinvkWeek());
    expect(again.bytes, a.bytes, reason: 'a repeated export is the same bytes');
    expect(again.sha256, a.sha256);
  });

  test('the writer follows the RECORDING date: 2.4 in 2027 and 2028, 3.0 from 2029; an unknown version is refused', () {
    for (final (day, version) in [('2027-12-31', '2.4'), ('2028-01-01', '2.4'), ('2028-12-31', '2.4'), ('2029-01-01', '3.0')]) {
      expect(dsfinvkVersionFor(DateTime.utc(int.parse(day.substring(0, 4)), int.parse(day.substring(5, 7)), int.parse(day.substring(8)))).id,
          version, reason: day);
    }
    expect(DsfinvkVersion.of('9.9'), isNull, reason: 'no writer for an unknown version');
    expect(DsfinvkVersion.of('3.0'), DsfinvkVersion.v30);
    for (final v in DsfinvkVersion.values) {
      expect(v.provenance.schemaCheck, startsWith('NOT RUN'), reason: 'what was not checked is said: ${v.id}');
    }
  });

  test('a period crossing 31 December 2028 gives one folder per version, each record in its own', () {
    final a = _export(demoDsfinvkWeek(from: '2028-12-30', to: '2029-01-02', receipts: [
      demoDsfinvkReceipt((id: 'y1', kind: 'sale', number: 'K-10001', at: '2028-12-31T22:30:00Z'), [demoDsfinvkLine('Sekt', 1190, 19)], [('cash', 1190)]), // 23:30 in Berlin: 2028
      demoDsfinvkReceipt((id: 'y2', kind: 'sale', number: 'K-10002', at: '2028-12-31T23:30:00Z'), [demoDsfinvkLine('Sekt', 1190, 19)], [('cash', 1190)]), // 00:30 in Berlin: 2029
    ]));
    expect(a.versions, [DsfinvkVersion.v24, DsfinvkVersion.v30]);
    final files = _files(a);
    expect(_column(files['dsfinvk_2.4/transactions.csv']!, 'BON_ID'), contains('"y1"'));
    expect(_column(files['dsfinvk_3.0/transactions.csv']!, 'BON_ID'), ['"y2"']);
    expect(_column(files['dsfinvk_2.4/transactions.csv']!, 'BON_NR'), contains('10001'), reason: '2.4: a number');
    expect(_column(files['dsfinvk_3.0/transactions.csv']!, 'BON_NR'), ['"K-10002"'], reason: '3.0: text');
    expect(files['dsfinvk_3.0/lines.csv']!.split('\r\n').first, endsWith(',TA_NR'));
    expect(files.keys, contains('dsfinvk_2.4/allocation_groups.csv'));
    expect(files.keys, isNot(contains('dsfinvk_3.0/allocation_groups.csv')), reason: '3.0 has the billing unit in the receipt header');
    expect(files['dsfinvk_3.0/index.xml'], contains('<Comment>DSFinV-K 3.0</Comment>'));
  });

  test('the receipt and the day close after number 9999 are numbered 10000, as a number of 2.4 and as the text of 3.0', () {
    for (final (folder, day, receipts, closes) in [
      ('dsfinvk_2.4', '2028-12-04', ['9999', '10000'], ['10000']),
      ('dsfinvk_3.0', '2029-01-04', ['"K-9999"', '"K-10000"'], ['"10000"']),
    ]) {
      final files = _files(_export({
        ...demoDsfinvkWeek(from: day, to: day, receipts: [
          for (final (n, number) in ['K-9999', 'K-10000'].indexed)
            demoDsfinvkReceipt((id: 'n$n', kind: 'sale', number: number, at: '${day}T1$n:00:00Z'), [demoDsfinvkLine('Sekt', 1190, 19)], [('cash', 1190)]),
        ]),
        'cash_entries': const <Object?>[],
        'refunds': const <Object?>[],
        'day_closes': [
          {'number': 'T-10000', 'business_date': day, 'closed_at': '${day}T19:00:00Z'},
        ],
      }));
      expect(_column(files['$folder/transactions.csv']!, 'BON_NR'), receipts, reason: folder);
      expect(_column(files['$folder/cashpointclosing.csv']!, 'Z_NR'), closes, reason: folder);
    }
  });

  test('each site closes its own day: every record under the close it was counted in, one of a site not closed yet under none', () {
    const day = '2026-12-01';
    Map<String, Object?> close(String number, String site) =>
        {'number': number, 'business_date': day, 'closed_at': '${day}T19:00:00Z', 'site_key': site};
    Map<String, Object?> at(String site, String counted, Map<String, Object?> record) =>
        {...record, 'till_id': 'till-$site', 'site_id': site, 'day_close': counted};
    Map<String, Object?> sale(String id) =>
        demoDsfinvkReceipt((id: id, kind: 'sale', number: 'K-$id', at: '${day}T09:00:00Z'), [demoDsfinvkLine('Sekt', 1190, 19)], [('cash', 1190)]);
    final refund = {'id': 'f1', 'receipt': 'K-4', 'kind': 'card', 'amount_minor': 1190, 'at': '${day}T11:00:00Z'};
    final records = {
      'receipts': [
        at('leipzig', 'T-0001', sale('1')),
        at('dresden', 'T-0002', sale('2')),
        at('dresden', 'T-0002', demoDsfinvkReceipt((id: '3', kind: 'payment', number: 'K-3', at: '${day}T10:00:00Z'), [], [('cash', 3000)], invoice: 'R-1')),
        // a correction has no till session: the server names the site and the close of the receipt it corrects
        {...at('leipzig', 'T-0001', demoDsfinvkReceipt((id: '4', kind: 'correction', number: 'K-4', at: '${day}T10:30:00Z'), [demoDsfinvkLine('Sekt', 1190, 19)], [], corrects: 'K-1')), 'till_id': null},
      ],
      'refunds': [{...at('leipzig', 'T-0001', refund), 'till_id': null}],
      'cash_entries': [at('dresden', 'T-0002', {'id': 'c1', 'kind': 'paid_in', 'amount_minor': 500, 'reason': 'Wechselgeld', 'at': '${day}T08:00:00Z'})],
    };
    Map<String, String> filed(List<Map<String, Object?>> closes, [Map<String, Object?> with_ = const {}]) => {
      for (final b in dsfinvkBons(DsfinvkPeriod.fromJson({...demoDsfinvkWeek(from: day, to: day), ...records, ...with_, 'day_closes': closes}), WorkspaceTime.wall))
        b.id: b.closeNo,
    };
    const ofLeipzig = ['1', '4', 'f1'];
    const ofDresden = ['2', '3', 'c1'];
    Map<String, String> each(String leipzig, String dresden) =>
        {for (final id in ofLeipzig) id: leipzig, for (final id in ofDresden) id: dresden};

    expect(filed([close('T-0001', 'leipzig'), close('T-0002', 'dresden')]), each('1', '2'));
    final files = _files(_export({...demoDsfinvkWeek(from: day, to: day), ...records, 'day_closes': [close('T-0001', 'leipzig'), close('T-0002', 'dresden')]}));
    for (final table in ['transactions', 'lines', 'datapayment']) {
      final csv = files['dsfinvk_2.4/$table.csv']!;
      expect(Map.fromIterables(_column(csv, 'BON_ID'), _column(csv, 'Z_NR')),
          {for (final MapEntry(:key, :value) in each('1', '2').entries) if (table != 'datapayment' || key != '4') '"$key"': value}, reason: table);
    }
    final totals = files['dsfinvk_2.4/payment.csv']!;
    final cash = [for (final (i, type) in _column(totals, 'ZAHLART_TYP').indexed) if (type == '"Bar"') (_column(totals, 'Z_NR')[i], _cents(_column(totals, 'Z_ZAHLART_BETRAG')[i]))];
    expect(cash, unorderedEquals([('1', 1190), ('2', 1190 + 3000 + 500)]));

    expect(filed([close('T-0001', 'leipzig')]), each('1', '0'), reason: 'Dresden is not closed yet');
    expect(filed([close('T-0001', '')]), each('1', '1'), reason: 'one close for the whole business');
    expect(filed([close('T-0001', 'leipzig'), close('T-0002', '')]), each('1', '2'), reason: 'Leipzig by itself, then the rest');
    expect(filed([close('T-0001', 'leipzig'), close('T-0002', 'berlin')]), each('1', '2'),
        reason: 'the till has moved to another site since: it stays under the close it was counted in');
    expect(filed([close('T-0005', 'leipzig'), close('T-0006', 'dresden')]), each('5', '6'),
        reason: 'counted in the close of another day: the close of its site on the day it was recorded');
    final silent = {
      for (final MapEntry(:key, :value) in records.entries)
        key: [for (final r in value) {...r as Map<String, Object?>}..remove('site_id')..remove('day_close')],
    };
    expect(filed([close('T-0001', 'leipzig'), close('T-0002', 'dresden')], silent), each('2', '2'),
        reason: 'a server that does not say it: the last close of the day, as before');
  });

  test('a TSE replaced in the week: both serials listed, each transaction naming its own', () {
    final files = _files(_export(demoDsfinvkWeek()));
    final tse = files['dsfinvk_2.4/tse.csv']!;
    expect(_column(tse, 'TSE_SERIAL').toSet(), {'"tss-a"', '"tss-b"'});
    final tx = files['dsfinvk_2.4/transactions_tse.csv']!;
    final ids = Map.fromIterables(_column(tx, 'BON_ID'), _column(tx, 'TSE_ID'));
    expect([ids['"r1"'], ids['"r4"'], ids['"c2"']], ['1', '2', '2']);
    expect(_column(tx, 'TSE_TA_FEHLER'), contains('"unreachable"'), reason: 'the outage is carried as the TSE failed');
  });

  test('the export reconciles with the receipts and the TSE: sale, correction, refund, tax, mixed payment, cash, close', () {
    final period = DsfinvkPeriod.fromJson(demoDsfinvkWeek());
    final files = _files(_export(demoDsfinvkWeek()));
    final bons = dsfinvkBons(period, WorkspaceTime.wall);
    // turnover: the receipts' totals, a correction negative; the payment of an invoice is no turnover
    final cases = files['dsfinvk_2.4/businesscases.csv']!;
    final types = _column(cases, 'GV_TYP');
    final gross = _column(cases, 'Z_UMS_BRUTTO').map(_cents).toList();
    int sumOf(String type) => [for (var i = 0; i < types.length; i++) if (types[i] == '"$type"') gross[i]].fold(0, (s, x) => s + x);
    expect(sumOf('Umsatz'), 538 + 1190 + 119 - 1190, reason: 'sales less the correction');
    expect(sumOf('Forderungsaufloesung'), 3000);
    expect(sumOf('Einzahlung'), 5000);
    expect(sumOf('Auszahlung'), -1200 - 190, reason: 'cash paid out and the refund');
    // tax: the lines' tax by key equals the frozen tax
    final tax = _column(files['dsfinvk_2.4/lines_vat.csv']!, 'POS_UST').map(_cents).fold(0, (s, x) => s + x);
    expect(tax, period.receipts.fold(0, (s, r) => s + (r.kind == 'correction' ? -r.taxMinor : r.taxMinor)));
    // the mixed payment: cash and card on one receipt
    final pay = files['dsfinvk_2.4/datapayment.csv']!;
    final r2 = [for (final (i, id) in _column(pay, 'BON_ID').indexed) if (id == '"r2"') _column(pay, 'ZAHLART_TYP')[i]];
    expect(r2, ['"Bar"', '"Unbar"']);
    // the cash: what the closes say is the drawer's movement
    final cash = _column(files['dsfinvk_2.4/payment.csv']!, 'Z_ZAHLART_BETRAG');
    final cashTypes = _column(files['dsfinvk_2.4/payment.csv']!, 'ZAHLART_TYP');
    final bar = [for (var i = 0; i < cash.length; i++) if (cashTypes[i] == '"Bar"') _cents(cash[i])].fold(0, (s, x) => s + x);
    expect(bar, 538 + 190 + 3000 + 119 + 5000 - 1200 - 190);
    // each close: the records of its day, by number; a day without a close is counted apart
    expect(_column(files['dsfinvk_2.4/cashpointclosing.csv']!, 'Z_NR').toSet(), {'1', '2', '4', '5'});
    expect(bons.where((b) => b.closeAt == null), isEmpty);
    // the TSE: each transaction's number and process data as the TSE signed them
    final tx = files['dsfinvk_2.4/transactions_tse.csv']!;
    expect(_column(tx, 'TSE_TA_VORGANGSART').toSet(), {'"Kassenbeleg-V1"', '""'});
    expect(_column(tx, 'TSE_VORGANGSDATEN'), contains('"Beleg^0.00_0.00_0.00_0.00_30.00^30.00:Bar"'));
  });

  test('a line says how many were sold and the price of one, with its discount; a return has the minus in the quantity', () {
    for (final (year, folder) in [('2026', 'dsfinvk_2.4'), ('2029', 'dsfinvk_3.0')]) {
      final ham = demoDsfinvkLine('Schinken', 249, 7, quantity: '0.125', unit: 'kg');
      final files = _files(_export(demoDsfinvkWeek(from: '$year-12-01', to: '$year-12-07', receipts: [
        demoDsfinvkReceipt((id: 's1', kind: 'sale', number: 'K-00021', at: '$year-12-01T09:00:00Z'), [
          demoDsfinvkLine('Brot', 238, 7),
          demoDsfinvkLine('Kaffee', 750, 19, quantity: '3'),
          ham,
          demoDsfinvkLine('Tasse mit 10 % Rabatt', 1800, 19, quantity: '2'), // 2 x 10.00 less 10 %
          demoDsfinvkLine('Pfand zurück', -25, 19),
          demoDsfinvkLine('Probe', 0, 19),
        ], [('cash', 3012)]),
        demoDsfinvkReceipt((id: 's2', kind: 'correction', number: 'K-00022', at: '$year-12-01T09:30:00Z'),
            [ham, demoDsfinvkLine('Probe', 0, 19)], [], corrects: 'K-00021'),
      ])));
      final lines = files['$folder/lines.csv']!;
      final ids = _column(lines, 'BON_ID');
      List<(String, String)> sold(String id) => [
        for (final (i, quantity) in _column(lines, 'MENGE').indexed)
          if (ids[i] == '"$id"') (quantity, _column(lines, 'STK_BR')[i]),
      ];
      expect(sold('s1'), [('1.000', '2.38000'), ('3.000', '2.50000'), ('0.125', '19.92000'), ('2.000', '9.00000'),
        ('-1.000', '0.25000'), ('1.000', '0.00000')], reason: folder);
      expect(sold('s2'), [('-0.125', '19.92000'), ('-1.000', '0.00000')], reason: '$folder: given back at the price it was sold');
      expect(_column(lines, 'FAKTOR').toSet(), {'1.000'});
      final index = files['$folder/index.xml']!;
      for (final (column, decimals) in [('MENGE', 3), ('FAKTOR', 3), ('STK_BR', 5)]) {
        expect(index, contains('<Name>$column</Name><Numeric><Accuracy>$decimals</Accuracy></Numeric>'));
      }
      _expectLinesAddUp(files, folder);
    }
  });

  test('quantity times price is the amount of the line within half a cent, for every line of the week', () {
    final files = _files(_export(demoDsfinvkWeek()));
    _expectLinesAddUp(files, 'dsfinvk_2.4');
    expect(_column(files['dsfinvk_2.4/lines.csv']!, 'STK_BR'), contains('0.39667'), reason: '3 for 1.19: the price does not divide evenly');
  });

  test('a payment of an invoice given back: negative once, citing the payment; the two add up to zero', () {
    final files = _files(_export(demoDsfinvkWeek(from: '2026-12-08', to: '2026-12-09', receipts: [
      demoDsfinvkReceipt((id: 'p1', kind: 'payment', number: 'K-00011', at: '2026-12-08T10:00:00Z'), [], [('cash', 1000), ('card', 2000)], invoice: 'R-2026-0009'),
      demoDsfinvkReceipt((id: 'p2', kind: 'payment', number: 'K-00012', at: '2026-12-08T11:00:00Z'), [], [('cash', 1000), ('card', 2000)], corrects: 'K-00011'),
    ])));
    List<String> of(String table, String column, String id) {
      final csv = files['dsfinvk_2.4/$table.csv']!;
      final ids = _column(csv, 'BON_ID');
      return [for (final (i, v) in _column(csv, column).indexed) if (ids[i] == '"$id"') v];
    }
    expect(of('transactions', 'UMS_BRUTTO', 'p1').map(_cents), [3000]);
    expect(of('transactions', 'UMS_BRUTTO', 'p2').map(_cents), [-3000]);
    expect(of('datapayment', 'BASISWAEH_BETRAG', 'p2').map(_cents), [-1000, -2000]);
    expect(of('references', 'REF_TYP', 'p2'), ['"Transaktion"']);
    expect(of('references', 'REF_BON_ID', 'p2').single + of('references', 'REF_NAME', 'p2').single, contains('K-00011'));
  });

  test('the provider\'s TSE export is attached unchanged, and the provenance says what was not checked', () {
    final tar = List<int>.generate(300, (i) => i % 256);
    final a = _export(demoDsfinvkWeek(), provider: (name: r'C:\exports\tss-a export.tar', bytes: tar));
    final zip = ZipDecoder().decodeBytes(a.bytes);
    expect(zip.files.firstWhere((f) => f.name == 'tse/tss-a_export.tar').content, tar);
    final provenance = utf8.decode(zip.files.firstWhere((f) => f.name == 'provenance.txt').content as List<int>);
    expect(provenance, contains('schema check: NOT RUN'));
    expect(provenance, contains('attached unchanged'));
    expect(_export(demoDsfinvkWeek(), provider: (name: 'x.tar', bytes: tar)).sha256, isNot(_export(demoDsfinvkWeek()).sha256));
  });

  test('amounts and times are written as the description says', () {
    expect([dsfinvkNumber(-1190, 2), dsfinvkNumber(5, 2), dsfinvkNumber(300000, 2)], ['-11.90', '0.05', '3000.00']);
    expect([dsfinvkNumber(-125, 3), dsfinvkNumber(1, 5), dsfinvkNumber(1992000, 5)], ['-0.125', '0.00001', '19.92000']);
    expect(dsfinvkDateTime(DateTime(2029, 1, 1, 0, 30, 5)), '2029-01-01T00:30:05');
  });
}
