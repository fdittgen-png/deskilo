// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods a paid sale could not take from the stock. The card was already charged, so the sale stands; what the stock could
// not record is listed here until somebody counts the article at that place.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'optional_code_read.dart';

/// Why the stock could not record the goods of a paid sale.
enum GoodsToCountReason {
  notEnough('not_enough'),
  lot('lot'),
  piece('piece'),
  notKept('not_kept'),
  ledgerOff('ledger_off'),
  noPlace('no_place'),

  /// Refused for another cause.
  refused('refused'),

  /// A reason of a later server, which this app does not know.
  unknown('');

  const GoodsToCountReason(this.wire);

  final String wire;

  /// The reason the server names, or [unknown] for one this app does not know.
  static GoodsToCountReason of(String wire) => values.firstWhere((r) => r.wire == wire, orElse: () => unknown);
}

/// One article of a paid sale to be counted.
class GoodsToCount {
  const GoodsToCount({
    required this.id,
    required this.itemId,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.reason,
    required this.number,
    this.soldAt,
    this.variantId,
    this.lotId,
    this.lotCode,
    this.piece,
    this.locationId,
    this.locationName,
    this.broughtBack = false,
  });

  final String id;
  final String itemId;
  final String itemName;

  /// The exact quantity the stock is off by, as text, in [unit].
  final String quantity;
  final String unit;
  final GoodsToCountReason reason;

  /// The receipt the goods were sold on, and when.
  final String number;
  final DateTime? soldAt;
  final String? variantId;
  final String? lotId;
  final String? lotCode;
  final String? piece;

  /// Where to count; null when the business had no place for goods sold at the till.
  final String? locationId;
  final String? locationName;

  /// A returned container the stock could not take in, rather than goods sold.
  final bool broughtBack;

  factory GoodsToCount.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counter_goods_short');
    return GoodsToCount(
      id: r.string('id'),
      itemId: r.string('item_id'),
      itemName: r.string('item_name'),
      quantity: r.string('quantity'),
      unit: r.stringOr('unit'),
      reason: GoodsToCountReason.of(r.stringOr('reason')),
      number: r.stringOr('number'),
      soldAt: r.dateTimeOrNull('sold_at'),
      variantId: r.stringOrNull('variant_id'),
      lotId: r.stringOrNull('lot_id'),
      lotCode: r.codeOrNull('lot_code'),
      piece: r.codeOrNull('piece'),
      locationId: r.stringOrNull('location_id'),
      locationName: r.stringOrNull('location_name'),
      broughtBack: r.stringOr('direction') == 'back',
    );
  }
}

/// The goods to be counted on the server.
abstract interface class GoodsToCountPort {
  /// What paid sales could not take and nobody has counted since, the oldest sale first.
  Future<List<GoodsToCount>> goodsToCount(String workspaceId);
}
