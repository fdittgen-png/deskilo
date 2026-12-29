// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a return of the Demo asks of the deliveries before goods go again on their order, as goods_may_go_again,
// goods_again_room and goods_again_whole answer it: whether the document still takes goods, how much the buyer did not
// accept, and which goods only go together.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../demo_sold_parts.dart' show DemoSoldGoods;
import 'demo_delivery_store.dart';
import 'demo_goods_delivery.dart';

/// What was told to a linked buyer of a line of the seller, and what it accepted of it; null where nobody told.
typedef DemoBuyerTold = ({ExactQuantity sent, ExactQuantity accepted})?;

/// The answers about goods that left with one movement of a delivery.
class DemoGoodsGoingAgain {
  const DemoGoodsGoingAgain(this._deliveries, this._store);

  final DemoGoodsDelivery _deliveries;
  final DemoDeliveryStore _store;

  /// The delivery and the line the goods of [movementId] first left on, however often they came back and went out since.
  ({String deliveryId, String lineId, DemoSoldGoods goods, String movementId})? _saleOf(String movementId) {
    final first = _store.firstLeft(movementId);
    final sale = _store.saleOf(first);
    if (sale == null) return null;
    return (deliveryId: sale.deliveryId, lineId: sale.lineId, goods: sale.goods, movementId: first);
  }

  /// Whether goods that lie here, how much [here] of each movement they first left with, can all be sent again on their
  /// deliveries: a closed order is opened for them, a cancelled document takes none, and neither goods the buyer accepted
  /// nor a part of a line whose pieces are named go again.
  bool mayOpen(Map<String, ExactQuantity> here) {
    final lines = <(String, String, String, String?), ExactQuantity>{};
    final first = <(String, String, String, String?), String>{};
    for (final MapEntry(key: id, value: quantity) in here.entries) {
      final sale = _saleOf(id);
      final document = sale == null ? null : _deliveries.openDocumentOf(sale.deliveryId);
      if (sale == null || document == null) return false;
      final of = sale.goods.movements.firstWhere((m) => m.movementId == sale.movementId);
      final key = (document, sale.lineId, of.itemId, of.variantId);
      lines[key] = (lines[key] ?? ExactQuantity.zero) + quantity;
      first[key] ??= id;
    }
    return lines.entries.every((l) {
      final id = first[l.key]!;
      if (room(id) case final room? when room < l.value) return false;
      final sale = _saleOf(id)!;
      final (:gone, :again) = _itemOf(sale.goods, sale.movementId);
      return together(id).isEmpty || l.value + again == gone;
    });
  }

  /// The document the goods of [movementId] first left on: the order behind it, or its invoice; null where it is cancelled or
  /// they left on no delivery.
  String? documentOf(String movementId) => switch (_saleOf(movementId)) {
    final sale? => _deliveries.openDocumentOf(sale.deliveryId),
    null => null,
  };

  /// Whether the goods of [movementId] left on a delivery whose document still takes goods.
  bool may(String movementId) => switch (_saleOf(movementId)) {
    final sale? => _deliveries.takesGoods(sale.deliveryId),
    null => false,
  };

  /// The movements that go again together with [movementId], because the document names the pieces of their line; empty
  /// where each goes for itself.
  Set<String> together(String movementId) => switch (_saleOf(movementId)) {
    final sale? when _deliveries.namesPieces(sale.deliveryId, sale.lineId) => {
      for (final m in sale.goods.movements) m.movementId,
    },
    _ => const {},
  };

  /// How much more of the goods of [movementId] may go again, in the unit of the stock: what was told as sent less what the
  /// buyer accepted and what already came back for that. Null where no buyer told what it accepted.
  ExactQuantity? room(String movementId) {
    final sale = _saleOf(movementId);
    if (sale == null) return null;
    final told = _deliveries.toldOf(sale.deliveryId, sale.lineId);
    final left = _deliveries.quantityOf(sale.deliveryId, sale.lineId);
    if (told == null || left.isZero) return null;
    final (:gone, :again) = _itemOf(sale.goods, sale.movementId);
    final open = told.sent - told.accepted - _deliveries.againBeside(sale.deliveryId, sale.lineId);
    final room = ExactQuantity.fromMicro(open.micro * gone.micro ~/ left.micro) - again;
    final part = room > ExactQuantity.zero && room < gone - again;
    return part && together(movementId).isNotEmpty ? ExactQuantity.zero : room;
  }

  /// How much of the item of [movementId] left on its line, and how much of that is back to go again.
  ({ExactQuantity gone, ExactQuantity again}) _itemOf(DemoSoldGoods goods, String movementId) {
    final of = goods.movements.firstWhere((m) => m.movementId == movementId);
    final same = goods.movements.where((m) => m.itemId == of.itemId && m.variantId == of.variantId);
    return (
      gone: same.fold(ExactQuantity.zero, (sum, m) => sum + m.quantity),
      again: same.fold(ExactQuantity.zero, (sum, m) => sum + _store.againOfMovement(m.movementId)),
    );
  }
}
