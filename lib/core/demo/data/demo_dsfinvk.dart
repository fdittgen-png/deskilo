// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4370 -- the Demo's German shop week for the DSFinV-K export, as the server reads it: 1 to 7 December 2026 in
// Leipzig, a sale, a mixed payment, the correction of a sale and its cash refund, a payment of an invoice, a sale
// during a TSE outage, cash paid in and out, four day closes, and the TSE replaced on the 4th. Its export is the
// byte-identical golden of test/features/money/dsfinvk_export_test.dart.
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_period.dart';
import 'package:deskilo/features/money/domain/dsfinvk/dsfinvk_port.dart';
import 'package:meta/meta.dart' show visibleForTesting;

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

@visibleForTesting
Map<String, Object?> demoDsfinvkLine(String label, int gross, int vat) {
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

@visibleForTesting
Map<String, Object?> demoDsfinvkReceipt(({String id, String kind, String number, String at}) head, List<Map<String, Object?>> lines, List<(String, int)> tenders,
    {Map<String, Object?>? tse, String corrects = '', String invoice = ''}) {
  int amount(Map<String, Object?> l, String key) => int.parse('${((l['commercial']! as Map)['amounts']! as Map)[key]}');
  final total = lines.isEmpty ? tenders.fold(0, (s, t) => s + t.$2) : lines.fold(0, (s, l) => s + amount(l, 'gross_minor'));
  final tax = lines.fold(0, (s, l) => s + amount(l, 'tax_minor'));
  return {
    'id': head.id,
    'kind': head.kind,
    'number': head.number,
    'finalized_at': head.at,
    'till_id': 'till-1',
    'currency': 'EUR',
    'total_minor': total,
    'tax_minor': tax,
    'corrects': corrects.isEmpty ? null : corrects,
    'frozen': {'lines': lines, 'tse': ?tse, if (invoice.isNotEmpty) 'settles': {'invoice_number': invoice}},
    'tenders': [for (final (k, a) in tenders) {'kind': k, 'amount_minor': a}],
  };
}

/// The shop's week (other days and receipts for a test of the version boundary): 1 to 7 December 2026, Leipzig; the TSE is replaced on the 4th.
@visibleForTesting
Map<String, Object?> demoDsfinvkWeek({String from = '2026-12-01', String to = '2026-12-07', List<Map<String, Object?>>? receipts}) => {
  'period': {'from': from, 'to': to, 'time_zone': 'Europe/Berlin'},
  'business': {'name': 'Bäckerei Sonnenschein', 'country': 'DE', 'currency': 'EUR', 'street': 'Hauptstraße 1', 'postal_code': '04109',
    'city': 'Leipzig', 'vat_id': 'DE123456789'},
  'tills': [{'id': 'till-1', 'name': 'Kasse 1', 'active': true}],
  'receipts': receipts ?? [
    demoDsfinvkReceipt((id: 'r1', kind: 'sale', number: 'K-00001', at: '2026-12-01T08:10:00Z'), [demoDsfinvkLine('Brot', 238, 7), demoDsfinvkLine('Kaffee', 300, 19)], [('cash', 538)],
        tse: _tse(1, '2026-12-01T08:10:00Z', 'tss-a', 'Beleg^5.38')),
    demoDsfinvkReceipt((id: 'r2', kind: 'sale', number: 'K-00002', at: '2026-12-02T09:00:00Z'), [demoDsfinvkLine('Torte', 1190, 7)], [('cash', 190), ('card', 1000)],
        tse: _tse(2, '2026-12-02T09:00:00Z', 'tss-a', 'Beleg^11.90')),
    demoDsfinvkReceipt((id: 'r3', kind: 'correction', number: 'K-00003', at: '2026-12-02T09:05:00Z'), [demoDsfinvkLine('Torte', 1190, 7)], [],
        tse: _tse(3, '2026-12-02T09:05:00Z', 'tss-a', 'Beleg^-11.90'), corrects: 'K-00002'),
    demoDsfinvkReceipt((id: 'r4', kind: 'payment', number: 'K-00004', at: '2026-12-04T10:00:00Z'), [], [('cash', 3000)],
        tse: _tse(1, '2026-12-04T10:00:00Z', 'tss-b', 'Beleg^0.00_0.00_0.00_0.00_30.00^30.00:Bar'), invoice: 'R-2026-0007'),
    demoDsfinvkReceipt((id: 'r5', kind: 'sale', number: 'K-00005', at: '2026-12-05T11:00:00Z'), [demoDsfinvkLine('Brötchen', 119, 7)], [('cash', 119)],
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


/// The Demo's export port: the shop's week for any period asked, and its records kept in memory.
class DemoDsfinvk implements DsfinvkPort {
  final List<String> _recorded = [];

  @override
  Future<DsfinvkPeriod> period(String workspaceId, {required DateTime from, required DateTime to}) async =>
      DsfinvkPeriod.fromJson(demoDsfinvkWeek());

  @override
  Future<DsfinvkRecorded> record(String workspaceId, DsfinvkExportFacts export) async {
    final repeated = _recorded.contains(export.sha256);
    _recorded.add(export.sha256);
    return (repeated: repeated);
  }

  @override
  Future<TseRegistration> registration(String workspaceId) async => TseRegistration.fromJson({
    'business': {'name': 'Bäckerei Sonnenschein'},
    'tills': [{'id': 'till-1', 'name': 'Kasse 1', 'created_at': '2026-11-01T08:00:00Z', 'ended_at': null}],
    'tse': {
      ...(demoDsfinvkWeek()['tse']! as Map<String, Object?>),
      'provider': {'provider': 'fiskaly_sign_de_v2', 'environment': 'test'},
    },
    'certifications': [{'reference': 'BSI-K-TR-0000-2026'}],
  });
}
