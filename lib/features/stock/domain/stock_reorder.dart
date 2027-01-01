// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4294 (G8, client) -- what is low and what to order. A reorder point is set per item (or variant)
// and per site; "low" is computed by the server from the ledger, exact in the item's inventory
// unit. The replenishment list groups what is low by the supplier whose article is preferred for it,
// in that article's purchase unit; a DRAFT purchase order is made from a group, never an order
// that was sent or priced.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'stock_config.dart' show StockSaved;
import 'stock_refusal.dart';

/// A reorder point: at [siteId], when [itemId] (or one [variantId] of it) is at or below
/// [reorderPoint], it is low. At most one of [reorderQuantity] (what to order) and [targetQuantity]
/// (order up to it); neither: the point only flags.
class StockReorderPoint {
  const StockReorderPoint({
    required this.id,
    required this.revision,
    required this.itemId,
    required this.siteId,
    required this.reorderPoint,
    required this.active,
    this.variantId,
    this.reorderQuantity,
    this.targetQuantity,
  });

  final String id;
  final int revision;
  final String itemId;
  final String? variantId;
  final String siteId;
  final ExactQuantity reorderPoint;
  final ExactQuantity? reorderQuantity;
  final ExactQuantity? targetQuantity;
  final bool active;

  factory StockReorderPoint.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_reorder_points');
    ExactQuantity? q(String key) {
      final t = r.stringOrNull(key);
      return t == null ? null : ExactQuantity.parse(t);
    }

    return StockReorderPoint(
      id: r.string('id'),
      revision: r.integer('revision'),
      itemId: r.string('item_id'),
      variantId: r.stringOrNull('variant_id'),
      siteId: r.string('site_id'),
      reorderPoint: ExactQuantity.parse(r.string('reorder_point')),
      reorderQuantity: q('reorder_quantity'),
      targetQuantity: q('target_quantity'),
      active: r.boolOr('active', fallback: true),
    );
  }
}

/// What moves the stock of an item next, in its inventory unit: what sent orders still bring, what draft orders would
/// order, and what is left to deliver of what customers ordered.
class StockOutlook {
  const StockOutlook({
    required this.onOrder,
    required this.inDrafts,
    required this.promised,
    this.unread = 0,
    this.allPlaces = false,
  });

  /// The figures as they stand in a row [r] of the server's answer.
  factory StockOutlook.fromRow(JsonReader r) => StockOutlook(
    onOrder: ExactQuantity.parse(r.string('on_order')),
    inDrafts: ExactQuantity.parse(r.string('in_drafts')),
    promised: ExactQuantity.parse(r.string('promised')),
    unread: r.integer('unread'),
    allPlaces: r.boolOr('all_places', fallback: false),
  );

  final ExactQuantity onOrder;
  final ExactQuantity inDrafts;
  final ExactQuantity promised;

  /// The open order lines in a unit with no factor to the inventory unit: they are in none of the figures.
  final int unread;

  /// The item has several reorder points: an order names no site, so the figures hold for all places together and the
  /// proposal does not count them.
  final bool allPlaces;
}

/// One item (or variant) at one site at or below its reorder point, on hand or once its orders are counted.
class StockLowRow {
  const StockLowRow({
    required this.pointId,
    required this.itemId,
    required this.itemName,
    required this.unit,
    required this.siteId,
    required this.siteCode,
    required this.onHand,
    required this.reorderPoint,
    required this.outlook,
    this.variantId,
    this.proposed,
    this.since,
  });

  final String pointId;
  final String itemId;
  final String itemName;
  final String unit;
  final String? variantId;
  final String siteId;
  final String siteCode;
  final ExactQuantity onHand;
  final ExactQuantity reorderPoint;
  final StockOutlook outlook;

  /// What to order, in the inventory unit; null when the point names neither a quantity nor a target.
  final ExactQuantity? proposed;

  /// Since when it has been low (the open alert's start); null when the alert is not read.
  final DateTime? since;

  factory StockLowRow.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_low_v1');
    final proposed = r.stringOrNull('proposed');
    return StockLowRow(
      pointId: r.string('point_id'),
      itemId: r.string('item_id'),
      itemName: r.stringOr('item_name'),
      unit: r.stringOr('unit'),
      variantId: r.stringOrNull('variant_id'),
      siteId: r.string('site_id'),
      siteCode: r.stringOr('site_code'),
      onHand: ExactQuantity.parse(r.string('on_hand')),
      reorderPoint: ExactQuantity.parse(r.string('reorder_point')),
      outlook: StockOutlook.fromRow(r),
      proposed: proposed == null ? null : ExactQuantity.parse(proposed),
      since: r.dateTimeOrNull('since'),
    );
  }
}

/// One line of a supplier's group: an article to order, in its purchase unit.
class ReplenishmentLine {
  const ReplenishmentLine({
    required this.pointId,
    required this.itemId,
    required this.itemName,
    required this.siteCode,
    required this.unit,
    required this.quantity,
    this.needed,
    this.variantId,
    this.articleRef,
    this.mappingId,
  });

  final String pointId;
  final String itemId;
  final String itemName;
  final String? variantId;
  final String siteCode;
  final String? articleRef;

  /// The article that was chosen for this line; null takes the item's preferred one.
  final String? mappingId;

  /// The purchase unit of the preferred article (the inventory unit when it has none).
  final String unit;

  /// In [unit], rounded up to whole units by the server.
  final ExactQuantity quantity;

  /// What the stock lacks, in the item's inventory unit: what [quantity] was made of. Null where the line is not of a
  /// reorder point.
  final ExactQuantity? needed;

  factory ReplenishmentLine.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_replenishment_v1');
    final needed = r.stringOrNull('inventory_quantity');
    return ReplenishmentLine(
      pointId: r.string('point_id'),
      itemId: r.string('item_id'),
      itemName: r.stringOr('item_name'),
      variantId: r.stringOrNull('variant_id'),
      siteCode: r.stringOr('site_code'),
      articleRef: r.stringOrNull('article_ref'),
      unit: r.stringOr('purchase_unit'),
      quantity: ExactQuantity.parse(r.string('quantity')),
      needed: needed == null ? null : ExactQuantity.parse(needed),
    );
  }
}

/// What is low, to order from one supplier.
class ReplenishmentGroup {
  const ReplenishmentGroup({required this.supplierId, required this.supplierName, required this.lines});

  final String supplierId;
  final String supplierName;
  final List<ReplenishmentLine> lines;
}

/// A low item with no preferred supplier article: it cannot be ordered from the list.
class ReplenishmentGap {
  const ReplenishmentGap({
    required this.itemId,
    required this.itemName,
    required this.siteCode,
    required this.unit,
    required this.quantity,
    this.variantId,
  });

  final String itemId;
  final String itemName;
  final String? variantId;
  final String siteCode;
  final String unit;
  final ExactQuantity quantity;

  factory ReplenishmentGap.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_replenishment_v1');
    return ReplenishmentGap(
      itemId: r.string('item_id'),
      itemName: r.stringOr('item_name'),
      variantId: r.stringOrNull('variant_id'),
      siteCode: r.stringOr('site_code'),
      unit: r.stringOr('unit'),
      quantity: ExactQuantity.parse(r.string('inventory_quantity')),
    );
  }
}

/// A low item with nothing left to propose: an order that was sent brings it.
class ReplenishmentOnItsWay {
  const ReplenishmentOnItsWay({
    required this.pointId,
    required this.itemName,
    required this.siteCode,
    required this.unit,
    required this.onHand,
    required this.outlook,
  });

  factory ReplenishmentOnItsWay.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_replenishment_v1');
    return ReplenishmentOnItsWay(
      pointId: r.string('point_id'),
      itemName: r.stringOr('item_name'),
      siteCode: r.stringOr('site_code'),
      unit: r.stringOr('unit'),
      onHand: ExactQuantity.parse(r.string('on_hand')),
      outlook: StockOutlook.fromRow(r),
    );
  }

  final String pointId;
  final String itemName;
  final String siteCode;
  final String unit;
  final ExactQuantity onHand;
  final StockOutlook outlook;
}

/// The replenishment list: the groups by supplier, what has no preferred supplier article, and what is on its way.
class ReplenishmentList {
  const ReplenishmentList({required this.groups, required this.noSupplier, this.onItsWay = const []});

  final List<ReplenishmentGroup> groups;
  final List<ReplenishmentGap> noSupplier;
  final List<ReplenishmentOnItsWay> onItsWay;

  bool get isEmpty => groups.isEmpty && noSupplier.isEmpty && onItsWay.isEmpty;

  factory ReplenishmentList.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_replenishment_v1');
    return ReplenishmentList(
      groups: [
        for (final g in r.requiredList('groups'))
          () {
            final gr = JsonReader.of(g, context: 'stock_replenishment_v1');
            return ReplenishmentGroup(
              supplierId: gr.string('supplier_id'),
              supplierName: gr.stringOr('supplier_name'),
              lines: [for (final l in gr.requiredList('lines')) ReplenishmentLine.fromJson(l)],
            );
          }(),
      ],
      noSupplier: [for (final g in r.requiredList('no_supplier')) ReplenishmentGap.fromJson(g)],
      onItsWay: [for (final g in r.requiredList('on_its_way')) ReplenishmentOnItsWay.fromJson(g)],
    );
  }
}

/// The draft purchase order a group became; [withoutPrice] counts its lines whose article gives no price in the order's
/// currency, which the person still has to price.
typedef ReplenishmentDraft = ({String? orderId, String? number, int withoutPrice});

/// The reads and the one command of the reorder screens.
abstract interface class StockReorder {
  /// Every reorder point of the business, set or not low.
  Future<List<StockReorderPoint>> points(String workspaceId);

  /// Makes ([pointId] null) or changes a point at the revision read; a request id answers once. A
  /// refusal is a `StockConfigRefused` naming the field and the reason.
  Future<StockSaved> savePoint(
    String workspaceId, {
    required StockReorderPointDraft point,
    required String requestId,
    String? pointId,
    int? expectedRevision,
  });

  /// Every item at a site at or below its point (all sites when [siteId] is null).
  Future<List<StockLowRow>> low(String workspaceId, {String? siteId});

  /// What to order, by supplier.
  Future<ReplenishmentList> replenishment(String workspaceId, {String? siteId});

  /// A DRAFT purchase order of [lines] from [supplierId], with the prices, quantities and day its
  /// articles give: nothing is ordered or sent. A request id answers once.
  Future<ReplenishmentDraft> createDraft(
    String workspaceId, {
    required String supplierId,
    required List<ReplenishmentLine> lines,
    required String requestId,
  });
}

/// The mistakes of a reorder point that need no server to see (the server's own rules, said under
/// the field it names): a level that is not a quantity, a quantity or a level to order up to that is
/// not one, a level to order up to that is not above the point. [value] empty: the point only flags.
/// The fields [checkReorderPoint] names a mistake under, as the server names them.
const reorderFieldPoint = 'reorder_point';
const reorderFieldQuantity = 'reorder_quantity';
const reorderFieldTarget = 'target_quantity';

Map<String, StockRefusal> checkReorderPoint({required String point, required String value, required bool upTo}) {
  // #4393 -- the kernel's quantity grammar, not a copy of it: a number of at most six decimals, never negative.
  bool isQuantity(String t) => !t.startsWith('-') && ExactQuantity.tryParse(t).value != null;
  final errors = <String, StockRefusal>{};
  final level = point.trim();
  if (!isQuantity(level)) errors[reorderFieldPoint] = StockRefusal.quantityInvalid;
  final v = value.trim();
  final field = upTo ? reorderFieldTarget : reorderFieldQuantity;
  if (v.isNotEmpty) {
    if (!isQuantity(v)) {
      errors[field] = StockRefusal.quantityInvalid;
    } else if (upTo && errors[reorderFieldPoint] == null && ExactQuantity.parse(v).compareTo(ExactQuantity.parse(level)) <= 0) {
      errors[field] = StockRefusal.targetBelowPoint;
    } else if (!upTo && ExactQuantity.parse(v).compareTo(ExactQuantity.zero) <= 0) {
      errors[field] = StockRefusal.quantityInvalid;
    }
  }
  return errors;
}

/// The item, variant and site of a reorder point, as named when it is made.
typedef StockPointTarget = ({String? item, String? variant, String? site});

/// A reorder point as it is saved (`save_stock_reorder_point_v1`). A new point ([target] given) names its item,
/// variant and site (the point's own site, a business field of the point: not the row's stamp); a point that exists
/// keeps them. [value] is read as a quantity to order, or as a level to order up to when [upTo]; empty: the point
/// only flags.
class StockReorderPointDraft {
  const StockReorderPointDraft({
    required this.target,
    required this.point,
    required this.value,
    required this.upTo,
    required this.active,
  });

  final StockPointTarget? target;
  final String point;
  final String value;
  final bool upTo;
  final bool active;

  Map<String, Object?> toJson() {
    const siteKey = 'site_id';
    return {
      if (target case final t?) ...{'item_id': t.item, 'variant_id': t.variant, siteKey: t.site},
      'reorder_point': point,
      'reorder_quantity': !upTo && value.isNotEmpty ? value : null,
      'target_quantity': upTo && value.isNotEmpty ? value : null,
      'active': active,
    };
  }
}
