// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's goods to be counted, by the server's rules: what the stock did not have for a sale the card paid waits until
// it is counted.
import 'demo_stock_domain.dart';
import 'till/demo_till_store.dart' show DemoShortGoods;

/// The counts of an article at the place [place] the till sells from that stand, by their ids: a count rejected or
/// cancelled answers nothing.
Future<Set<String>> Function(String workspaceId, String itemId) demoCountIds(
  StockReversals reversals,
  String? Function() place,
) => (workspaceId, itemId) async => {
  for (final c in await reversals.counts(workspaceId))
    if (c.itemId == itemId && c.locationId == place())
      if (c.state == StockCountState.recorded || c.state == StockCountState.applied) c.countId,
};

/// The goods the Demo's paid sales could not take: each is answered by a count of its article at its place recorded
/// after the sale.
class DemoGoodsToCount implements GoodsToCountPort {
  const DemoGoodsToCount({required this.store, required this.place, required this.counts});

  /// The rows the till wrote down.
  final List<DemoShortGoods> Function() store;

  /// Where the till takes its goods from.
  final StockPlaceConfig? Function() place;

  /// The counts recorded so far, by their ids, for an article.
  final Future<Set<String>> Function(String workspaceId, String itemId) counts;

  @override
  Future<List<GoodsToCount>> goodsToCount(String workspaceId) async {
    final at = place();
    final out = <GoodsToCount>[];
    for (final (i, s) in store().indexed) {
      if ((await counts(workspaceId, s.itemId)).difference(s.countedBefore).isNotEmpty) continue;
      out.add(GoodsToCount(
        id: 'demo-short-$i',
        itemId: s.itemId,
        itemName: s.itemName,
        quantity: s.quantity,
        unit: s.unit,
        reason: at == null ? GoodsToCountReason.noPlace : GoodsToCountReason.notEnough,
        number: s.number,
        soldAt: s.soldAt,
        locationId: at?.id,
        locationName: at == null ? null : (at.name.isEmpty ? at.code : at.name),
      ));
    }
    return out;
  }
}
