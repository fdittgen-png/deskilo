// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4171 (A) -- receiving a purchase-order delivery into stock, as the screens
// ask for it: what is put away of each delivered line (into which place, as
// which variant, in which new lot, at which cost), and what the server wrote.
// A delivery is recorded first (0684) or in the same transaction; a put-away
// never exceeds what arrived, makes its own new lots and never guesses a
// cost: unknown is unknown, a known zero is zero. The server answers a
// repeated request id with the same ids.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'stock_config.dart';

/// What a put-away says the goods cost; never implied.
sealed class PutAwayCost {
  const PutAwayCost();

  /// No cost is asserted: the lot's cost is unknown (not zero).
  const factory PutAwayCost.unknown() = UnknownCost;

  /// A cost the person entered, in minor units of the business's currency,
  /// with the currency and rate it came from when it was not that currency.
  const factory PutAwayCost.known({
    required int totalMinor,
    String? sourceCurrency,
    String? sourceRate,
  }) = KnownCost;

  /// The order line's own price, asserted explicitly; a foreign-currency
  /// order needs its [sourceRate].
  const factory PutAwayCost.orderPrice({String? sourceRate}) = OrderPriceCost;

  Map<String, Object?> toJson();
}

final class UnknownCost extends PutAwayCost {
  const UnknownCost();

  @override
  Map<String, Object?> toJson() => {'state': 'unknown'};
}

final class KnownCost extends PutAwayCost {
  const KnownCost({required this.totalMinor, this.sourceCurrency, this.sourceRate});

  final int totalMinor;
  final String? sourceCurrency;
  final String? sourceRate;

  @override
  Map<String, Object?> toJson() => {
    'state': 'known',
    'total_cost_minor': totalMinor,
    'source_currency': ?sourceCurrency,
    'source_rate': ?sourceRate,
  };
}

final class OrderPriceCost extends PutAwayCost {
  const OrderPriceCost({this.sourceRate});

  final String? sourceRate;

  @override
  Map<String, Object?> toJson() => {
    'state': 'order_price',
    'source_rate': ?sourceRate,
  };
}

/// One part of a put-away: [quantity] (in the unit of the order line, an
/// exact decimal text) of one delivered line into one place.
class PutAwayAllocation {
  const PutAwayAllocation({
    required this.lineNo,
    required this.quantity,
    required this.locationId,
    this.variantId,
    this.group,
    this.lotCode,
    this.expiresOn,
    this.cost = const PutAwayCost.unknown(),
    this.tags = const [],
    this.unit,
  });

  /// The number of the order line the delivery brought.
  final int lineNo;
  final String quantity;

  /// #4479 -- the unit [quantity] is counted in, when it is not the order line's (a carton ordered, pieces put away); null: the line's.
  final String? unit;
  final String locationId;
  final String? variantId;

  /// Parts of one line and variant that share a group make one new lot.
  final String? group;
  final String? lotCode;

  /// `YYYY-MM-DD`; a past date is kept as entered.
  final String? expiresOn;
  final PutAwayCost cost;

  /// #4379 -- the tag of each piece, for an item tagged piece by piece: as many as the allocation holds in the
  /// item's inventory unit. The server makes one piece per tag at the place, with the movement (0889).
  final List<String> tags;

  Map<String, Object?> toJson() => {
    'line_no': lineNo,
    'quantity': quantity,
    'unit': ?unit,
    'location_id': locationId,
    'variant_id': ?variantId,
    'group': ?group,
    if (lotCode != null || expiresOn != null)
      'lot': {'code': ?lotCode, 'expires_on': ?expiresOn},
    'cost': cost.toJson(),
    if (tags.isNotEmpty) 'units': [for (final t in tags) {'tag': t}],
  };
}

/// What was put away, as the server froze it.
class ReceiptAllocation {
  const ReceiptAllocation({
    required this.id,
    required this.receiptLineId,
    required this.itemId,
    required this.variantId,
    required this.lotId,
    required this.locationId,
    required this.movementId,
    required this.enteredQuantity,
    required this.inventoryQuantity,
    this.lineNo = 0,
    this.enteredUnit = '',
    this.orderReference = '',
    this.supplierName = '',
    this.lineText = '',
  });

  /// Reads a stored allocation or one part of a put-away's answer; anything that is no allocation throws.
  factory ReceiptAllocation.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'stock_receipt_allocations');
    return ReceiptAllocation(
      id: r.string('id'),
      receiptLineId: r.string('receipt_line_id'),
      itemId: r.string('item_id'),
      variantId: r.stringOrNull('variant_id'),
      lotId: r.string('lot_id'),
      locationId: r.string('location_id'),
      movementId: r.string('movement_id'),
      enteredQuantity: _quantity(r, 'entered_quantity'),
      inventoryQuantity: _quantity(r, 'inventory_quantity'),
      lineNo: r.objectOrNull('purchase_order_lines')?.integer('line_no') ?? 0,
      enteredUnit: r.stringOr('entered_unit'),
      orderReference: r.stringOr('order_reference'),
      supplierName: r.stringOr('supplier_name'),
      lineText: r.stringOr('line_text'),
    );
  }

  /// The quantity at [key], exactly: the server sends a text; a server from before that, and an answer it kept from
  /// then, send a number. A number is read by its shortest text, which is the text it was sent as, so nothing is
  /// rounded here: one that is no quantity of the ledger is refused.
  static ExactQuantity _quantity(JsonReader r, String key) {
    final sent = r.raw(key);
    final text = sent is num ? '$sent' : r.string(key);
    return ExactQuantity.tryParse(text).value ?? (throw JsonShapeException(r.context, key, 'quantity', text));
  }

  final String id;
  final String receiptLineId;
  final String itemId;
  final String? variantId;
  final String lotId;
  final String locationId;
  final String movementId;

  /// The number of the order line it came from (0 when the read did not say).
  final int lineNo;

  /// In the unit of the order line, as the delivery counted it.
  final ExactQuantity enteredQuantity;

  /// In the item's inventory unit, rounded once.
  final ExactQuantity inventoryQuantity;
  final String enteredUnit;

  /// What the order said when the goods were put away.
  final String orderReference;
  final String supplierName;
  final String lineText;
}

/// What a put-away answered.
typedef PutAwayResult = ({String receiptId, bool replayed, List<ReceiptAllocation> allocations});

/// One line of a delivery being recorded: the order line and how much arrived.
typedef DeliveredLine = ({int lineNo, String quantity});

/// #4968 -- goods of an order line refused at the door, and why.
typedef RejectedLine = ({int lineNo, String quantity, String reason});

/// A delivery to record: the order at the revision read, the day, the lines.
class DeliveryDraft {
  const DeliveryDraft({
    required this.orderId,
    required this.orderRevision,
    required this.receivedOn,
    required this.lines,
    this.rejected = const [],
    this.note = '',
  });

  final String orderId;
  final int orderRevision;

  /// `YYYY-MM-DD`.
  final String receivedOn;
  final List<DeliveredLine> lines;

  /// What a line rejected (#4968): recorded with the delivery, never put away.
  final List<RejectedLine> rejected;
  final String note;

  /// #4963 -- a line named twice among the accepted, or twice among the rejected: refused, never merged into one.
  bool get namesALineTwice =>
      {for (final l in lines) l.lineNo}.length != lines.length ||
      {for (final r in rejected) r.lineNo}.length != rejected.length;

  /// The lines the server records: one per line that accepts or rejects something. A line named twice is refused
  /// here (an [ArgumentError]), never sent as one of the two.
  List<Map<String, Object>> get wireLines {
    if (namesALineTwice) throw ArgumentError.value(lines, 'lines', 'a line is named twice');
    return [
      for (final no in {for (final l in lines) l.lineNo, for (final r in rejected) r.lineNo})
        {
          'line_no': no,
          'quantity': lines.where((l) => l.lineNo == no).firstOrNull?.quantity ?? '0',
          for (final r in rejected.where((r) => r.lineNo == no)) ...{
            'rejected_quantity': r.quantity,
            'rejection_reason': r.reason.trim(),
          },
        },
    ];
  }
}

abstract interface class StockReceivingCommands {
  /// What was put away of one delivery, oldest first.
  Future<List<ReceiptAllocation>> allocations(String workspaceId, String receiptId);

  /// What was put away of every delivery of one order, oldest first.
  Future<List<ReceiptAllocation>> allocationsOfOrder(String workspaceId, String orderId);

  /// Puts away (more of) a recorded delivery.
  Future<PutAwayResult> putAway(
    String workspaceId,
    String receiptId,
    List<PutAwayAllocation> allocations,
    String requestId,
  );

  /// Records a delivery and puts it away in one transaction: both, or neither.
  Future<PutAwayResult> recordAndPutAway(
    String workspaceId,
    DeliveryDraft delivery,
    List<PutAwayAllocation> allocations,
    String requestId,
  );
}

/// #4479 -- the units a put-away of [item]'s order line may be counted in: the line's own unit, the item's inventory unit and the units of its
/// own conversions (the server also accepts a unit with a general conversion; the pickers offer the ones the item itself names).
List<String> putAwayUnits(StockItemConfig item, String lineUnit, {String? receive}) => {
  if (lineUnit.isNotEmpty) lineUnit,
  item.inventoryUnit,
  for (final u in item.units) u.unit,
  ?receive,
}.toList();

/// What a put-away line's cost is, as a person chooses it: not known, a total entered, or the order's price asserted.
enum PutAwayCostChoice { unknown, entered, order }
