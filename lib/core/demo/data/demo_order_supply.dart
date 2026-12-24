// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an order of a Demo business still needs and who can bring it, from its own ledger, purchase orders, promises and
// articles, by the rules of the server's order_supply_v1.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../time/calendar_days.dart';
import 'demo_orders_domain.dart' show OrderSupply, OrderSupplyLine, SupplyOffer;
import 'demo_stock_config_commands.dart';
import 'demo_stock_ledger.dart';
import 'demo_stock_reorder.dart';
import 'purchase_order_repository.dart';

/// A goods line of an order with what is left to deliver of it, in the line's own [unit] (null: the item's).
typedef DemoGoodsNeed = ({
  String lineId,
  String? itemId,
  String? variantId,
  String? unit,
  ExactQuantity left,
  DateTime? wantedOn,
});

/// Answers what the goods [needs] of the order [orderId] lack; [promised] when the business already owes them.
typedef DemoSupplyOf =
    Future<OrderSupply> Function(String orderId, List<DemoGoodsNeed> needs, {required bool promised});

/// What the lines of one order may still take of an item: from the shelf, from what is on its way, and of what is needed
/// beyond that from the purchase drafts.
class _Pool {
  _Pool(this.shelf, this.way, this.drafts);

  ExactQuantity shelf;
  ExactQuantity way;
  ExactQuantity drafts;

  /// Takes up to [need], first from the shelf: an earlier line of the order takes before a later one. What the drafts
  /// hold is a part of what is needed.
  ({ExactQuantity available, ExactQuantity coming, ExactQuantity needed, ExactQuantity drafted}) take(
    ExactQuantity need,
  ) {
    final available = _least(need, shelf);
    final coming = _least(need - available, way);
    shelf -= available;
    way -= coming;
    final needed = need - available - coming;
    final drafted = _least(needed, drafts);
    drafts -= drafted;
    return (available: available, coming: coming, needed: needed, drafted: drafted);
  }

  static ExactQuantity _least(ExactQuantity a, ExactQuantity b) => a < b ? a : b;
}

/// The supply of the orders of one Demo business.
class DemoOrderSupply {
  DemoOrderSupply(this._ledger, this._config, this._reorder, this._purchases, this._promises, this._today);

  final DemoStockLedger _ledger;
  final DemoStockConfigCommands _config;

  /// Where the articles are read, as the purchase drafts read them.
  final DemoStockReorder _reorder;
  final FakePurchaseOrderRepository _purchases;
  final DemoPromisedGoods _promises;
  final DateTime Function() _today;

  /// What [needs] lack, line by line; the offers only when the reader [buys].
  Future<OrderSupply> of(
    String orderId,
    List<DemoGoodsNeed> needs, {
    required bool promised,
    required bool buys,
  }) async {
    final pools = <String, _Pool?>{};
    for (final item in {for (final n in needs) ?n.itemId}) {
      pools[item] = await _poolOf(item, [for (final n in needs) if (n.itemId == item) n], promised: promised);
    }
    final lines = [for (final n in needs) await _lineOf(n, pools[n.itemId], buys: buys)];
    final needed = {for (final l in lines) if (l.lacks) l.itemId};
    return OrderSupply(orderId: orderId, draftId: _draftOf(needed), lines: lines);
  }

  /// The one purchase draft that holds something of [items]; null when none does, or several do.
  String? _draftOf(Set<String?> items) {
    final drafts = {
      for (final l in _purchases.openLines)
        if (l.draft && items.contains(l.itemId) && inStock(l.itemId, l.unit, l.left) != null) l.orderId,
    };
    return drafts.length == 1 ? drafts.single : null;
  }

  /// What the lines [own] of the order may take of [item]; null when a line of the item, theirs or another order's,
  /// is in a unit that cannot be read.
  Future<_Pool?> _poolOf(String item, List<DemoGoodsNeed> own, {required bool promised}) async {
    final outlook = await DemoStockOutlook(_ledger, orders: _purchases, promised: _promises).of(item, allPlaces: true);
    if (outlook.unread > _unreadDrafts(item)) return null;
    var others = outlook.promised;
    for (final n in own) {
      final need = inStock(item, n.unit, n.left);
      if (need == null) return null;
      // the promises hold this very order once it is confirmed
      if (promised) others -= need;
    }
    final free = _held(item) - others;
    // below zero, it is what the other orders still take of the goods on their way
    final way = free.isNegative ? outlook.onOrder + free : outlook.onOrder;
    return _Pool(_atLeastZero(free), _atLeastZero(way), outlook.inDrafts);
  }

  /// What lies free of [item] for the lines [own] of one document: what the real places hold less what other orders were
  /// promised, never below zero. The promises hold [own] too once the order is confirmed ([promised]).
  Future<ExactQuantity> freeFor(String item, List<DemoGoodsNeed> own, {required bool promised}) async {
    final outlook = DemoStockOutlook(_ledger, orders: _purchases, promised: _promises);
    var others = (await outlook.of(item, allPlaces: true)).promised;
    for (final n in own) {
      if (promised && n.itemId == item) others -= inStock(item, n.unit, n.left) ?? ExactQuantity.zero;
    }
    return _atLeastZero(_held(item) - others);
  }

  /// The unit [item] is counted in; null for an item the ledger does not know.
  String? unitOf(String item) => _ledger.itemOf(item)?.unit;

  /// The line [n] with its part of [pool]; without one, only what is left of it is told, in its own unit.
  Future<OrderSupplyLine> _lineOf(DemoGoodsNeed n, _Pool? pool, {required bool buys}) async {
    final item = n.itemId;
    final need = item == null ? null : inStock(item, n.unit, n.left);
    if (item == null || need == null || pool == null) {
      return OrderSupplyLine(lineId: n.lineId, itemId: item, variantId: n.variantId, unit: n.unit ?? '', left: n.left);
    }
    final (:available, :coming, :needed, :drafted) = pool.take(need);
    final toOrder = needed - drafted;
    return OrderSupplyLine(
      lineId: n.lineId,
      itemId: item,
      variantId: n.variantId,
      unit: _ledger.itemOf(item)?.unit ?? n.unit ?? '',
      left: need,
      available: available,
      onOrder: coming,
      expectedOn: coming.isZero ? null : _expectedOn(item),
      needed: needed,
      inDrafts: drafted,
      offers: buys && !toOrder.isZero ? await _offers(item, n, toOrder) : null,
    );
  }

  /// [quantity] of [item] in its stock unit; null when [unit] cannot be read.
  ExactQuantity? inStock(String item, String? unit, ExactQuantity quantity) =>
      unit == null || unit.isEmpty || unit == _ledger.itemOf(item)?.unit
      ? quantity
      : _ledger.inInventoryUnit(item, unit, quantity);

  /// What the real places of the business hold of [item]: nothing at a supplier or a customer, on the road or lost.
  ExactQuantity _held(String item) {
    final places = _ledger.core.places;
    var held = ExactQuantity.zero;
    for (final r in _ledger.core.onHand(itemId: item)) {
      final place = places[r.locationId];
      if (place != null && !place.virtual && place.kind != 'in_transit') held += r.quantity;
    }
    return held;
  }

  /// The lines of purchase drafts for [item] in a unit that cannot be read: they add nothing and hide no figure.
  int _unreadDrafts(String item) => _purchases.openLines
      .where((l) => l.draft && l.itemId == item && inStock(item, l.unit, l.left) == null)
      .length;

  /// The earliest day of what is on order of [item]; null when no order names one.
  DateTime? _expectedOn(String item) {
    DateTime? first;
    for (final l in _purchases.openLines) {
      if (l.draft || l.itemId != item) continue;
      if (l.expectedOn case final day? when first == null || day.isBefore(first)) first = day;
    }
    return first;
  }

  /// What the recorded articles of [item] bring of [needed]: the preferred first, then by the day, unknown last, and by
  /// the supplier's name.
  Future<List<SupplyOffer>> _offers(String item, DemoGoodsNeed need, ExactQuantity needed) async {
    final offers = [
      for (final a in await _reorder.articles())
        if (a.itemId == item && _config.buysFrom(a.supplierId))
          if (need.variantId == null || a.variantId == null || a.variantId == need.variantId) _offer(a, need, needed),
    ];
    return offers..sort((a, b) {
      if (a.preferred != b.preferred) return a.preferred ? -1 : 1;
      final byDay = switch ((a.arrivesOn, b.arrivesOn)) {
        (final x?, final y?) => x.compareTo(y),
        (null, null) => 0,
        (null, _) => 1,
        (_, null) => -1,
      };
      return byDay != 0 ? byDay : a.supplierName.compareTo(b.supplierName);
    });
  }

  /// What the article [a] brings of [needed].
  SupplyOffer _offer(DemoArticle a, DemoGoodsNeed need, ExactQuantity needed) {
    final quantity = demoBought(_inPurchaseUnits(a, needed), minimum: a.minimum, multiple: a.multiple);
    final today = _today();
    final arrives = a.leadDays == null
        ? null
        : addCalendarDays(DateTime(today.year, today.month, today.day), a.leadDays!);
    final price = a.priceCents;
    return SupplyOffer(
      mappingId: a.id,
      supplierId: a.supplierId,
      supplierName: a.supplierName,
      articleRef: a.ref,
      preferred: DemoStockReorder.preferred.contains(a.id),
      quantity: quantity,
      purchaseUnit: a.unit,
      unitPriceCents: price,
      totalCents: price == null ? null : _total(quantity, price),
      currency: price == null ? null : a.currency,
      arrivesOn: arrives,
      daysLate: arrives == null || need.wantedOn == null ? null : _daysBetween(need.wantedOn!, arrives),
    );
  }

  /// [needed] in whole purchase units of [a]; as it is when the article is bought in the stock unit.
  ExactQuantity _inPurchaseUnits(DemoArticle a, ExactQuantity needed) {
    final one = ExactQuantity.parse('1');
    final each = a.inStockUnit ? null : inStock(a.itemId, a.unit, one);
    if (each == null) return needed;
    final whole = (needed.micro + each.micro - BigInt.one) ~/ each.micro;
    return ExactQuantity.fromMicro(whole * one.micro);
  }

  /// The price of [quantity] at [price] each, rounded half up to a whole minor unit.
  static int _total(ExactQuantity quantity, int price) {
    final unit = ExactQuantity.parse('1').micro;
    return ((quantity.micro * BigInt.from(price) * BigInt.two + unit) ~/ (unit * BigInt.two)).toInt();
  }

  /// The calendar days from [from] to [to], whatever the clock did in between.
  static int _daysBetween(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  static ExactQuantity _atLeastZero(ExactQuantity a) => a.isNegative ? ExactQuantity.zero : a;
}
