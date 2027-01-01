// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4294 (G8, client) -- the Demo's reorder points and what they say, for the reference business:
// two shop items below their point at the store site (the beans and the syrup), the mugs and the
// milk above theirs. "Low" is read from the ONE Demo ledger, so a delivery put away or a movement
// made on the Transfers page lifts or lowers it; the replenishment list groups what is low by the
// supplier whose article is preferred (the beans), and the syrup has none ("no supplier chosen").
// What is on its way and what was promised are read from the business's own orders (DemoStockOutlook). A draft is
// saved among its purchase orders, once per request, at the article's price: nothing is ordered or sent.
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_ledger_rules.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'demo_stock_ids.dart';
import 'demo_stock_ledger.dart';
import 'purchase_order_repository.dart';

/// Reads the open goods lines of the business's customer orders.
typedef DemoPromisedGoods = Future<List<DemoPromisedLine>> Function();

/// The outlook of the items of [_ledger], from the business's purchase orders and what it promised, each line in the
/// item's inventory unit. A business with neither (a test's bare ledger) expects and owes nothing.
class DemoStockOutlook {
  DemoStockOutlook(this._ledger, {this._orders, this._promised});

  final DemoStockLedger _ledger;
  final FakePurchaseOrderRepository? _orders;
  final DemoPromisedGoods? _promised;

  /// The figures of item [itemId]; [allPlaces] when it has several reorder points, which its orders are shared by.
  Future<StockOutlook> of(String itemId, {required bool allPlaces}) async {
    var (onOrder, inDrafts, promised) = (ExactQuantity.zero, ExactQuantity.zero, ExactQuantity.zero);
    var unread = 0;
    ExactQuantity counted(String unit, ExactQuantity quantity) {
      if (unit.isEmpty || unit == _ledger.itemOf(itemId)?.unit) return quantity;
      final converted = _ledger.inInventoryUnit(itemId, unit, quantity);
      // a unit with no factor: said to be unread, never guessed
      if (converted == null) unread++;
      return converted ?? ExactQuantity.zero;
    }

    for (final l in _orders?.openLines ?? const <DemoOpenOrderLine>[]) {
      if (l.itemId != itemId) continue;
      final quantity = counted(l.unit, l.left);
      l.draft ? inDrafts += quantity : onOrder += quantity;
    }
    for (final l in await _promised?.call() ?? const <DemoPromisedLine>[]) {
      if (l.itemId == itemId && !l.left.isZero) promised += counted(l.unit, l.left);
    }
    return StockOutlook(onOrder: onOrder, inDrafts: inDrafts, promised: promised, unread: unread, allPlaces: allPlaces);
  }
}

/// What is bought when [quantity] is needed: at least [minimum], then up to the next whole [multiple], as the server
/// does.
ExactQuantity demoBought(ExactQuantity quantity, {double? minimum, double? multiple}) {
  final least = minimum == null ? quantity : ExactQuantity.parse('$minimum');
  final wanted = quantity > least ? quantity : least;
  if (multiple == null) return wanted;
  final step = ExactQuantity.parse('$multiple').micro;
  final over = wanted.micro % step;
  return over == BigInt.zero ? wanted : ExactQuantity.fromMicro(wanted.micro - over + step);
}

/// An article of an item: its supplier, its reference and unit, and what an order takes from it. The price is per unit,
/// in minor units of the currency.
typedef DemoArticle = ({
  String id,
  String itemId,
  String? variantId,
  String supplierId,
  String supplierName,
  String ref,
  String unit,
  bool inStockUnit,
  int? priceCents,
  String? currency,
  double? minimum,
  double? multiple,
  int? leadDays,
});

/// The reorder points of a Demo business over its own ledger, and what they propose. Without [orders] (a test's bare
/// ledger) nothing is on its way and a draft is only counted here.
class DemoStockReorder implements StockReorder {
  DemoStockReorder(
    this._workspaceId,
    this._ledger,
    this._config, {
    FakePurchaseOrderRepository? orders,
    DemoPromisedGoods? promised,
  }) : _orders = orders,
      _outlook = DemoStockOutlook(_ledger, orders: orders, promised: promised);

  final FakePurchaseOrderRepository? _orders;
  final DemoStockOutlook _outlook;

  final String _workspaceId;
  final DemoStockLedger _ledger;
  final StockConfigCommands _config;


  /// The business's points, as the server holds them: the beans and the syrup are below theirs, the
  /// milk and the mugs above. Editable from the Reorder page (the server's rules).
  final _points = <String, StockReorderPoint>{
    'demo-point-demo-item-beans': StockReorderPoint(
      id: 'demo-point-demo-item-beans', revision: 1, itemId: 'demo-item-beans', active: true,
      siteId: DemoStockPlace.main, reorderPoint: ExactQuantity.parse('20'), reorderQuantity: ExactQuantity.parse('25'),
    ),
    'demo-point-demo-item-syrup': StockReorderPoint(
      id: 'demo-point-demo-item-syrup', revision: 1, itemId: 'demo-item-syrup', active: true,
      siteId: DemoStockPlace.main, reorderPoint: ExactQuantity.parse('5'), targetQuantity: ExactQuantity.parse('20'),
    ),
    'demo-point-demo-item-milk': StockReorderPoint(
      id: 'demo-point-demo-item-milk', revision: 1, itemId: 'demo-item-milk', active: true,
      siteId: DemoStockPlace.main, reorderPoint: ExactQuantity.parse('10'), reorderQuantity: ExactQuantity.parse('24'),
    ),
    'demo-point-demo-item-mugs': StockReorderPoint(
      id: 'demo-point-demo-item-mugs', revision: 1, itemId: 'demo-item-mugs', active: true,
      siteId: DemoStockPlace.main, reorderPoint: ExactQuantity.parse('20'), reorderQuantity: ExactQuantity.parse('48'),
    ),
  };
  int _next = 1;

  /// The articles that are preferred, by their ids. Everything else about them is said once, where the articles are kept.
  static const preferred = {'demo-map-beans'};

  /// The articles that are used: as the server, one that was stopped proposes nothing.
  Future<List<DemoArticle>> articles() async {
    final names = {for (final s in await _config.suppliers(_workspaceId)) s.id: s.name};
    return [
      for (final m in await _config.mappings(_workspaceId))
        if (m.active)
          (
            id: m.id,
            itemId: m.itemId,
            variantId: m.variantId,
            supplierId: m.supplierId,
            supplierName: names[m.supplierId] ?? '',
            ref: m.articleRef,
            unit: m.purchaseUnit ?? (await _config.item(_workspaceId, m.itemId))?.inventoryUnit ?? '',
            inStockUnit: m.purchaseUnit == null,
            priceCents: m.terms.netPriceCents,
            currency: m.terms.priceCurrency,
            minimum: m.terms.minOrderQuantity,
            multiple: m.terms.orderMultiple,
            leadDays: m.terms.leadDays,
          ),
    ];
  }

  /// The preferred ones of [articles], by their item.
  static Map<String, DemoArticle> _preferredOf(List<DemoArticle> articles) => {
    for (final a in articles)
      if (preferred.contains(a.id)) a.itemId: a,
  };

  /// Who [article] of [itemId] is bought from: whoever the business last ordered the item from, so a draft goes to one of
  /// its own suppliers; null when no article is preferred.
  ({String id, String name})? _supplierOf(String itemId, DemoArticle? article) {
    if (article == null) return null;
    return _orders?.lastSupplierOf(itemId) ?? (id: article.supplierId, name: article.supplierName);
  }

  final _drafts = <String, ReplenishmentDraft>{};

  @override
  Future<List<StockReorderPoint>> points(String workspaceId) async =>
      workspaceId == _workspaceId ? _points.values.toList() : const [];

  @override
  Future<StockSaved> savePoint(
    String workspaceId, {
    required StockReorderPointDraft point,
    required String requestId,
    String? pointId,
    int? expectedRevision,
  }) async {
    final body = point.toJson();
    if (workspaceId != _workspaceId) throw const StockConfigRefused('item_id', StockRefusal.itemForeign);
    final old = pointId == null ? null : _points[pointId];
    if (pointId != null && old == null) throw const StockConfigRefused('point', StockRefusal.malformed);
    if (old != null && old.revision != expectedRevision) throw const StockConfigStale();
    final (:item, :variant, :site) = await _targetOf(body, old);
    final read = StockLedgerRules.reorderQuantityOf(body, 'reorder_point', old?.reorderPoint);
    final quantity = StockLedgerRules.reorderQuantityOf(body, 'reorder_quantity', old?.reorderQuantity);
    final target = StockLedgerRules.reorderQuantityOf(body, 'target_quantity', old?.targetQuantity);
    final level = StockLedgerRules.reorderRule(read, quantity, target);
    if (_points.values.any((p) => p.itemId == item && p.variantId == variant && p.siteId == site && p.id != pointId)) {
      throw const StockConfigRefused('item_id', StockRefusal.pointTwice);
    }
    final id = pointId ?? 'demo-point-new-${_next++}';
    final revision = (old?.revision ?? 0) + 1;
    _points[id] = StockReorderPoint(
      id: id, revision: revision, itemId: item, variantId: variant, siteId: site, reorderPoint: level,
      reorderQuantity: quantity, targetQuantity: target, active: body['active'] as bool? ?? old?.active ?? true,
    );
    return (id: id, revision: revision, replayed: false);
  }

  /// The item, variant and site a payload names (a point that exists keeps its own), as the server
  /// checks them.
  Future<({String item, String? variant, String site})> _targetOf(Map<String, Object?> point, StockReorderPoint? old) async {
    final item = point['item_id'] as String? ?? old?.itemId;
    final variant = point.containsKey('variant_id') ? point['variant_id'] as String? : old?.variantId;
    final site = point['site_id'] as String? ?? old?.siteId;
    if (item == null || _ledger.itemOf(item) == null) {
      throw const StockConfigRefused('item_id', StockRefusal.itemForeign);
    }
    final places = await _config.places(_workspaceId);
    final siteOk = places.any((p) => p.id == site && p.parentId == null && !p.virtual && p.active && p.kind != 'in_transit');
    if (site == null || !siteOk) throw const StockConfigRefused('site_id', StockRefusal.siteUnknown);
    if (old != null && (item != old.itemId || variant != old.variantId || site != old.siteId)) {
      throw const StockConfigRefused('item_id', StockRefusal.pointFixed);
    }
    return (item: item, variant: variant, site: site);
  }

  @override
  Future<List<StockLowRow>> low(String workspaceId, {String? siteId}) async {
    if (workspaceId != _workspaceId || (siteId != null && siteId != DemoStockPlace.main)) return const [];
    final rows = <StockLowRow>[];
    for (final p in _points.values) {
      final item = _ledger.itemOf(p.itemId);
      if (item == null || !p.active || p.variantId != null || p.siteId != DemoStockPlace.main) continue;
      final held = _ledger.core.heldInSite(item.id, DemoStockPlace.main);
      final shared = _points.values.where((o) => o.active && o.itemId == p.itemId).length > 1;
      final outlook = await _outlook.of(item.id, allPlaces: shared);
      final projected = shared ? held : held + outlook.onOrder - outlook.promised;
      if (held > p.reorderPoint && projected > p.reorderPoint) continue;
      final ExactQuantity? proposed = switch ((p.reorderQuantity, p.targetQuantity)) {
        (final quantity?, _) => projected <= p.reorderPoint ? quantity : ExactQuantity.zero,
        (_, final target?) => target > projected ? target - projected : ExactQuantity.zero,
        _ => null,
      };
      rows.add(
        StockLowRow(
          pointId: p.id,
          itemId: item.id,
          itemName: item.name,
          unit: item.unit,
          siteId: DemoStockPlace.main,
          siteCode: 'MAIN',
          onHand: held,
          reorderPoint: p.reorderPoint,
          outlook: outlook,
          proposed: proposed,
        ),
      );
    }
    return rows;
  }

  /// [needed] of [itemId], in its inventory unit, as whole units of [unit]: rounded up, as the server does, which leaves it
  /// as it is where the unit has no conversion.
  ExactQuantity _bought(String itemId, String unit, ExactQuantity needed) {
    if (unit == _ledger.itemOf(itemId)?.unit) return needed;
    final one = _ledger.inInventoryUnit(itemId, unit, ExactQuantity.parse('1'));
    if (one == null || one.isZero) return needed;
    return ExactQuantity.parse('${(needed.micro + one.micro - BigInt.one) ~/ one.micro}');
  }

  @override
  Future<ReplenishmentList> replenishment(String workspaceId, {String? siteId}) async {
    final all = await low(workspaceId, siteId: siteId);
    final rows = all.where((r) => (r.proposed?.compareTo(ExactQuantity.zero) ?? 0) > 0);
    final groups = <String, List<ReplenishmentLine>>{};
    final names = <String, String>{};
    final gaps = <ReplenishmentGap>[];
    final used = _preferredOf(await articles());
    for (final r in rows) {
      final article = used[r.itemId];
      final supplier = _supplierOf(r.itemId, article);
      if (article == null || supplier == null) {
        gaps.add(
          ReplenishmentGap(
            itemId: r.itemId,
            itemName: r.itemName,
            siteCode: r.siteCode,
            unit: r.unit,
            quantity: r.proposed!,
          ),
        );
        continue;
      }
      names[supplier.id] = supplier.name;
      (groups[supplier.id] ??= []).add(
        ReplenishmentLine(
          pointId: r.pointId,
          itemId: r.itemId,
          itemName: r.itemName,
          siteCode: r.siteCode,
          articleRef: article.ref,
          unit: article.unit,
          quantity: _bought(r.itemId, article.unit, r.proposed!),
          needed: r.proposed,
        ),
      );
    }
    return ReplenishmentList(
      groups: [
        for (final e in groups.entries) ReplenishmentGroup(supplierId: e.key, supplierName: names[e.key]!, lines: e.value),
      ],
      noSupplier: gaps,
      onItsWay: [
        for (final r in all)
          if (r.proposed?.isZero ?? false)
            if (!r.outlook.onOrder.isZero)
              ReplenishmentOnItsWay(
                pointId: r.pointId,
                itemName: r.itemName,
                siteCode: r.siteCode,
                unit: r.unit,
                onHand: r.onHand,
                outlook: r.outlook,
              ),
      ],
    );
  }

  @override
  Future<ReplenishmentDraft> createDraft(
    String workspaceId, {
    required String supplierId,
    required List<ReplenishmentLine> lines,
    required String requestId,
  }) async {
    if (workspaceId != _workspaceId || lines.isEmpty) {
      throw const StockConfigRefused('lines', StockRefusal.malformed);
    }
    final active = await articles();
    final used = _preferredOf(active);
    // the article that was chosen, which has to be this supplier's for this item, or the preferred one
    DemoArticle? articleOf(ReplenishmentLine l) {
      if (l.mappingId case final chosen?) {
        return active
            .where((a) => a.id == chosen && a.itemId == l.itemId && a.supplierId == supplierId)
            .firstOrNull; // empty-ok: an article that is not found is refused below
      }
      final article = used[l.itemId];
      return _supplierOf(l.itemId, article)?.id == supplierId ? article : null;
    }

    if (lines.any((l) => articleOf(l) == null)) {
      throw const StockConfigRefused('lines', StockRefusal.mappingUnknown);
    }
    final orders = _orders;
    if (orders == null) {
      return _drafts.putIfAbsent(
        requestId,
        () => (orderId: null, number: 'DRAFT-${_drafts.length + 1}', withoutPrice: 0),
      );
    }
    var (without, lead) = (0, 0);
    final drafted = <DemoReplenishedLine>[];
    for (final l in lines) {
      final article = articleOf(l)!;
      final priceCents = article.priceCents;
      // a price in another currency than the order's is never read as an amount of it
      final priced = priceCents != null && article.currency == orders.currency;
      if (!priced) without++;
      if (article.leadDays case final days? when days > lead) lead = days;
      drafted.add((
        itemId: l.itemId,
        variantId: l.variantId,
        description: '${article.ref} ${l.itemName}',
        unit: article.unit,
        quantity: demoBought(l.quantity, minimum: article.minimum, multiple: article.multiple),
        unitPriceCents: priced ? priceCents : 0,
      ));
    }
    final saved = await orders.saveReplenishment(
      workspaceId,
      requestId,
      supplierId: supplierId,
      lines: drafted,
      leadDays: lead,
    );
    return (orderId: saved.id, number: saved.number, withoutPrice: without);
  }
}
