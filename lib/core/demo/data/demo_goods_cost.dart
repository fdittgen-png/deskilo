// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What goods put away from an order cost in the Demo, by the rule of the server (stock_lot_vat): goods taken in at the
// price of their order cost that price and the VAT the business cannot deduct. The approved bills of the order say how
// much of their amount before VAT that is; without one, the rate on the order does where the business deducts no VAT.
// A credit note for the price of the goods lowers that price as far as it goes below the one of the order
// (demo_price_credits.dart), and the VAT is that of the price that is left. The answer is worked out at each reading, so a
// bill that is withdrawn or credited in full, and a credit note taken back, leave nothing behind.
import 'dart:math' show max;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'demo_price_credits.dart';
import 'purchases/demo_purchases_domain.dart';

/// Goods put away at the price of the order [orderId]: the item and its lot where it is kept by lots, their [quantity], what
/// that price makes for them in the money of the business and, as [orderMinor], in that of the order, and of their order line
/// the [unit], its [unitPriceMinor] and the rate.
typedef DemoOrderGoods = ({
  String movementId,
  String orderId,
  int lineNo,
  String itemId,
  String? lotId,
  ExactQuantity quantity,
  int netMinor,
  int orderMinor,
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
  const DemoGoodsCost({
    required this.goods,
    required this.documents,
    required this.orderOf,
    required this.deductsVat,
    required this.sentBack,
  });

  /// The goods put away at the price of an order, the earliest first.
  final List<DemoOrderGoods> goods;

  /// The approved bills and credit notes of the space.
  final List<PurchaseDetail> documents;

  /// The order a bill was made for, by the id of the bill.
  final Map<String, String> orderOf;

  /// Whether the business takes VAT back at all.
  final bool deductsVat;

  /// How many of the goods that came in by a movement went back to the supplier.
  final ExactQuantity Function(String movementId) sentBack;

  /// The cost of the goods that came in as [movementId] and the VAT in it; null when they were not put away at the price
  /// of an order.
  ({int totalMinor, int vatMinor})? of(String movementId) {
    final mine = goods.where((g) => g.movementId == movementId).firstOrNull;
    if (mine == null) return null;
    final vat = _vat(mine);
    return (totalMinor: _net0(mine) + vat, vatMinor: vat);
  }

  /// What the credit note [noteId] did to the goods of its order: how much less those on hand are worth and those sold or
  /// used cost, [onHand] being the part of some goods still there, and how much of it only took back what the bill charged above the
  /// order. Null for a note that corrects no price of an item.
  CreditedGoods? creditedGoodsOf(String noteId, double Function(DemoOrderGoods goods) onHand) {
    final note = documents
        .where((d) => d.summary.id == noteId && d.summary.kind == PurchaseKind.creditNote)
        .firstOrNull;
    final items = {for (final l in note?.lines ?? const <PurchaseLine>[]) if (l.priceOnly) ?l.serviceId};
    if (note == null || items.isEmpty) return null;
    var (here, all, above) = (0.0, 0.0, 0.0);
    for (final item in items) {
      final mine = [for (final g in goods) if (g.itemId == item && g.orderId == orderOf[note.originalDocumentId]) g];
      if (mine.isEmpty) continue;
      final credits = _credits(mine.first);
      final whole = credits.fold(BigInt.zero, (s, c) => s + c.lowers);
      final own = credits.where((c) => c.noteId == noteId).firstOrNull;
      if (own == null) continue;
      final share = whole == BigInt.zero ? 0.0 : own.lowers / whole;
      above += own.aboveOrderCents;
      // goods sent back to the supplier are neither there nor sold
      double kept(DemoOrderGoods g) => max(onHand(g), 1 - sentBack(g.movementId).micro / g.quantity.micro);
      all += mine.fold(0.0, (s, g) => s - _priceChange(g) * kept(g)) * share;
      here += mine.fold(0.0, (s, g) => s - _priceChange(g) * onHand(g)) * share;
    }
    return (onHandMinor: here.round(), goneMinor: all.round() - here.round(), aboveOrderCents: above.round());
  }

  /// The goods of the item and the order of [g], the earliest first.
  Iterable<DemoOrderGoods> _alike(DemoOrderGoods g) =>
      goods.where((o) => o.orderId == g.orderId && o.itemId == g.itemId);

  /// The credits of the price of the goods of [g].
  List<DemoPriceCredit> _credits(DemoOrderGoods g) => demoPriceCredits(
    _alike(g).toList(),
    bills: documents.where((d) => d.summary.kind == PurchaseKind.bill && orderOf[d.summary.id] == g.orderId),
    documents: documents,
    ofNet: _alike(g).every(_beforeVat),
    sentBack: sentBack,
  );

  /// How much credit notes changed what [mine] cost before VAT: below zero, or nothing. The goods before them take theirs
  /// first, so that the parts of several lots add up to the credit.
  int _priceChange(DemoOrderGoods mine) {
    final credits = _credits(mine);
    if (credits.isEmpty) return 0;
    final lowers = credits.fold(BigInt.zero, (s, c) => s + c.lowers);
    final before = _alike(mine).takeWhile((g) => g.movementId != mine.movementId).fold(0, (sum, g) => sum + g.netMinor);
    int part(int net) => _rounded(BigInt.from(net) * lowers, credits.first.base).toInt();
    return part(before) - part(before + mine.netMinor);
  }

  /// What [g] cost before VAT once their price was credited.
  int _net0(DemoOrderGoods g) => g.netMinor + _priceChange(g);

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
        .fold(0, (sum, g) => sum + _net0(g));
    int part(int net) => _rounded(BigInt.from(net) * BigInt.from(told.$1), BigInt.from(told.$2)).toInt();
    return part(before + _net0(mine)) - part(before);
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

  /// What the bills of the order of [g], less what was credited of their price, say about its item: the VAT that cannot be
  /// deducted, and the amount before VAT.
  ({int vat, int net}) _billed(DemoOrderGoods g) {
    ({int vat, int net}) sum(Iterable<PurchaseLine> lines) => lines.fold(
      (vat: 0, net: 0),
      (sum, l) => (vat: sum.vat + l.taxCents! - (l.recoverableTaxCents ?? 0), net: sum.net + _net(l)),
    );
    final papers = sum(_papers(g));
    if (papers.net == 0) return papers;
    final bills = {for (final d in _billsOf(g)) if (d.lines.any((l) => _speaks(l, g))) d.summary.id};
    final credited = sum([
      for (final n in documents)
        if (n.summary.kind == PurchaseKind.creditNote && bills.contains(n.originalDocumentId))
          for (final l in n.lines)
            if (l.priceOnly && _speaks(l, g)) l,
    ]);
    return (vat: papers.vat - credited.vat, net: papers.net - credited.net);
  }

  /// The bills of the order of [g] that were not credited in full.
  Iterable<PurchaseDetail> _billsOf(DemoOrderGoods g) =>
      documents.where((d) =>
          d.summary.kind == PurchaseKind.bill && orderOf[d.summary.id] == g.orderId && !_creditedInFull(d));

  /// The lines of the bills of the order of [g] that say something about its item.
  Iterable<PurchaseLine> _papers(DemoOrderGoods g) => [
    for (final d in _billsOf(g))
      for (final l in d.lines)
        if (_speaks(l, g)) l,
  ];

  /// Whether [l] says something about the item of [g]. An advance, and a line that does not say what can be deducted, tell
  /// nothing.
  static bool _speaks(PurchaseLine l, DemoOrderGoods g) =>
      l.serviceId == g.itemId &&
      l.taxCents != null &&
      !_advances.contains(l.purpose) &&
      (l.taxCents == 0 || l.recoverableTaxCents != null);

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
