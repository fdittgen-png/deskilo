// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/item_labels.dart';
import 'stock_rpc.dart';

/// #4523 -- the label read behind the port (`stock_label_items_v1`, 1008). An answer of the wrong shape throws: it is
/// never shown as "nothing to print".
class SupabaseStockLabels implements StockLabels {
  SupabaseStockLabels(this._client);

  final SupabaseClient _client;

  @override
  Future<List<ItemLabelFacts>> items(String workspaceId, List<String> itemIds) async {
    final answer = await StockRpc(_client).run('stock_label_items_v1', {'p_workspace_id': workspaceId, 'p_item_ids': itemIds});
    if (answer is! List) throw const FormatException('stock_label_items_v1 did not answer a list');
    return [for (final row in answer) ItemLabelFacts.fromJson(row)];
  }
}
