// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4967 -- the pretend server of the offline tests answers as the real one: every case of
// test/fixtures/offline_sync_cases.json runs on it here and on counter_offline_sync_v1 in the pgTAP file 989.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/offline_sync_server.dart';

const _file = 'test/fixtures/offline_sync_cases.json';
const _pgtap = 'supabase/tests/database/989_offline_sync_cases.sql';

void main() {
  final text = File(_file).readAsStringSync();
  final all = jsonDecode(text) as Map<String, Object?>;
  final sales = all['sales']! as Map<String, Object?>;

  OfflineSale sale(String name) {
    final s = sales[name]! as Map<String, Object?>;
    return OfflineSale(
      seq: s['seq']! as int,
      requestId: 'sale-${s['id']}',
      occurredAt: DateTime.utc(2026, 12, 28, 9, s['seq']! as int),
      lines: [OfflineLine(itemId: 'bread', name: 'Baguette', quantity: s['quantity']! as String, unitMinor: s['unit_minor']! as int)],
      cashGivenMinor: s['cash_given_minor']! as int,
      changeMinor: s['change_minor']! as int,
    );
  }

  test('the pgTAP file runs the cases of the shared file, word for word', () {
    final sql = File(_pgtap).readAsStringSync();
    expect(sql.split(r'$cases$')[1], text, reason: 'copy $_file between the two marks of the cases in $_pgtap');
  });

  for (final c in (all['cases']! as List<Object?>).cast<Map<String, Object?>>()) {
    test(c['name']! as String, () async {
      final server = OfflineSyncServer(prices: {'bread': all['price_minor']! as int})..open('session');
      final numbers = <String, String>{};
      for (final step in (c['steps']! as List<Object?>).cast<Map<String, Object?>>()) {
        if (step['close'] == true) {
          server.close('session');
          continue;
        }
        final names = (step['sync']! as List<Object?>).cast<String>();
        final sent = server.sync(
          'ws',
          sessionId: 'session',
          offlineSince: DateTime.utc(2026, 12, 28, 9),
          sales: [for (final n in names) sale(n)],
          minorDigits: 2,
        );
        if (step['refused'] case final String code) {
          await expectLater(sent, throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code)));
          continue;
        }
        final results = (await sent).results;
        expect([
          for (final (i, r) in results.indexed)
            [
              names[i],
              if (r.accepted) 'accepted' else 'refused ${r.reason}',
              // a repeat has the number of the first answer
              if (r.replayed && numbers[r.requestId] == r.number) 'replayed',
            ].join(' '),
        ], step['answer']);
        for (final r in results) {
          numbers.putIfAbsent(r.requestId, () => r.number);
        }
      }
      expect((server.receipts, server.cashMinor, server.sold['bread']), (c['receipts'], c['cash_minor'], (c['sold']! as int) * 1000));
    });
  }
}
