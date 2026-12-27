// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the lots the Demo's till may sell from, as the expiry report holds them (demo_stock_expiry.dart): the oat milk
// has MILK-09, six days past its date (shown, not offered), and MILK-12, four days to go. Any other item has none.
// #4520 -- and the Demo's stock at the till, read as the server reads it (1010): the items that show it, by their own setting
// or their group's, each with its quantity on hand over the places that hold stock.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../features/money/domain/counter_till.dart';
import 'demo_item_groups.dart';
import 'demo_stock_ledger.dart';

/// #4436 -- the Demo's traced items: the oat milk is tracked by lot, and a sale takes the lot the seller chose (#4366), else the one that expires
/// first and is not expired (MILK-12; MILK-09 is past its date). The gift basket's pieces are of lot BASKET-1; a sale names each piece's tag.
const demoTracedLots = <String, String>{'demo-item-milk': 'MILK-12', 'demo-item-basket': 'BASKET-1'};

/// The milk's two lots in the expiry report: six days past its date, and four days to go.
const _milk09DaysPast = 6;
const _milk12DaysLeft = 4;

/// The Demo's lots, dated from its [clock] (no date without one).
class DemoTillLots implements TillLotsPort {
  const DemoTillLots({this.clock});

  final DateTime Function()? clock;

  @override
  Future<List<TillLot>> lots(String workspaceId, String itemId, {String? tillId}) async {
    final today = clock?.call();
    return switch (itemId) {
      'demo-item-milk' => [
        TillLot(id: 'demo-lot-milk-09', code: 'MILK-09', quantity: '2', expiresOn: today?.subtract(const Duration(days: _milk09DaysPast)), expired: true),
        TillLot(id: 'demo-lot-milk-12', code: 'MILK-12', quantity: '6', expiresOn: today?.add(const Duration(days: _milk12DaysLeft))),
      ],
      _ => const [],
    };
  }
}

/// #4520 -- the stock the Demo's till keys show.
class DemoTillStock implements TillStockPort {
  DemoTillStock(this._ledger, this._groups, {this.ready, this.enoughFor});

  final DemoStockLedger _ledger;
  final DemoItemGroups _groups;

  /// #4812 -- what the business's seed still writes into the ledger (its deliveries): the keys wait for it, as the stock
  /// pages do, so the first figure a key shows is the one it keeps (never 52, then 34 without a sale).
  final Future<void>? ready;

  /// How many of an item made of others can be made; null when that cannot be said.
  final Future<int?> Function(String itemId)? enoughFor;

  @override
  Future<Map<String, String>> stockOnKeys(
    String workspaceId, {
    String? tillId,
  }) async {
    await ready;
    final out = <String, String>{};
    // #4812 -- what can be sold here: goods on the road are on no shelf yet, as the server counts them (1158)
    final places = await _ledger.placeConfigs();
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
      if (_ledger.isComposed(item.id)) {
        // it has no stock: the key says how many can be made, and nothing when that cannot be said
        if (await enoughFor?.call(item.id) case final enough?) out[item.id] = '$enough';
        continue;
      }
      var total = ExactQuantity.zero;
      for (final row in await _ledger.onHand(itemId: item.id)) {
        final place = places[row.locationId];
        if (place != null && (place.virtual || place.inTransit)) continue;
        total = total + row.quantity;
      }
      out[item.id] = total.text;
    }
    return out;
  }
}
