// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- a line of the till's basket as it is sent: an item, an exact quantity and what the seller set on it (a
// price with its reason, a discount, a lot, the pieces scanned, a deposit given back).
import 'till_lots.dart';
import 'till_quantity.dart';

/// A line of the basket as the till sends it: an item and an exact quantity; the server prices it.
class TillLine {
  const TillLine({
    required this.itemId,
    required this.name,
    required this.quantity,
    required this.unit,
    this.pieces = const [],
    this.ageConfirmed,
    this.depositFor,
    this.price,
    this.priceReason,
    this.priceReasonCode,
    this.discount,
    this.discountApproval,
    this.discountApprovedBy,
    this.lot,
    this.returned = false,
    this.askedMinor,
  });

  final String itemId;
  final String name;

  /// An exact decimal string (`^[0-9]{1,12}(\.[0-9]{1,6})?$`, above zero): a weighed quantity is a normal decimal.
  final String quantity;
  final String unit;

  /// #4436 -- the tags of the pieces scanned into this line, for an item tracked piece by piece: the sale takes
  /// exactly these pieces, and the server refuses a quantity that is not their number.
  final List<String> pieces;

  /// The age the operator confirmed the customer has for this line (the item's minimum), kept on the line; null when
  /// the item has no age limit.
  final int? ageConfirmed;

  /// The item whose deposit this line is: it follows that line's quantity and goes with it. Null for an ordinary line.
  final String? depositFor;

  /// #4476 -- a price other than the item's (an exact decimal with a point), set by someone with the right to change a
  /// price at the till, and why; null sells at the item's price. The server refuses it without the right or the reason.
  final String? price;
  final String? priceReason;

  /// #4537 -- the business's coded reason of a changed price, beside its words (a reason serving a changed price); null when
  /// none was picked.
  final String? priceReasonCode;

  /// The longest reason a changed price keeps, as the server takes it.
  static const priceReasonMaxLength = 200;

  /// #4476 -- a discount in percent off the item's price (an exact decimal with a point), within the business's limit.
  final String? discount;

  /// #4575 -- a discount above the limit approved at the till: the approval the server checks (this sale, this item,
  /// at most this percent), and who gave it, as the till shows it. Any other pricing of the line drops both.
  final String? discountApproval;
  final String? discountApprovedBy;

  /// The line at the item's price again, or at [price] for [reason], or with [discount] percent off: one of the three.
  TillLine withPricing({
    String? price,
    String? reason,
    String? reasonCode,
    String? discount,
    String? discountApproval,
    String? discountApprovedBy,
  }) => TillLine(
    itemId: itemId,
    name: name,
    quantity: quantity,
    unit: unit,
    pieces: pieces,
    ageConfirmed: ageConfirmed,
    depositFor: depositFor,
    price: price,
    priceReason: price == null ? null : reason,
    priceReasonCode: price == null ? null : reasonCode,
    discount: price == null ? discount : null,
    discountApproval: price == null && discount != null ? discountApproval : null,
    discountApprovedBy: price == null && discount != null ? discountApprovedBy : null,
    lot: lot,
    returned: returned,
  );

  /// #4366 -- the lot the seller chose to sell from; null leaves the server to take the one that expires first.
  final TillLot? lot;

  /// #4478 -- a deposit brought back: the deposit item at this quantity, taken off the sale (the server negates it).
  final bool returned;

  /// #4574 -- a weighed item sold by price: the amount the customer asked for (minor units), which gave [quantity] at the
  /// item's price; the server works the quantity out again from it. Null for a line weighed or counted. Another price,
  /// discount or quantity on the line drops it: the weight stays what it was.
  final int? askedMinor;

  /// The line sold from [chosen], or (null) from the lot that expires first again.
  TillLine withLot(TillLot? chosen) => TillLine(
    itemId: itemId,
    name: name,
    quantity: quantity,
    unit: unit,
    pieces: pieces,
    ageConfirmed: ageConfirmed,
    depositFor: depositFor,
    price: price,
    priceReason: priceReason,
    priceReasonCode: priceReasonCode,
    discount: discount,
    discountApproval: discountApproval,
    discountApprovedBy: discountApprovedBy,
    lot: chosen,
    returned: returned,
    askedMinor: askedMinor,
  );

  /// The line at quantity [q]. Named pieces stay only when [q] is exactly their number: any other quantity (a tap on the item's key, a
  /// typed number) leaves the line a plain quantity of the item, because the server refuses a quantity that is not the number of its
  /// named pieces (DKG25) and would say so only after the cash was taken.
  TillLine withQuantity(String q) => TillLine(
    itemId: itemId,
    name: name,
    quantity: q,
    unit: unit,
    pieces: tillQuantityOf(q) == '${pieces.length}' ? pieces : const [],
    ageConfirmed: ageConfirmed,
    depositFor: depositFor,
    price: price,
    priceReason: priceReason,
    priceReasonCode: priceReasonCode,
    discount: discount,
    discountApproval: discountApproval,
    discountApprovedBy: discountApprovedBy,
    lot: lot,
    returned: returned,
  );

  /// The line with the piece tagged [tag] added: one more, named (a piece names its own lot).
  TillLine withPiece(String tag) => TillLine(
    itemId: itemId,
    name: name,
    quantity: '${pieces.length + 1}',
    unit: unit,
    pieces: [...pieces, tag],
    ageConfirmed: ageConfirmed,
    depositFor: depositFor,
    price: price,
    priceReason: priceReason,
    priceReasonCode: priceReasonCode,
    discount: discount,
    discountApproval: discountApproval,
    discountApprovedBy: discountApprovedBy,
    returned: returned,
  );

  Map<String, Object?> toJson() => {
    'item_id': itemId,
    'quantity': quantity,
    if (pieces.isNotEmpty)
      'units': [
        for (final t in pieces) {'tag': t},
      ],
    'unit_price': ?price,
    'price_reason': ?priceReason,
    'price_reason_code': ?priceReasonCode,
    'discount_percent': ?discount,
    'discount_approval_id': ?discountApproval,
    if (pieces.isEmpty && lot != null) 'lot_id': lot!.id,
    if (returned) 'returned': true,
    'age_confirmed': ?ageConfirmed,
    'asked_minor': ?askedMinor,
  };
}
