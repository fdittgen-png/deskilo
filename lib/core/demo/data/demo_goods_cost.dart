// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What goods put away from an order cost in the Demo, by the rule of the server (stock_lot_vat): goods taken in at the
// price of their order cost that price and the VAT the business cannot deduct. The approved bills of the order say how
// much of their amount before VAT that is; without one, the rate on the order does where the business deducts no VAT.
// The answer is worked out at each reading, so a bill that is withdrawn or credited in full leaves nothing behind.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchases/demo_purchases_domain.dart';

/// Goods put away at the price of the order [orderId]: the item, what that price makes for them, and of their order line
/// the [unit], its [unitPriceMinor] and the rate.
typedef DemoOrderGoods = ({
  String movementId,
  String orderId,
  int lineNo,
  String itemId,
  int netMinor,
  String unit,
  int unitPriceMinor,
  double? ratePercent,
});

/// What [quantity] costs at [unitPriceMinor] each, in the money of the business: the order's own, or by [rate] from the
/// order's. A price with VAT of [vatInPrice] percent in it counts without it: the VAT leaves the amount, in the one
/// rounding at the end. Null when the rate cannot be read.
int? demoOrderPriceMinor(ExactQuantity quantity, int unitPriceMinor, {String? rate, double vatInPrice = 0}) {
  final by = rate == null ? ExactQuantity.parse('1') : ExactQuantity.tryParse(rate).value;
  if (by == null) return null;
  final one = BigInt.from(10).pow(exactQuantityScale * 2);
  final hundred = ExactQuantity.parse('100').micro;
  final withVat = hundred + ExactQuantity.parse('$vatInPrice').micro;
  return _rounded(quantity.micro * by.micro * BigInt.from(unitPriceMinor) * hundred, one * withVat).toInt();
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

  /// The cost of the goods that came in as [movementId] and the VAT in it; null when they were not put away at the price
  /// of an order.
  ({int totalMinor, int vatMinor})? of(String movementId) {
    final mine = goods.where((g) => g.movementId == movementId).firstOrNull;
    if (mine == null) return null;
    final vat = _vat(mine);
    return (totalMinor: mine.netMinor + vat, vatMinor: vat);
  }

  /// The VAT inside the cost of [mine]. The goods before them take theirs first, so that the parts of several lots add up
  /// to the VAT of the bill.
  int _vat(DemoOrderGoods mine) {
    if (!_beforeVat(mine)) return 0;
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
        .takeWhile((g) => g.movementId != mine.movementId)
        .where((g) => g.orderId == mine.orderId && g.itemId == mine.itemId)
        .where((g) => (billed.net > 0 || g.lineNo == mine.lineNo) && _beforeVat(g))
        .fold(0, (sum, g) => sum + g.netMinor);
    int part(int net) => _rounded(BigInt.from(net) * BigInt.from(told.$1), BigInt.from(told.$2)).toInt();
    return part(before + mine.netMinor) - part(before);
  }

  /// Whether the price of [g] is one before VAT. A business that deducts none is asked for no rate and enters what it pays,
  /// tax included; such a price counts as one before VAT only where a bill has exactly it before VAT.
  bool _beforeVat(DemoOrderGoods g) =>
      g.ratePercent != null ||
      deductsVat ||
      _papers(g).any(
        (l) =>
            (l.unit.isEmpty || l.unit == g.unit) &&
            l.quantity > 0 &&
            (_net(l) / l.quantity).round() == g.unitPriceMinor,
      );

  /// What the bills of the order of [g] say about its item: the VAT that cannot be deducted, and the amount before VAT.
  ({int vat, int net}) _billed(DemoOrderGoods g) => _papers(g).fold(
    (vat: 0, net: 0),
    (sum, l) => (vat: sum.vat + l.taxCents! - (l.recoverableTaxCents ?? 0), net: sum.net + _net(l)),
  );

  /// The lines of the bills of the order of [g] that say something about its item. An advance, and a line that does not say
  /// what can be deducted, tell nothing.
  Iterable<PurchaseLine> _papers(DemoOrderGoods g) => [
    for (final d in documents)
      if (d.summary.kind == PurchaseKind.bill && orderOf[d.summary.id] == g.orderId && !_creditedInFull(d))
        for (final l in d.lines)
          if (l.serviceId == g.itemId &&
              l.taxCents != null &&
              !_advances.contains(l.purpose) &&
              (l.taxCents == 0 || l.recoverableTaxCents != null))
            l,
  ];

  /// The amount of [l] before VAT.
  int _net(PurchaseLine l) => l.netCents ?? l.grossCents - (l.taxCents ?? 0);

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
