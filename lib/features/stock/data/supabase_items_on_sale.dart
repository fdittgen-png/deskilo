// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is on sale, read from the items and saved with set_items_on_sale_v1.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/server_names.dart';
import '../domain/items_on_sale.dart';
import 'stock_rpc.dart';

/// [ItemsOnSale] of the selected business on its server.
class SupabaseItemsOnSale implements ItemsOnSale {
  SupabaseItemsOnSale(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SaleItem>> items(String workspaceId) async {
    final rows = await StockRpc(_client).pages('services', () => _client
        .from(ServerTable.services)
        .select('id, name, price_cents, sellable, stock_revision, item_variants(active)')
        .eq('workspace_id', workspaceId)
        .eq('stockable', true)
        .eq('active', true)
        .order('name', ascending: true)
        .order('id', ascending: true));
    return [for (final row in rows) SaleItem.fromJson(row)];
  }

  @override
  Future<void> save(String workspaceId, List<SaleChange> changes, String requestId) => StockRpc(_client).guard(
    'the items on sale',
    () => _client.rpc<Object?>('set_items_on_sale_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_items': [for (final c in changes) {'item_id': c.itemId, 'revision': c.revision, 'sellable': c.sellable}],
    }),
  );
}
