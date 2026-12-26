// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What left on one delivery, lot by lot: the movements of the server put together for a person who reads the record or the
// note of a delivery.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import 'delivery_facts.dart';

/// What left of one lot, or the pieces that left without one.
class DeliveredLot {
  const DeliveredLot({required this.quantity, this.lot, this.expiresOn, this.tags = const [], this.unit = ''});

  /// The code of the lot; null for pieces kept without one.
  final String? lot;
  final DateTime? expiresOn;

  /// The codes of its pieces; empty for a lot that is not kept piece by piece.
  final List<String> tags;
  final ExactQuantity quantity;

  /// The unit the quantity is kept in, by its code.
  final String unit;
}

/// The lots and pieces of [goods] that left on the delivery [deliveryId]: each lot once, in the order the server names them.
/// A piece whose code the stock no longer knows, and that belongs to no lot, says nothing.
List<DeliveredLot> deliveredLots(Iterable<DeliveredGoods> goods, String deliveryId) {
  final lots = <(String?, DateTime?, bool), DeliveredLot>{};
  for (final g in goods) {
    if (g.deliveryId != deliveryId || (g.lot == null && g.tag == null)) continue;
    final key = (g.lot, g.expiresOn, g.tag != null);
    final before = lots[key];
    lots[key] = DeliveredLot(
      lot: g.lot,
      expiresOn: g.expiresOn,
      tags: [...?before?.tags, ?g.tag],
      quantity: (before?.quantity ?? ExactQuantity.zero) + g.quantity,
      unit: g.unit,
    );
  }
  return lots.values.toList();
}
