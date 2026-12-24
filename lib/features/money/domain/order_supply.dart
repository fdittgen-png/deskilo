// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an order still needs and who can bring it, as the server answers it (order_supply_v1): per goods line what is
// left to deliver, what of it is there, what is on its way and what is still needed, and for whoever may buy the
// recorded offers. The server counts and decides; nothing is worked out again here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// Reads what an order still needs.
abstract interface class OrderSupplyReader {
  /// What the goods of [orderId] still need. Null when there is nothing to say: no goods, a return, an order that was
  /// cancelled or closed, a business that keeps no stock, or a server that does not know the question yet.
  Future<OrderSupply?> supply(String workspaceId, String orderId);
}

/// What the goods lines of one order still need, in the order of the lines.
@immutable
class OrderSupply {
  const OrderSupply({required this.orderId, required this.lines, this.draftId});

  /// Reads the server's answer; null when it says nothing about the order.
  static OrderSupply? read(Object? json) {
    if (json == null) return null;
    final r = JsonReader.of(json, context: 'order_supply_v1');
    return OrderSupply(
      orderId: r.string('order_id'),
      draftId: r.stringOrNull('draft_id'),
      lines: r.objects('lines', OrderSupplyLine.fromJson),
    );
  }

  final String orderId;

  /// The one purchase draft that holds something the order needs; null when none does, or several do.
  final String? draftId;
  final List<OrderSupplyLine> lines;

  /// The same answer with the supplier of each offer called what [name] says.
  OrderSupply naming(String Function(SupplyOffer offer) name) => OrderSupply(
    orderId: orderId,
    draftId: draftId,
    lines: [for (final l in lines) l._naming(name)],
  );

  /// Whether something of the order has still to be got.
  bool get lacks => lines.any((l) => l.lacks);
}

/// One goods line: [left] is [available], [onOrder] and [needed] together, in the item's stock [unit].
@immutable
class OrderSupplyLine {
  const OrderSupplyLine({
    required this.lineId,
    required this.unit,
    required this.left,
    this.itemId,
    this.variantId,
    this.available,
    this.onOrder,
    this.expectedOn,
    this.needed,
    this.inDrafts,
    this.offers,
  });

  /// Reads one line of the answer.
  factory OrderSupplyLine.fromJson(JsonReader r) {
    // the server says unread and sends no figures then: one of the two is enough to show none
    final known = !r.isTrue('unread');
    return OrderSupplyLine(
      lineId: r.string('line_id'),
      itemId: r.stringOrNull('item_id'),
      variantId: r.stringOrNull('variant_id'),
      unit: r.stringOr('unit'),
      left: ExactQuantity.parse(r.string('left')),
      available: known ? ExactQuantity.parse(r.string('available')) : null,
      onOrder: known ? ExactQuantity.parse(r.string('on_order')) : null,
      expectedOn: r.dateTimeOrNull('expected_on'),
      needed: known ? ExactQuantity.parse(r.string('needed')) : null,
      inDrafts: known ? ExactQuantity.parse(r.string('in_drafts')) : null,
      offers: r.raw('offers') == null ? null : r.objects('offers', SupplyOffer.fromJson),
    );
  }

  final String lineId;

  /// The item in stock; null while the line of a draft waits for its item.
  final String? itemId;
  final String? variantId;

  /// The unit of every figure: the item's stock unit, or the line's own when the line is [unread].
  final String unit;

  /// What is left to deliver.
  final ExactQuantity left;

  /// What of [left] is on hand after the promises to other orders; null when the line is [unread].
  final ExactQuantity? available;

  /// What of the rest suppliers were already asked for; null when the line is [unread].
  final ExactQuantity? onOrder;

  /// The earliest day of what is on order; null when nothing is, or no purchase order names a day.
  final DateTime? expectedOn;

  /// What nobody was asked for yet; null when the line is [unread].
  final ExactQuantity? needed;

  /// What of [needed] stands in a purchase draft already; null when the line is [unread].
  final ExactQuantity? inDrafts;

  /// Who can bring what is [toOrder], the preferred article first. Null when nothing is or the reader may not buy; empty
  /// when no supplier's article is recorded.
  final List<SupplyOffer>? offers;

  /// The same line with the supplier of each offer called what [name] says.
  OrderSupplyLine _naming(String Function(SupplyOffer offer) name) => OrderSupplyLine(
    lineId: lineId,
    itemId: itemId,
    variantId: variantId,
    unit: unit,
    left: left,
    available: available,
    onOrder: onOrder,
    expectedOn: expectedOn,
    needed: needed,
    inDrafts: inDrafts,
    offers: offers?.map((o) => o._from(name(o))).toList(),
  );

  /// Whether a unit could not be converted, so that only [left] is known.
  bool get unread => needed == null;

  /// What still has to be put on a purchase order: [needed] less what stands in drafts. Zero when the line is [unread].
  ExactQuantity get toOrder => (needed ?? ExactQuantity.zero) - (inDrafts ?? ExactQuantity.zero);

  /// Whether something of this line has still to be got.
  bool get lacks => (needed ?? ExactQuantity.zero) > ExactQuantity.zero;
}

/// What one supplier's article can bring of a line, and when.
@immutable
class SupplyOffer {
  const SupplyOffer({
    required this.mappingId,
    required this.supplierId,
    required this.supplierName,
    required this.articleRef,
    required this.preferred,
    required this.quantity,
    required this.purchaseUnit,
    this.unitPriceCents,
    this.totalCents,
    this.currency,
    this.arrivesOn,
    this.daysLate,
  });

  /// Reads one offer of the answer.
  factory SupplyOffer.fromJson(JsonReader r) => SupplyOffer(
    mappingId: r.string('mapping_id'),
    supplierId: r.string('supplier_id'),
    supplierName: r.stringOr('supplier_name'),
    articleRef: r.stringOr('article_ref'),
    preferred: r.isTrue('preferred'),
    quantity: ExactQuantity.parse(r.string('quantity')),
    purchaseUnit: r.stringOr('purchase_unit'),
    unitPriceCents: r.intOrNull('unit_price_cents'),
    totalCents: r.intOrNull('total_cents'),
    currency: r.stringOrNull('currency'),
    arrivesOn: r.dateTimeOrNull('arrives_on'),
    daysLate: r.intOrNull('days_late'),
  );

  /// The same offer from a supplier called [name].
  SupplyOffer _from(String name) => SupplyOffer(
    mappingId: mappingId,
    supplierId: supplierId,
    supplierName: name,
    articleRef: articleRef,
    preferred: preferred,
    quantity: quantity,
    purchaseUnit: purchaseUnit,
    unitPriceCents: unitPriceCents,
    totalCents: totalCents,
    currency: currency,
    arrivesOn: arrivesOn,
    daysLate: daysLate,
  );

  /// The article, as the purchase draft names it.
  final String mappingId;
  final String supplierId;
  final String supplierName;
  final String articleRef;
  final bool preferred;

  /// What has to be bought, in [purchaseUnit]: at least the article's minimum, in its whole multiples.
  final ExactQuantity quantity;
  final String purchaseUnit;

  /// The price of one [purchaseUnit] and of [quantity], in minor units of [currency]; null without a recorded price.
  final int? unitPriceCents;
  final int? totalCents;

  /// The currency of the article's price, which need not be the order's; null without a price.
  final String? currency;

  /// The day it would arrive when ordered today; null when no lead time is recorded.
  final DateTime? arrivesOn;

  /// The days between the day wanted and [arrivesOn], negative when early; null when one of the two is unknown.
  final int? daysLate;
}
