// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is on sale at the till through the real Supabase client over a canned HTTP answer: the items that are read, the one
// request that is sent, and the server's refusals as the failures the list shows.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/stock/data/supabase_items_on_sale.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _ws = '00000000-0000-4000-8000-000000000101';

/// The port over a server that always answers [answer], and the requests that were sent to it.
({SupabaseItemsOnSale port, List<http.Request> sent}) _with(int status, Object? answer) {
  final sent = <http.Request>[];
  final client = SupabaseClient(
    'http://localhost',
    'anon',
    httpClient: MockClient((request) async {
      sent.add(request);
      return http.Response(jsonEncode(answer), status, headers: {'content-type': 'application/json', 'content-range': '0-2/3'}, request: request);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (port: SupabaseItemsOnSale(client), sent: sent);
}

const _change = (itemId: 'i-1', revision: 3, sellable: true);

void main() {
  test('the active items kept in stock are read with their price, their revision and their variants', () async {
    final h = _with(200, [
      {'id': 'i-1', 'name': 'Soup', 'price_cents': 650, 'sellable': false, 'stock_revision': 3, 'item_variants': <Object>[]},
      {'id': 'i-2', 'name': 'Shirt', 'price_cents': 1900, 'sellable': true, 'stock_revision': 1, 'item_variants': [{'active': true}]},
      {'id': 'i-3', 'name': 'Leaflet', 'price_cents': 0, 'sellable': false, 'stock_revision': 1, 'item_variants': [{'active': false}]},
    ]);
    final [soup, shirt, leaflet] = await h.port.items(_ws);
    expect((soup.priceCents, soup.sellable, soup.revision, soup.hasVariants, soup.offered), (650, false, 3, false, true));
    expect((shirt.hasVariants, shirt.offered), (true, true));
    expect((leaflet.hasVariants, leaflet.offered), (false, false), reason: 'without a price it cannot go on sale');
    final asked = h.sent.first.url.queryParameters;
    expect((asked['workspace_id'], asked['stockable'], asked['active']), ('eq.$_ws', 'eq.true', 'eq.true'));
  });

  test('the changes go in one request, each with the revision that was read', () async {
    final h = _with(200, {'items': <Object>[]});
    await h.port.save(_ws, const [_change], 'req-1');
    expect(h.sent.single.url.path, endsWith('/rpc/set_items_on_sale_v1'));
    expect(jsonDecode(h.sent.single.body), {
      'p_workspace_id': _ws,
      'p_request_id': 'req-1',
      'p_items': [{'item_id': 'i-1', 'revision': 3, 'sellable': true}],
    });
  });

  test('an item changed in the meantime and a missing price are told apart', () async {
    final stale = _with(400, {'code': DkCode.dkg10, 'message': 'refused'});
    await expectLater(stale.port.save(_ws, const [_change], 'r'), throwsA(isA<StockConfigStale>()));
    final free = _with(400, {'code': DkCode.dkg33, 'message': 'refused', 'details': '{"field": "price", "reason": "price_missing"}'});
    await expectLater(free.port.save(_ws, const [_change], 'r'), throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.priceMissing)));
  });
}
