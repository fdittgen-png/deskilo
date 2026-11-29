// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4520 -- the Demo's stock at the till, read as the server reads it (1010): the items that show it, by their own setting
// or their group's, each with its quantity on hand over the places that hold stock.
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;

import 'demo_item_groups.dart';
import 'demo_stock_ledger.dart';

class DemoTillStock implements TillStockPort {
  DemoTillStock(this._ledger, this._groups);

  final DemoStockLedger _ledger;
  final DemoItemGroups _groups;

  @override
  Future<Map<String, String>> stockOnKeys(
    String workspaceId, {
    String? tillId,
  }) async {
    final out = <String, String>{};
    for (final item in _ledger.itemList) {
      if (!item.active) continue;
      final shown =
          item.tillShowsStock ||
          (await _groups.effective(
                workspaceId,
                item.id,
              )).params['till_shows_stock']?.value ==
              true;
      if (!shown) continue;
      var total = ExactQuantity.zero;
      for (final row in await _ledger.onHand(itemId: item.id)) {
        total = total + row.quantity;
      }
      out[item.id] = total.text;
    }
    return out;
  }
}
