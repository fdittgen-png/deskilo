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
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_export.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_period.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_rows.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_version.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_writer.dart';
import 'package:flutter_test/flutter_test.dart';

const _write = bool.fromEnvironment('WRITE_GOLDEN');

/// A signed TSE block, as the finalize freezes it.
Map<String, Object?> _tse(int n, String at, String serial, String process) => {
  'state': 'signed',
  'number': n,
  'time_start': at,
  'time_end': at,
  'signature': 'c2lnbmF0dXJl$n',
  'signature_counter': 1000 + n,
  'tss_serial_number': serial,
  'client_serial_number': 'kasse-1',
  'qr_code_data': 'V0;kasse-1;Kassenbeleg-V1;$process;$n;${1000 + n};$at;$at;ecdsa-plain-SHA256;unixTime;c2ln;cHVi',
};

Map<String, Object?> _line(String label, int gross, int vat) {
  final net = (gross * 100 / (100 + vat)).round();
  return {
    'label': label,
    'vat_percent': vat,
    'commercial': {
      'quantity': '1',
      'unit': {'label': 'Stück'},
      'amounts': {'gross_minor': '$gross', 'net_minor': '$net', 'tax_minor': '${gross - net}'},
    },
  };
}

Map<String, Object?> _receipt(String id, String kind, String number, String at, List<Map<String, Object?>> lines, List<(String, int)> tenders,
    {Map<String, Object?>? tse, String corrects = '', String invoice = ''}) {
  int amount(Map<String, Object?> l, String key) => int.parse('${((l['commercial']! as Map)['amounts']! as Map)[key]}');
  final total = lines.isEmpty ? tenders.fold(0, (s, t) => s + t.$2) : lines.fold(0, (s, l) => s + amount(l, 'gross_minor'));
  final tax = lines.fold(0, (s, l) => s + amount(l, 'tax_minor'));
  return {
    'id': id,
    'kind': kind,
    'number': number,
    'finalized_at': at,
    'till_id': 'till-1',
    'currency': 'EUR',
    'total_minor': total,
    'tax_minor': tax,
    'corrects': corrects.isEmpty ? null : corrects,
    'frozen': {'lines': lines, 'tse': ?tse, if (invoice.isNotEmpty) 'settles': {'invoice_number': invoice}},
    'tenders': [for (final (k, a) in tenders) {'kind': k, 'amount_minor': a}],
  };
}

/// The shop's week: 1 to 7 December 2026, Leipzig; the TSE is replaced on the 4th.
Map<String, Object?> shopWeek({String from = '2026-12-01', String to = '2026-12-07', List<Map<String, Object?>>? receipts}) => {
  'period': {'from': from, 'to': to, 'time_zone': 'Europe/Berlin'},
  'business': {'name': 'Bäckerei Sonnenschein', 'country': 'DE', 'currency': 'EUR', 'street': 'Hauptstraße 1', 'postal_code': '04109',
    'city': 'Leipzig', 'vat_id': 'DE123456789'},
  'tills': [{'id': 'till-1', 'name': 'Kasse 1', 'active': true}],
  'receipts': receipts ?? [
    _receipt('r1', 'sale', 'K-00001', '2026-12-01T08:10:00Z', [_line('Brot', 238, 7), _line('Kaffee', 300, 19)], [('cash', 538)],
        tse: _tse(1, '2026-12-01T08:10:00Z', 'tss-a', 'Beleg^5.38')),
    _receipt('r2', 'sale', 'K-00002', '2026-12-02T09:00:00Z', [_line('Torte', 1190, 7)], [('cash', 190), ('card', 1000)],
        tse: _tse(2, '2026-12-02T09:00:00Z', 'tss-a', 'Beleg^11.90')),
    _receipt('r3', 'correction', 'K-00003', '2026-12-02T09:05:00Z', [_line('Torte', 1190, 7)], [],
        tse: _tse(3, '2026-12-02T09:05:00Z', 'tss-a', 'Beleg^-11.90'), corrects: 'K-00002'),
    _receipt('r4', 'payment', 'K-00004', '2026-12-04T10:00:00Z', [], [('cash', 3000)],
        tse: _tse(1, '2026-12-04T10:00:00Z', 'tss-b', 'Beleg^0.00_0.00_0.00_0.00_30.00^30.00:Bar'), invoice: 'R-2026-0007'),
    _receipt('r5', 'sale', 'K-00005', '2026-12-05T11:00:00Z', [_line('Brötchen', 119, 7)], [('cash', 119)],
        tse: {'state': 'failed', 'failure': 'unreachable', 'tss_serial_number': ''}),
  ],
  'cash_entries': [
    {'id': 'c1', 'kind': 'paid_in', 'amount_minor': 5000, 'reason': 'Wechselgeld', 'at': '2026-12-01T07:00:00Z', 'till_id': 'till-1',
     'tse': _tse(9, '2026-12-01T07:00:00Z', 'tss-a', 'AVTransfer^50.00:Bar')},
    {'id': 'c2', 'kind': 'paid_out', 'amount_minor': 1200, 'reason': 'Milch', 'at': '2026-12-04T12:00:00Z', 'till_id': 'till-1',
     'tse': _tse(2, '2026-12-04T12:00:00Z', 'tss-b', 'AVTransfer^-12.00:Bar')},
  ],
  'refunds': [
    {'id': 'f1', 'receipt': 'K-00003', 'kind': 'cash', 'amount_minor': 190, 'at': '2026-12-02T09:06:00Z', 'till_id': 'till-1',
     'tse': _tse(4, '2026-12-02T09:06:00Z', 'tss-a', 'AVTransfer^-1.90:Bar')},
  ],
  'day_closes': [
    for (final d in ['01', '02', '04', '05']) {'number': 'T-00$d', 'business_date': '2026-12-$d', 'closed_at': '2026-12-${d}T19:00:00Z'},
  ],
  'tse': {
    'units': [
      {'serial': 'tss-a', 'algorithm': 'ecdsa-plain-SHA256', 'public_key': 'cHViLWE=', 'first_use': '2026-11-01T08:00:00Z',
       'last_use': '2026-12-02T09:06:00Z', 'replaced_at': '2026-12-04T10:00:00Z'},
      {'serial': 'tss-b', 'algorithm': 'ecdsa-plain-SHA256', 'public_key': 'cHViLWI=', 'first_use': '2026-12-04T10:00:00Z',
       'last_use': '2026-12-04T12:00:00Z', 'replaced_at': null},
    ],
    'clients': [{'serial': 'tss-a', 'client': 'kasse-1', 'till_id': 'till-1'}, {'serial': 'tss-b', 'client': 'kasse-1', 'till_id': 'till-1'}],
  },
};

DsfinvkArchive _export(Map<String, Object?> json, {DsfinvkProviderExport? provider}) =>
    dsfinvkExport(DsfinvkPeriod.fromJson(json), wall: WorkspaceTime.wall, software: '3.0.0', provider: provider);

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

void main() {
  setUpAll(() => WorkspaceTime.install('Europe/Berlin'));
  tearDownAll(WorkspaceTime.reset);

  test('the shop\'s week: every table byte-identical to its golden, and the same bytes when exported again', () {
    final a = _export(shopWeek());
    expect(a.versions, [DsfinvkVersion.v24]);
    final files = _files(a);
    for (final MapEntry(:key, :value) in files.entries) {
      final golden = File('test/features/money/goldens/dsfinvk_week/${key.replaceAll('/', '__')}');
      if (_write) golden..createSync(recursive: true)..writeAsStringSync(value);
      expect(value, golden.readAsStringSync(), reason: '$key changed: the export is not byte-identical to its golden');
    }
    final again = _export(shopWeek());
    expect(again.bytes, a.bytes, reason: 'a repeated export is the same bytes');
    expect(again.sha256, a.sha256);
  });

  test('the writer follows the RECORDING date: 2.4 in 2027 and 2028, 3.0 from 2029; an unknown version is refused', () {
    for (final (day, version) in [('2027-12-31', '2.4'), ('2028-01-01', '2.4'), ('2028-12-31', '2.4'), ('2029-01-01', '3.0')]) {
      expect(dsfinvkVersionFor(DateTime.utc(int.parse(day.substring(0, 4)), int.parse(day.substring(5, 7)), int.parse(day.substring(8)))).id,
          version, reason: day);
    }
    expect(() => DsfinvkVersion.parse('9.9'), throwsA(isA<DsfinvkVersionUnknown>()));
    expect(DsfinvkVersion.parse('3.0'), DsfinvkVersion.v30);
    for (final v in DsfinvkVersion.values) {
      expect(v.provenance.schemaCheck, startsWith('NOT RUN'), reason: 'what was not checked is said: ${v.id}');
    }
  });

  test('a period crossing 31 December 2028 gives one folder per version, each record in its own', () {
    final a = _export(shopWeek(from: '2028-12-30', to: '2029-01-02', receipts: [
      _receipt('y1', 'sale', 'K-10001', '2028-12-31T22:30:00Z', [_line('Sekt', 1190, 19)], [('cash', 1190)]), // 23:30 in Berlin: 2028
      _receipt('y2', 'sale', 'K-10002', '2028-12-31T23:30:00Z', [_line('Sekt', 1190, 19)], [('cash', 1190)]), // 00:30 in Berlin: 2029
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

  test('a TSE replaced in the week: both serials listed, each transaction naming its own', () {
    final files = _files(_export(shopWeek()));
    final tse = files['dsfinvk_2.4/tse.csv']!;
    expect(_column(tse, 'TSE_SERIAL').toSet(), {'"tss-a"', '"tss-b"'});
    final tx = files['dsfinvk_2.4/transactions_tse.csv']!;
    final ids = Map.fromIterables(_column(tx, 'BON_ID'), _column(tx, 'TSE_ID'));
    expect([ids['"r1"'], ids['"r4"'], ids['"c2"']], ['1', '2', '2']);
    expect(_column(tx, 'TSE_TA_FEHLER'), contains('"unreachable"'), reason: 'the outage is carried as the TSE failed');
  });

  test('the export reconciles with the receipts and the TSE: sale, correction, refund, tax, mixed payment, cash, close', () {
    final period = DsfinvkPeriod.fromJson(shopWeek());
    final files = _files(_export(shopWeek()));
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

  test('the provider\'s TSE export is attached unchanged, and the provenance says what was not checked', () {
    final tar = List<int>.generate(300, (i) => i % 256);
    final a = _export(shopWeek(), provider: (name: r'C:\exports\tss-a export.tar', bytes: tar));
    final zip = ZipDecoder().decodeBytes(a.bytes);
    expect(zip.files.firstWhere((f) => f.name == 'tse/tss-a_export.tar').content, tar);
    final provenance = utf8.decode(zip.files.firstWhere((f) => f.name == 'provenance.txt').content as List<int>);
    expect(provenance, contains('schema check: NOT RUN'));
    expect(provenance, contains('attached unchanged'));
    expect(_export(shopWeek(), provider: (name: 'x.tar', bytes: tar)).sha256, isNot(_export(shopWeek()).sha256));
  });

  test('amounts and times are written as the description says', () {
    expect([dsfinvkAmount(-1190), dsfinvkAmount(5), dsfinvkAmount(300000)], ['-11.90', '0.05', '3000.00']);
    expect(dsfinvkDateTime(DateTime(2029, 1, 1, 0, 30, 5)), '2029-01-01T00:30:05');
  });
}
