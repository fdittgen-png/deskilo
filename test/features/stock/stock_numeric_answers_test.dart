// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Three stock reads whose server functions answer their quantities as JSON numbers, read through the real client over a
// canned HTTP answer: the proposal of the lots to take first, one handling unit, and where a lot is held or was
// repacked. The rows hold the numbers the server sends; a text is read the same, and what is no quantity is refused.
import 'dart:convert';

import 'package:deskilo/features/stock/data/supabase_stock_handling_units.dart';
import 'package:deskilo/features/stock/data/supabase_stock_operations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ws = '00000000-0000-4000-8000-000000000101';

/// A client whose every call answers [body].
SupabaseClient _answering(Object? body) => SupabaseClient(
  'http://localhost',
  'anon',
  httpClient: MockClient(
    (request) async => http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'}, request: request),
  ),
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// The proposal of one lot, its quantities as [available], [take] and [short].
Map<String, Object?> _proposal({Object? available = 2.5, Object? take = 2.5, Object? short = 1}) => {
  'lots': [
    {'lot_id': 'lot-1', 'lot_code': 'L1', 'expires_on': '2027-01-31', 'expired': false, 'available': available, 'take': take},
  ],
  'short': short,
};

void main() {
  for (final (words, body) in [
    ('numbers', _proposal()),
    ('texts', _proposal(available: '2.5', take: '2.5', short: '1')),
  ]) {
    test('a proposal whose quantities come as $words is read exactly', () async {
      final proposal = await SupabaseStockOperations(_answering(body)).proposal(_ws, itemId: 'i-1', locationId: 'p-1', quantity: '3.5');
      expect((proposal.lots.single.available, proposal.lots.single.take, proposal.short), (_q('2.5'), _q('2.5'), _q('1')));
    });
  }

  test('a proposal whose quantity is none is refused, never read as zero', () async {
    final operations = SupabaseStockOperations(_answering(_proposal(take: 'some')));
    await expectLater(operations.proposal(_ws, itemId: 'i-1', locationId: 'p-1', quantity: '3.5'), throwsA(anything));
  });

  test('a handling unit whose line quantity comes as a number is read exactly', () async {
    final unit = await SupabaseStockHandlingUnits(
      _answering({
        'unit': {'id': 'hu-1', 'code': 'HU-1', 'kind': 'carton', 'state': 'open', 'location_id': 'p-1', 'revision': 1},
        'location_code': 'MAIN',
        'lines': [
          {'item_id': 'i-1', 'item_name': 'Coffee beans', 'lot_id': 'lot-1', 'lot_code': 'L1', 'quantity': 12.25, 'unit': 'kg', 'pieces': <Object?>[]},
        ],
        'children': <Object?>[],
      }),
    ).unit(_ws, 'hu-1');
    expect(unit!.lines.single.quantity, _q('12.25'));
  });

  test('the units a lot is held in and was repacked from come with numbers and are read exactly', () async {
    final trace = await SupabaseStockHandlingUnits(
      _answering({
        'held': [
          {'unit_id': 'hu-1', 'code': 'HU-1', 'location_id': 'p-1', 'quantity': 3},
        ],
        'repacks': [
          {'repack_id': 'r-1', 'made_at': '2026-12-01T10:00:00Z', 'direction': 'in', 'code': 'HU-1', 'quantity': 0.5, 'piece_id': null},
        ],
      }),
    ).lotTrace(_ws, itemId: 'i-1', lotId: 'lot-1');
    expect((trace.held.single.quantity, trace.repacks.single.quantity), (_q('3'), _q('0.5')));
  });
}
