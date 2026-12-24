// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a quote or an order of a Demo business is estimated to earn, from its own stock, articles and documents, by the
// rules of the server's sales_contribution_v1. The Demo knows one cost per item, the registry's last one, so what left
// and what lies there cost the same; an item without it has no cost recorded.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'demo_order_supply.dart';
import 'demo_orders_domain.dart';
import 'demo_stock_registry.dart';
import 'demo_stock_reorder.dart';
import 'fake_customer_orders.dart';
import 'fake_customer_quotes.dart';
import 'quotes/demo_frozen_line.dart';
import 'quotes/demo_quotes_domain.dart';

/// What the estimate reads of the business's stock, and whether the person looking may see the kind of document and
/// what goods cost.
typedef DemoContributionStock = ({
  DemoOrderSupply supply,
  Future<List<DemoArticle>> Function() articles,
  bool Function(String supplierId) buysFrom,
  Future<void> seeded,
  bool Function() maySee,
});

/// The estimates of one Demo business; without a stock there is nothing to say.
class DemoSalesContribution implements SalesContributionReader {
  DemoSalesContribution(this._orders, this._quotes, this._stock);

  final FakeCustomerOrderRepository _orders;
  final FakeCustomerQuoteRepository _quotes;
  final DemoContributionStock? _stock;

  @override
  Future<SalesContribution?> contribution(String workspaceId, SalesContributionSource source, String id) async {
    final stock = _stock;
    if (stock == null) return null;
    if (!stock.maySee()) throw const OrderRefusal(OrderRefusalKind.notAllowed);
    await stock.seeded;
    final CustomerOrder? order;
    final List<StandaloneLine> lines;
    if (source == SalesContributionSource.quote) {
      final quote = await _quotes.quote(workspaceId, id);
      if (quote.status == QuoteStatus.cancelled) return null;
      lines = (quote.current ?? quote.draft)?.lines ?? const [];
      // the order made from a quote delivers the quote's goods
      order = switch (quote.order) {
        final made? when !made.cancelled => await _orders.orderById(workspaceId, made.id),
        _ => null,
      };
    } else {
      order = await _orders.orderById(workspaceId, id);
      if (!order.movesGoods || order.status == OrderStatus.cancelled) return null;
      lines = (order.status == OrderStatus.draft ? order.draft : order.current)?.lines ?? const [];
    }
    if (!lines.any((l) => l.supply == 'goods')) return null;
    final standing = order != null && order.status != OrderStatus.draft;
    final needs = standing ? _orders.goodsNeeds(workspaceId, order.id) : const <DemoGoodsNeed>[];
    return demoContribution(
      lines,
      stock,
      needs: needs,
      standing: standing,
      currency: _orders.currency,
      vatPercent: _orders.vatPercent,
    );
  }
}

/// The estimate of [lines] over [stock]. Once the order is [standing], [needs] says what is left to deliver of each
/// line, and none that nothing is.
Future<SalesContribution> demoContribution(
  List<StandaloneLine> lines,
  DemoContributionStock stock, {
  required List<DemoGoodsNeed> needs,
  required bool standing,
  required String currency,
  required int vatPercent,
}) async {
  final articles = await stock.articles();
  final sold = [for (final l in lines) _netOf(l, currency, vatPercent)];
  final net = sold.contains(null) ? null : sold.nonNulls.fold(0, (sum, n) => sum + n);
  final split = _DemoSplit(stock.supply, needs, standing: standing);
  final told = <SalesContributionLine>[];
  for (final (i, l) in lines.indexed) {
    final from = await split.of(l);
    told.add(from == null
        ? _uncounted(l, open: sold[i] == null)
        : _costed(l, from, _DemoItemCost.of(l, stock, articles, currency), stock, open: sold[i] == null));
  }
  final cost = told.expand((l) => l.parts).fold(0, (sum, p) => sum + p.costCents);
  final earned = net == null || told.any((l) => l.gap != null) ? null : net - cost;
  return SalesContribution(
    currency: currency,
    netCents: net,
    costCents: cost,
    contributionCents: earned,
    percent: earned == null || net == null || net == 0 ? null : (earned * 1000 / net).round() / 10,
    lines: told,
  );
}

/// Where the goods of a line come from, in the unit of the stock: what is gone, what is taken from the shelf, and what
/// is still to buy.
typedef _From = ({ExactQuantity gone, ExactQuantity taken, ExactQuantity buy});

/// Splits the goods of a document's lines, which share what lies free of an item in their order.
class _DemoSplit {
  _DemoSplit(this._supply, this._needs, {required this.standing});

  final DemoOrderSupply _supply;
  final List<DemoGoodsNeed> _needs;

  /// Whether the document's order stands: its promise is among the business's, and [_needs] says what it still owes.
  final bool standing;
  final _free = <String, ExactQuantity>{};

  /// Where the goods of [l] come from; null when they cannot be counted.
  Future<_From?> of(StandaloneLine l) async {
    final item = l.supply == 'goods' ? l.itemId : null;
    final ordered = ExactQuantity.tryParse(l.quantity).value;
    if (item == null || ordered == null) return null;
    final need = _supply.inStock(item, l.unitCode, ordered);
    if (need == null) return null;
    final left = _least(need, _supply.inStock(item, l.unitCode, _leftOf(l, ordered)) ?? need);
    // an earlier line of the same item takes first
    final there = _free[item] ??= await _supply.freeFor(item, _needs, promised: standing);
    final taken = _least(left, there);
    _free[item] = there - taken;
    return (gone: need - left, taken: taken, buy: left - taken);
  }

  /// What is left to deliver of [l], of which [ordered] was sold: all of it until an order stands.
  ExactQuantity _leftOf(StandaloneLine l, ExactQuantity ordered) {
    if (!standing) return ordered;
    if (_needs.isEmpty) return ExactQuantity.zero;
    return _needs.where((n) => n.lineId == l.lineId).firstOrNull?.left ?? ordered;
  }
}

/// What an item costs: [known] for one unit on the shelf, [price] for [each] of what its preferred article brings.
class _DemoItemCost {
  const _DemoItemCost._(this.known, this.price, this.each, this.missing);

  /// The cost of the item of [l] in [currency].
  factory _DemoItemCost.of(
    StandaloneLine l,
    DemoContributionStock stock,
    List<DemoArticle> articles,
    String currency,
  ) {
    final known = int.tryParse(DemoStockRegistry.catalogue[l.itemId]?.$3 ?? '');
    final article = articles
        .where((a) => a.itemId == l.itemId && DemoStockReorder.preferred.contains(a.id) && stock.buysFrom(a.supplierId))
        .where((a) => a.variantId == null || a.variantId == l.variantId)
        .firstOrNull;
    if (article == null) return _DemoItemCost._(known, null, null, ContributionGap.none);
    final one = ExactQuantity.parse('1');
    final each = article.inStockUnit ? one : stock.supply.inStock(article.itemId, article.unit, one);
    if (each == null) return _DemoItemCost._(known, null, null, ContributionGap.unit);
    // another currency is never read as an amount of this one
    final foreign = article.priceCents != null && article.currency != currency;
    return _DemoItemCost._(
      known,
      foreign ? null : article.priceCents,
      each,
      foreign ? ContributionGap.currency : ContributionGap.none,
    );
  }

  final int? known;
  final int? price;
  final ExactQuantity? each;

  /// Why what is bought has no cost, when it has none.
  final ContributionGap missing;
}

/// The line [l] whose goods cannot be counted, or that sells none.
SalesContributionLine _uncounted(StandaloneLine l, {required bool open}) => SalesContributionLine(
  lineId: l.lineId ?? '',
  description: l.description,
  unit: l.unitCode,
  gap: open
      ? ContributionGap.open
      : l.supply == 'goods' ? ContributionGap.unit : ContributionGap.none,
);

/// The line [l] with the [cost] of its goods [from] each place.
SalesContributionLine _costed(
  StandaloneLine l,
  _From from,
  _DemoItemCost cost,
  DemoContributionStock stock, {
  required bool open,
}) {
  final one = ExactQuantity.parse('1');
  final parts = [
    if (cost.known case final known?) ...[
      if (!from.gone.isZero) _part(ContributionPlace.delivered, from.gone, known, one),
      if (!from.taken.isZero) _part(ContributionPlace.stock, from.taken, known, one),
    ],
    if (cost.price case final price? when !from.buy.isZero) _part(ContributionPlace.supplier, from.buy, price, cost.each!),
  ];
  final without = parts.fold(from.gone + from.taken + from.buy, (rest, p) => rest - p.quantity);
  return SalesContributionLine(
    lineId: l.lineId ?? '',
    description: l.description,
    unit: stock.supply.unitOf(l.itemId!) ?? l.unitCode,
    parts: parts,
    withoutCost: without,
    gap: open ? ContributionGap.open : _gapOf(from, cost, without),
  );
}

/// Why [without] of a line has no cost; null when none is without. The shelf's missing cost is said first.
ContributionGap? _gapOf(_From from, _DemoItemCost cost, ExactQuantity without) {
  if (without.isZero) return null;
  final unrecorded = cost.known == null && !(from.gone + from.taken).isZero;
  return unrecorded ? ContributionGap.none : cost.missing;
}

/// [quantity] from [place] at [price] for every [per] of it, rounded half up to whole minor units.
ContributionPart _part(ContributionPlace place, ExactQuantity quantity, int price, ExactQuantity per) {
  int priced(ExactQuantity q) =>
      ((q.micro * BigInt.from(price) * BigInt.two + per.micro) ~/ (per.micro * BigInt.two)).toInt();
  return ContributionPart(
    place: place,
    quantity: quantity,
    unitCents: priced(ExactQuantity.parse('1')),
    costCents: priced(quantity),
  );
}

/// The net sale of [l] as the Demo's issuer freezes it; null while its quantity, price, unit or item is missing.
int? _netOf(StandaloneLine l, String currency, int vatPercent) {
  if (l.quantity.isEmpty || l.unitPrice.isEmpty || l.unitCode.isEmpty) return null;
  if (l.supply == 'goods' && l.itemId == null) return null;
  final frozen = demoFrozenLine(l, vatPercent: vatPercent, currency: currency);
  return int.parse(((frozen['commercial']! as Map)['amounts']! as Map)['net_minor']! as String);
}

ExactQuantity _least(ExactQuantity a, ExactQuantity b) => a < b ? a : b;
