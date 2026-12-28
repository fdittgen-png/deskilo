// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What goods put away from an order cost in the Demo, by the rule of the server (stock_lot_vat): goods taken in at the
// price of their order cost that price and the VAT the business cannot deduct. The approved bills of the order say how
// much of their amount before VAT that is; without one, the rate on the order does where the business deducts no VAT.
// The answer is worked out at each reading, so a bill that is withdrawn or credited in full leaves nothing behind.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/stock/domain/stock_trace.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// Goods put away at the price of the order [orderId]: the item, what that price makes for them before VAT, and the rate
/// on their order line.
typedef DemoOrderGoods = ({String movementId, String orderId, int lineNo, String itemId, int netMinor, double? ratePercent});

/// What [quantity] costs at [unitPriceMinor] each, in the money of the business: the order's own, or by [rate] from the
/// order's. Null when the rate cannot be read.
int? demoOrderPriceMinor(ExactQuantity quantity, int unitPriceMinor, {String? rate}) {
  final by = rate == null ? ExactQuantity.parse('1') : ExactQuantity.tryParse(rate).value;
  if (by == null) return null;
  final one = BigInt.from(10).pow(exactQuantityScale * 2);
  return _rounded(quantity.micro * by.micro * BigInt.from(unitPriceMinor), one).toInt();
}

/// The cost of the goods of one space of the Demo.
class DemoGoodsCost {
  const DemoGoodsCost({required this.goods, required this.documents, required this.orderOf, required this.deductsVat});

  /// The goods put away at the price of an order, the earliest first.
  final List<DemoOrderGoods> goods;

  /// The approved bills and credit notes of the space.
  final List<PurchaseDetail> documents;

  /// The order a bill was made for, by the id of the bill.
  final Map<String, String> orderOf;

  /// Whether the business takes VAT back at all.
  final bool deductsVat;

  /// The cost of the goods that came in as [movementId]; null when they were not put away at the price of an order.
  TraceCost? of(String movementId) {
    final at = goods.indexWhere((g) => g.movementId == movementId);
    if (at < 0) return null;
    final vat = _vat(at);
    return TraceCost(state: 'known', totalCostMinor: goods[at].netMinor + vat, vatMinor: vat);
  }

  /// The VAT inside the cost of the goods at [at]. The goods before them take theirs first, so that the parts of several
  /// lots add up to the VAT of the bill.
  int _vat(int at) {
    final mine = goods[at];
    final billed = _billed(mine);
    final (int vat, int net) told;
    if (billed.net > 0) {
      told = (billed.vat, billed.net);
    } else if (mine.ratePercent case final rate? when rate > 0 && !deductsVat) {
      told = ((rate * 100).round(), 10000);
    } else {
      return 0;
    }
    final before = goods
        .take(at)
        .where((g) => g.orderId == mine.orderId && g.itemId == mine.itemId && (billed.net > 0 || g.lineNo == mine.lineNo))
        .fold(0, (sum, g) => sum + g.netMinor);
    int part(int net) => _rounded(BigInt.from(net) * BigInt.from(told.$1), BigInt.from(told.$2)).toInt();
    return part(before + mine.netMinor) - part(before);
  }

  /// What the bills of the order of [g] say about its item: the VAT that cannot be deducted, and the amount before VAT.
  ({int vat, int net}) _billed(DemoOrderGoods g) {
    var vat = 0;
    var net = 0;
    for (final d in documents) {
      if (d.summary.kind != PurchaseKind.bill || orderOf[d.summary.id] != g.orderId || _creditedInFull(d)) continue;
      for (final l in d.lines) {
        final tax = l.taxCents;
        if (l.serviceId != g.itemId || tax == null || _advances.contains(l.purpose)) continue;
        // a bill that does not say what can be deducted tells nothing
        if (tax != 0 && l.recoverableTaxCents == null) continue;
        vat += tax - (l.recoverableTaxCents ?? 0);
        net += l.netCents ?? l.grossCents - tax;
      }
    }
    return (vat: vat, net: net);
  }

  /// Whether the credit notes of the bill [d], a withdrawal among them, take back all of it.
  bool _creditedInFull(PurchaseDetail d) =>
      documents
          .where((n) => n.summary.isCreditNote && n.originalDocumentId == d.summary.id)
          .fold(0, (sum, n) => sum + n.grossCents) >=
      d.grossCents;

  static const _advances = {PurchasePurpose.prepayment, PurchasePurpose.deposit};
}

/// [n] / [d] to a whole number, a half away from zero; both are positive or zero.
BigInt _rounded(BigInt n, BigInt d) => (n * BigInt.two + d) ~/ (d * BigInt.two);
