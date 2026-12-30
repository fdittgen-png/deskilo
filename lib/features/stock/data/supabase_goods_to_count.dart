// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods to be counted, read from the server (`counter_goods_short_v1`).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/goods_to_count.dart';

/// Reads the goods paid sales could not take from the stock.
class SupabaseGoodsToCount implements GoodsToCountPort {
  const SupabaseGoodsToCount(this._client);

  final SupabaseClient _client;

  @override
  Future<List<GoodsToCount>> goodsToCount(String workspaceId) async {
    final out = JsonReader.of(
      await _client.rpc<Object?>('counter_goods_short_v1', params: {'p_workspace_id': workspaceId}),
      context: 'counter_goods_short',
    );
    return [for (final row in out.requiredList('goods')) GoodsToCount.fromJson(row)];
  }
}
