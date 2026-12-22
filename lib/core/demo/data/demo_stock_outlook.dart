// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What moves the Demo's stock next, counted as the server counts it: what its purchase orders still bring or would
// order, and what its customers were promised, each line in the item's inventory unit.
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'demo_stock_ledger.dart';
import 'purchase_order_repository.dart';

/// What is left to deliver of one goods line of a customer order, in the line's own unit.
typedef DemoPromisedLine = ({String itemId, String unit, ExactQuantity left});

/// Reads the open goods lines of the business's customer orders.
typedef DemoPromisedGoods = Future<List<DemoPromisedLine>> Function();

/// The outlook of the items of [_ledger], from the business's purchase orders and what it promised. A business with
/// neither (a test's bare ledger) expects and owes nothing.
class DemoStockOutlook {
  DemoStockOutlook(this._ledger, {FakePurchaseOrderRepository? orders, DemoPromisedGoods? promised})
    : _orders = orders,
      _promised = promised;

  final DemoStockLedger _ledger;
  final FakePurchaseOrderRepository? _orders;
  final DemoPromisedGoods? _promised;

  static const _open = {PurchaseOrderState.sent, PurchaseOrderState.partlyReceived};

  /// The figures of item [itemId]; [allPlaces] when it has several reorder points, which its orders are shared by.
  Future<StockOutlook> of(String itemId, {required bool allPlaces}) async {
    var (onOrder, inDrafts, promised) = (ExactQuantity.zero, ExactQuantity.zero, ExactQuantity.zero);
    var unread = 0;
    // null: a line in a unit with no factor is counted as unread, never guessed
    ExactQuantity counted(String unit, ExactQuantity quantity) {
      final own = _ledger.itemOf(itemId)?.unit;
      if (unit.isEmpty || unit == own) return quantity;
      final converted = _ledger.inInventoryUnit(itemId, unit, quantity);
      if (converted == null) unread++;
      return converted ?? ExactQuantity.zero;
    }

    for (final o in _orders?.orders.toList() ?? const <PurchaseOrder>[]) {
      final draft = o.state == PurchaseOrderState.draft;
      if (!draft && !_open.contains(o.state)) continue;
      for (final l in o.lines.where((l) => l.serviceId == itemId)) {
        final left = l.ordered - l.receivedQuantity - l.rejectedQuantity;
        if (left.isZero || left.isNegative) continue;
        final quantity = counted(l.unit, left);
        draft ? inDrafts += quantity : onOrder += quantity;
      }
    }
    for (final l in await _promised?.call() ?? const <DemoPromisedLine>[]) {
      if (l.itemId == itemId && !l.left.isZero) promised += counted(l.unit, l.left);
    }
    return StockOutlook(onOrder: onOrder, inDrafts: inDrafts, promised: promised, unread: unread, allPlaces: allPlaces);
  }
}
