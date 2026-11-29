// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4520 -- the stock at the till, beside the till's other ports (counter_till.dart exports it).

/// #4520 -- the stock on hand of the items that show it at the till (their setting, or their group's): item id -> the
/// quantity as the server gives it, in the item's stock unit. Information only: the till sells at 0 as before.
abstract interface class TillStockPort {
  Future<Map<String, String>> stockOnKeys(String workspaceId, {String? tillId});
}

/// The answer of `counter_till_stock_v1`: item id -> quantity, every digit as the server sent it.
Map<String, String> tillStockOf(Object? json) => {
  for (final row in json is List ? json : const <Object?>[])
    if (row is Map && row['item_id'] is String)
      row['item_id'] as String: '${row['quantity'] ?? 0}',
};
