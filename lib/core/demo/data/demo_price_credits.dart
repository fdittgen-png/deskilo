// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a credit note for a price does to the goods of its order in the Demo, by the rule of the server
// (stock_price_credits): goods put away at the price of their order never held what the bill charged above it, so a credit
// takes that back first, and only what goes below the price of the order lowers them. It is shared by the piece over what was
// billed and not credited, or over what arrived and was not sent back where that is more; those sold have their part like those there.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import 'demo_goods_cost.dart';
import 'purchases/demo_purchases_domain.dart';

/// One credit note for a price: all it takes off, and what of that only took back what the bill charged above the order. The
/// goods lose [lowers] of [base], two numbers of which only the proportion says something.
typedef DemoPriceCredit = ({String noteId, int creditedCents, double aboveOrderCents, BigInt lowers, BigInt base});

/// What the credit notes among [documents] take off the price of [goods], all of one item of one order, note after note.
/// [bills] are the bills of that order, [sentBack] how many of the goods that came in by a movement went back to the
/// supplier; [ofNet] says whether the price of the order is one before VAT.
List<DemoPriceCredit> demoPriceCredits(
  List<DemoOrderGoods> goods, {
  required Iterable<PurchaseDetail> bills,
  required List<PurchaseDetail> documents,
  required bool ofNet,
  required ExactQuantity Function(String movementId) sentBack,
}) {
  final (itemId, unit) = (goods.first.itemId, goods.first.unit);
  final billIds = {for (final b in bills) b.summary.id};
  final notes = [
    for (final d in documents)
      if (d.summary.kind == PurchaseKind.creditNote && billIds.contains(d.originalDocumentId)) d,
  ];
  Iterable<PurchaseLine> of(PurchaseDetail d) => d.lines.where(
    (l) => l.serviceId == itemId && l.purpose != PurchasePurpose.prepayment && l.purpose != PurchasePurpose.deposit,
  );
  int amount(PurchaseLine l) => ofNet
      ? l.netCents ?? l.grossCents - (l.taxCents ?? 0)
      : l.grossCents - (l.recoverableTaxCents ?? 0);
  final billed = [for (final b in bills) ...of(b)];
  final returned = [for (final n in notes) ...of(n).where((l) => !l.priceOnly)];
  // a line in another unit than the order cannot be counted with its pieces
  if ([...billed, ...returned].any((l) => l.unit.isNotEmpty && l.unit != unit)) return const [];
  final charged = _sum(billed.map(_pieces)) - _sum(returned.map(_pieces));
  final arrived = _sum([for (final g in goods) g.quantity.micro]);
  final worth = BigInt.from(goods.fold(0, (s, g) => s + g.orderMinor));
  if (charged <= BigInt.zero || worth <= BigInt.zero || arrived <= BigInt.zero) return const [];
  final paid = billed.fold(0, (s, l) => s + amount(l)) - returned.fold(0, (s, l) => s + amount(l));
  // every amount below is a multiple of the pieces that arrived: the price of one is their worth by them
  final above = BigInt.from(paid) * arrived - worth * charged;
  BigInt lowered(int credited) {
    final whole = BigInt.from(credited) * arrived;
    final rest = whole - above;
    return rest.isNegative ? BigInt.zero : (rest > whole ? whole : rest);
  }

  // a piece credited because it never came is none of those that arrived
  final back = _sum([for (final g in goods) sentBack(g.movementId).micro]);
  final base = worth * _larger(charged, arrived - back);
  final out = <DemoPriceCredit>[];
  var upto = 0;
  for (final n in notes) {
    final credited = of(n).where((l) => l.priceOnly).fold(0, (s, l) => s + amount(l));
    if (credited == 0) continue;
    final lowers = lowered(upto + credited) - lowered(upto);
    out.add((
      noteId: n.summary.id,
      creditedCents: credited,
      aboveOrderCents: credited - lowers / arrived,
      lowers: lowers,
      base: base,
    ));
    upto += credited;
  }
  return out;
}

BigInt _pieces(PurchaseLine l) => ExactQuantity.tryParse('${l.quantity}').value?.micro ?? BigInt.zero;

BigInt _sum(Iterable<BigInt> parts) => parts.fold(BigInt.zero, (a, b) => a + b);

BigInt _larger(BigInt a, BigInt b) => a > b ? a : b;
