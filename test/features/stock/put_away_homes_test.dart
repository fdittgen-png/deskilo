// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place a delivery is put at: what the read offers and proposes, and the home places as the server's tables hold
// them. The server's own places are never offered, and a home that is no longer in use proposes nothing.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/features/stock/application/stock_reads.dart';
import 'package:deskilo/features/stock/data/supabase_stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/put_away_homes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('a line goes to the home of its variant, then of its item, then to the one place that receives', () {
    const homes = PutAwayHomes(lines: {1: 'shelf'}, variants: {'red': 'rail'}, receiving: 'store');
    expect(homes.of(1, 'red'), 'rail');
    expect(homes.of(1, 'blue'), 'shelf');
    expect(homes.of(1, null), 'shelf');
    expect(homes.of(2, null), 'store');
    expect(const PutAwayHomes().of(1, null), isNull, reason: 'nobody has said it: the person chooses');
  });

  test('the read offers the places goods can be put at and proposes the home of each item', () async {
    final config = DemoStockConfigCommands('ws-1');
    config.homePlaces['demo-item-beans'] = 'demo-place-main';
    config.homePlaces['demo-item-milk'] = 'demo-place-customer';
    final read = await StockReads(config).putAway('ws-1', {1: 'demo-item-beans', 2: 'demo-item-milk', 3: null});
    final offered = {for (final p in read.places) p.id};
    expect(offered, contains('demo-place-main'));
    expect(offered.intersection({'demo-place-customer', 'demo-place-supplier', 'demo-place-loss', 'demo-place-transit'}), isEmpty);
    expect(read.homes.lines, {1: 'demo-place-main'}, reason: 'a home nothing can be put at proposes nothing');
  });

  test('the home places of the items and of their variants are read from the server', () async {
    final asked = <String>[];
    final client = SupabaseClient(
      'http://localhost',
      'anon',
      httpClient: MockClient((request) async {
        final first = (int.tryParse(request.url.queryParameters['offset'] ?? '0') ?? 0) == 0;
        if (first) asked.add(request.url.path);
        final rows = request.url.path.endsWith('item_variants')
            ? [{'id': 'v-1', 'home_location_id': 'rail'}, {'id': 'v-2', 'home_location_id': null}]
            : [{'id': 'i-1', 'home_location_id': 'shelf'}, {'id': 'i-2', 'home_location_id': null}];
        return http.Response(jsonEncode(first ? rows : <Object?>[]), 200, headers: {'content-type': 'application/json'}, request: request);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final homes = await SupabaseStockConfigCommands(client).homes('ws-1', ['i-1', 'i-2']);
    expect(homes.items, {'i-1': 'shelf'});
    expect(homes.variants, {'v-1': 'rail'});
    expect(asked, hasLength(2));
    asked.clear();
    await SupabaseStockConfigCommands(client).homes('ws-1', const []);
    expect(asked, isEmpty, reason: 'nothing is asked for no item');
  });
}
