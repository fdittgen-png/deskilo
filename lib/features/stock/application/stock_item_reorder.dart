// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When an item is ordered again, as its form carries it: per site the point, and what is ordered then. A size's own point is
// not among them.
import '../domain/stock_reorder.dart';

/// What the form says of one site: the point and the quantity as exact texts, whether the quantity is the stock to order
/// [upTo], and whether the point is in use.
typedef StockReorderValues = ({String point, String value, bool upTo, bool active});

/// The points of the whole item [itemId] among [points], by site.
Map<String, StockReorderPoint> reorderPointsOf(List<StockReorderPoint> points, String itemId) => {
  for (final p in points)
    if (p.itemId == itemId && p.variantId == null) p.siteId: p,
};

/// The stored [points] as the form carries them.
Map<String, StockReorderValues> reorderValuesOf(Map<String, StockReorderPoint> points) => {
  for (final MapEntry(key: site, value: p) in points.entries)
    site: (point: p.reorderPoint.text, value: (p.targetQuantity ?? p.reorderQuantity)?.text ?? '', upTo: p.targetQuantity != null, active: p.active),
};

/// Saves the points of one item, each at the revision it was read with.
class StockItemReorderSave {
  StockItemReorderSave(this.port, {this.points = const {}});

  final StockReorder port;

  /// The points as they are stored, as far as the form knows, by site.
  Map<String, StockReorderPoint> points;

  /// Reads the points of the item again.
  Future<void> read(String workspaceId, String itemId) async => points = reorderPointsOf(await port.points(workspaceId), itemId);

  /// Stores [values] for [site] under [requestId], which stays the same when this is tried again.
  Future<void> send(String workspaceId, String itemId, String site, StockReorderValues values, String requestId) async {
    final held = points[site];
    await port.savePoint(
      workspaceId,
      point: StockReorderPointDraft(
        target: held == null ? (item: itemId, variant: null, site: site) : null,
        point: values.point, value: values.value, upTo: values.upTo, active: values.active,
      ),
      requestId: requestId,
      pointId: held?.id,
      expectedRevision: held?.revision,
    );
  }
}
