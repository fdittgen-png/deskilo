// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier's credit note for a price did to the goods of its order in the Demo, as its page says it
// (purchase_credit_goods_json): how much less the goods still there are worth, and how much less those gone cost.
import 'demo_goods_cost.dart';
import 'demo_stock_ledger.dart';
import 'demo_stock_receiving_commands.dart';
import 'purchase_order_repository.dart';
import 'purchase_repository.dart';
import 'purchases/demo_purchases_domain.dart';

/// What the applied note [noteId] of [purchases] did to the goods that [receiving] put away from [orders] into [ledger]; null
/// for a note that corrects no price. Goods that are kept without lots count as gone only once fewer are there than came.
Future<CreditedGoods?> demoCreditedGoods(
  String noteId, {
  required DemoStockReceivingCommands receiving,
  required DemoStockLedger ledger,
  required FakePurchaseOrderRepository orders,
  required FakePurchaseRepository purchases,
  required bool deductsVat,
}) async {
  BigInt sum(Iterable<BigInt> parts) => parts.fold(BigInt.zero, (a, b) => a + b);
  final goods = receiving.atOrderPrice;
  final there = {for (final item in {for (final g in goods) g.itemId}) item: await ledger.onHand(itemId: item)};
  final came = {for (final m in ledger.movements) m.id: m.quantity.micro};
  double part(DemoOrderGoods of) {
    final all = sum([for (final g in goods) if (g.itemId == of.itemId && g.lotId == of.lotId) ?came[g.movementId]]);
    final here = sum([
      for (final r in there[of.itemId]!)
        if (of.lotId == null || r.lotId == of.lotId) r.quantity.micro,
    ]);
    if (all <= BigInt.zero || here <= BigInt.zero) return 0;
    return here >= all ? 1 : here / all;
  }

  return DemoGoodsCost(
    goods: goods,
    documents: purchases.approvedDocuments(),
    orderOf: orders.billOrders,
    deductsVat: deductsVat,
    sentBack: ledger.reversedOf,
  ).creditedGoodsOf(noteId, part);
}
