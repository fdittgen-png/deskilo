// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an order of a Demo business still needs and who can bring it, from its own ledger, purchase orders, promises and
// articles, by the rules of the server's order_supply_v1.
import 'package:deskilo/features/money/domain/order_supply.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../time/calendar_days.dart';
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

/// The supply of the orders of one Demo business.
class DemoOrderSupply {
  DemoOrderSupply(this._workspaceId, this._ledger, this._config, this._purchases, this._promises, this._today);

  final String _workspaceId;
  final DemoStockLedger _ledger;
  final StockConfigCommands _config;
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
    final outlook = DemoStockOutlook(_ledger, orders: _purchases, promised: _promises);
    // what the lines before took of each item: from the shelf and from what is on its way
    final shelf = <String, ExactQuantity>{};
    final way = <String, ExactQuantity>{};
    final lines = <OrderSupplyLine>[];
    for (final n in needs) {
      final item = n.itemId;
      final need = item == null ? null : _inStock(item, n.unit, n.left);
      final own = [
        if (item != null)
          for (final o in needs)
            if (o.itemId == item) _inStock(item, o.unit, o.left),
      ];
      final figures = item == null ? null : await outlook.of(item, allPlaces: true);
      // one line of the item that cannot be read leaves what it takes unknown to the others
      final blind = figures == null || own.contains(null) || figures.unread > _unreadDrafts(item!);
      if (item == null || need == null || blind) {
        lines.add(
          OrderSupplyLine(lineId: n.lineId, itemId: item, variantId: n.variantId, unit: n.unit ?? '', left: n.left),
        );
        continue;
      }
      if (!shelf.containsKey(item)) {
        var others = figures.promised;
        // the promises hold this very order once it is confirmed
        if (promised) others = own.fold(others, (sum, q) => sum - q!);
        final free = _held(item) - others;
        shelf[item] = _atLeastZero(free);
        // below zero, it is what the other orders still take of the goods on their way
        way[item] = _atLeastZero(free.isNegative ? figures.onOrder + free : figures.onOrder);
      }
      final available = _least(need, shelf[item]!);
      final coming = _least(need - available, way[item]!);
      shelf[item] = shelf[item]! - available;
      way[item] = way[item]! - coming;
      final needed = need - available - coming;
      lines.add(
        OrderSupplyLine(
          lineId: n.lineId,
          itemId: item,
          variantId: n.variantId,
          unit: _ledger.itemOf(item)?.unit ?? n.unit ?? '',
          left: need,
          available: available,
          onOrder: coming,
          expectedOn: coming.isZero ? null : _expectedOn(item),
          needed: needed,
          offers: buys && !needed.isZero ? await _offers(item, n, needed) : null,
        ),
      );
    }
    return OrderSupply(orderId: orderId, lines: lines);
  }

  /// [quantity] of [item] in its stock unit; null when [unit] cannot be read.
  ExactQuantity? _inStock(String item, String? unit, ExactQuantity quantity) =>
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

  /// The lines of purchase drafts for [item] in a unit that cannot be read: no draft counts, so they hide no figure.
  int _unreadDrafts(String item) => _purchases.openLines
      .where((l) => l.draft && l.itemId == item && _inStock(item, l.unit, l.left) == null)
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
    final names = {for (final s in await _config.suppliers(_workspaceId)) s.id: s.name};
    final offers = [
      for (final m in await _config.mappings(_workspaceId))
        if (m.active && m.itemId == item && names.containsKey(m.supplierId))
          if (need.variantId == null || m.variantId == null || m.variantId == need.variantId)
            _offer(m, names[m.supplierId]!, need, needed),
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

  /// What the article [m] of [supplier] brings of [needed].
  SupplyOffer _offer(SupplierItemMapping m, String supplier, DemoGoodsNeed need, ExactQuantity needed) {
    final quantity = demoBought(
      _inPurchaseUnits(m, needed),
      minimum: m.terms.minOrderQuantity,
      multiple: m.terms.orderMultiple,
    );
    final today = _today();
    final arrives = m.terms.leadDays == null
        ? null
        : addCalendarDays(DateTime(today.year, today.month, today.day), m.terms.leadDays!);
    final price = m.terms.netPriceCents;
    return SupplyOffer(
      mappingId: m.id,
      supplierId: m.supplierId,
      supplierName: supplier,
      articleRef: m.articleRef,
      preferred: DemoStockReorder.preferred.contains(m.id),
      quantity: quantity,
      purchaseUnit: m.purchaseUnit ?? _ledger.itemOf(m.itemId)?.unit ?? '',
      unitPriceCents: price,
      totalCents: price == null ? null : _total(quantity, price),
      currency: price == null ? null : m.terms.priceCurrency,
      arrivesOn: arrives,
      daysLate: arrives == null || need.wantedOn == null ? null : _daysBetween(need.wantedOn!, arrives),
    );
  }

  /// [needed] in whole purchase units of [m]; as it is when the article is bought in the stock unit.
  ExactQuantity _inPurchaseUnits(SupplierItemMapping m, ExactQuantity needed) {
    final one = ExactQuantity.parse('1');
    final each = m.purchaseUnit == null ? null : _inStock(m.itemId, m.purchaseUnit, one);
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

  static ExactQuantity _least(ExactQuantity a, ExactQuantity b) => a < b ? a : b;
  static ExactQuantity _atLeastZero(ExactQuantity a) => a.isNegative ? ExactQuantity.zero : a;
}
