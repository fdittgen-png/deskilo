// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370 -- the Demo's German shop week for the DSFinV-K export, as the server reads it: 1 to 7 December 2026 in
// Leipzig, a sale, cake by weight with a mixed payment, the correction of a sale and its cash refund, a payment of an
// invoice, three rolls sold during a TSE outage, cash paid in and out, four day closes, and the TSE replaced on the 4th.
// Its export is the byte-identical golden of test/features/money/dsfinvk_export_test.dart. Plain data: the Demo's port
// (demo_tse_connection.dart) reads it.
import 'package:meta/meta.dart' show visibleForTesting;

import '../seed/demo_practice_seed.dart' show demoPracticeCountry;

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
  'qr_code_data': [
    'V0', 'kasse-1', 'Kassenbeleg-V1', process, '$n', '${1000 + n}', at, at, 'ecdsa-plain-SHA256', 'unixTime',
    'c2ln', 'cHVi',
  ].join(';'),
};

/// A frozen line of [gross] at [vat] percent, its net and tax derived; [quantity] of [unit] were sold for it.
@visibleForTesting
Map<String, Object?> demoDsfinvkLine(String label, int gross, int vat, {String quantity = '1', String unit = 'Stück'}) {
  final net = (gross * 100 / (100 + vat)).round();
  return {
    'label': label,
    'vat_percent': vat,
    'commercial': {
      'quantity': quantity,
      'unit': {'label': unit},
      'amounts': {'gross_minor': '$gross', 'net_minor': '$net', 'tax_minor': '${gross - net}'},
    },
  };
}

/// The head of a receipt of the period.
typedef DemoDsfinvkHead = ({String id, String kind, String number, String at});

int _amount(Map<String, Object?> l, String key) =>
    int.parse('${((l['commercial']! as Map)['amounts']! as Map)[key]}');

/// A finalized receipt of the period, with its tenders as (kind, amount).
@visibleForTesting
Map<String, Object?> demoDsfinvkReceipt(
  DemoDsfinvkHead head,
  List<Map<String, Object?>> lines,
  List<(String, int)> tenders, {
  Map<String, Object?>? tse,
  String corrects = '',
  String invoice = '',
}) {
  final total = lines.isEmpty
      ? tenders.fold<int>(0, (s, t) => s + t.$2)
      : lines.fold<int>(0, (s, l) => s + _amount(l, 'gross_minor'));
  return {
    'id': head.id,
    'kind': head.kind,
    'number': head.number,
    'finalized_at': head.at,
    'till_id': 'till-1',
    'currency': 'EUR',
    'total_minor': total,
    'tax_minor': lines.fold<int>(0, (s, l) => s + _amount(l, 'tax_minor')),
    'corrects': corrects.isEmpty ? null : corrects,
    'frozen': {'lines': lines, 'tse': ?tse, if (invoice.isNotEmpty) 'settles': {'invoice_number': invoice}},
    'tenders': [for (final (k, a) in tenders) {'kind': k, 'amount_minor': a}],
  };
}

List<Map<String, Object?>> _receipts() => [
  demoDsfinvkReceipt(
    (id: 'r1', kind: 'sale', number: 'K-00001', at: '2026-12-01T08:10:00Z'),
    [demoDsfinvkLine('Brot', 238, 7), demoDsfinvkLine('Kaffee', 300, 19)],
    [('cash', 538)],
    tse: _tse(1, '2026-12-01T08:10:00Z', 'tss-a', 'Beleg^5.38'),
  ),
  demoDsfinvkReceipt(
    (id: 'r2', kind: 'sale', number: 'K-00002', at: '2026-12-02T09:00:00Z'),
    [demoDsfinvkLine('Torte', 1190, 7, quantity: '0.625', unit: 'kg')],
    [('cash', 190), ('card', 1000)],
    tse: _tse(2, '2026-12-02T09:00:00Z', 'tss-a', 'Beleg^11.90'),
  ),
  demoDsfinvkReceipt(
    (id: 'r3', kind: 'correction', number: 'K-00003', at: '2026-12-02T09:05:00Z'),
    [demoDsfinvkLine('Torte', 1190, 7, quantity: '0.625', unit: 'kg')],
    [],
    tse: _tse(3, '2026-12-02T09:05:00Z', 'tss-a', 'Beleg^-11.90'),
    corrects: 'K-00002',
  ),
  demoDsfinvkReceipt(
    (id: 'r4', kind: 'payment', number: 'K-00004', at: '2026-12-04T10:00:00Z'),
    [],
    [('cash', 3000)],
    tse: _tse(1, '2026-12-04T10:00:00Z', 'tss-b', 'Beleg^0.00_0.00_0.00_0.00_30.00^30.00:Bar'),
    invoice: 'R-2026-0007',
  ),
  demoDsfinvkReceipt(
    (id: 'r5', kind: 'sale', number: 'K-00005', at: '2026-12-05T11:00:00Z'),
    [demoDsfinvkLine('Brötchen', 119, 7, quantity: '3')],
    [('cash', 119)],
    tse: {'state': 'failed', 'failure': 'unreachable', 'tss_serial_number': ''},
  ),
];

Map<String, Object?> _cash(String id, String kind, int amount, String reason, String at, Map<String, Object?> tse) =>
    {'id': id, 'kind': kind, 'amount_minor': amount, 'reason': reason, 'at': at, 'till_id': 'till-1', 'tse': tse};

Map<String, Object?> _unit(String serial, String key, String first, String last, String? replaced) => {
  'serial': serial,
  'algorithm': 'ecdsa-plain-SHA256',
  'public_key': key,
  'first_use': first,
  'last_use': last,
  'replaced_at': replaced,
};

/// The TSEs of the week: tss-a until the 4th, then tss-b.
Map<String, Object?> _tseUnits() => {
  'units': [
    _unit('tss-a', 'cHViLWE=', '2026-11-01T08:00:00Z', '2026-12-02T09:06:00Z', '2026-12-04T10:00:00Z'),
    _unit('tss-b', 'cHViLWI=', '2026-12-04T10:00:00Z', '2026-12-04T12:00:00Z', null),
  ],
  'clients': [
    {'serial': 'tss-a', 'client': 'kasse-1', 'till_id': 'till-1'},
    {'serial': 'tss-b', 'client': 'kasse-1', 'till_id': 'till-1'},
  ],
};

/// The shop's week: 1 to 7 December 2026, Leipzig (other days and receipts for a test of the version boundary).
Map<String, Object?> demoDsfinvkWeek({
  String from = '2026-12-01',
  String to = '2026-12-07',
  List<Map<String, Object?>>? receipts,
}) => {
  'period': {'from': from, 'to': to, 'time_zone': 'Europe/Berlin'},
  'business': {
    'name': 'Bäckerei Sonnenschein',
    'country': demoPracticeCountry,
    'currency': 'EUR',
    'street': 'Hauptstraße 1',
    'postal_code': '04109',
    'city': 'Leipzig',
    'vat_id': '${demoPracticeCountry}123456789',
  },
  'tills': [
    {'id': 'till-1', 'name': 'Kasse 1', 'active': true},
  ],
  'receipts': receipts ?? _receipts(),
  'cash_entries': [
    _cash('c1', 'paid_in', 5000, 'Wechselgeld', '2026-12-01T07:00:00Z',
        _tse(9, '2026-12-01T07:00:00Z', 'tss-a', 'AVTransfer^50.00:Bar')),
    _cash('c2', 'paid_out', 1200, 'Milch', '2026-12-04T12:00:00Z',
        _tse(2, '2026-12-04T12:00:00Z', 'tss-b', 'AVTransfer^-12.00:Bar')),
  ],
  'refunds': [
    {
      'id': 'f1',
      'receipt': 'K-00003',
      'kind': 'cash',
      'amount_minor': 190,
      'at': '2026-12-02T09:06:00Z',
      'till_id': 'till-1',
      'tse': _tse(4, '2026-12-02T09:06:00Z', 'tss-a', 'AVTransfer^-1.90:Bar'),
    },
  ],
  'day_closes': [
    for (final d in ['01', '02', '04', '05'])
      {'number': 'T-00$d', 'business_date': '2026-12-$d', 'closed_at': '2026-12-${d}T19:00:00Z'},
  ],
  'tse': _tseUnits(),
};

/// The registration facts of the shop, as the server reads them.
Map<String, Object?> demoTseRegistration() => {
  'business': {'name': 'Bäckerei Sonnenschein'},
  'tills': [
    {'id': 'till-1', 'name': 'Kasse 1', 'created_at': '2026-11-01T08:00:00Z', 'ended_at': null},
  ],
  'tse': {
    ..._tseUnits(),
    'provider': {'provider': 'fiskaly_sign_de_v2', 'environment': 'test'},
  },
  'certifications': [
    {'reference': 'BSI-K-TR-0000-2026'},
  ],
};
