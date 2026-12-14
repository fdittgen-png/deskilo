// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4904 -- the goods a member's confirmed consumptions took, as the Demo's money keeps them for its stock.

/// A confirmed consumption of an item: its event, the item and how many.
typedef DemoConsumedGoods = ({String eventId, String itemId, int quantity});

/// The goods a confirmed consumption put on a member's bill, in order: the business's stock kit books those it finds
/// when it opens, then each new one through [onConsumedGoods], as the server's confirmation does (1184).
mixin DemoConsumedGoodsStore {
  final consumedGoods = <DemoConsumedGoods>[];
  void Function(DemoConsumedGoods goods)? onConsumedGoods;
}
