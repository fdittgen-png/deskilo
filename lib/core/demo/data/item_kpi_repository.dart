// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3294 step 4 — the item figures of a Demo space, computed over that
// space's own purchase lines naming an item and its sales, by the server's
// rules (0675): a line costs its net plus the tax that cannot be recovered,
// one unit's cost is the average of every purchase of the item up to the
// period's end (the Demo keeps the default method), less what credit notes
// for the price took off its bill by then; a supplier is compared
// by what its units cost above the lowest unit price paid for the item (no
// supplier margin: no sale names the purchase it consumed). A Demo purchase
// line names its item by id or not at all, so none is unresolved. The
// Demo's consumptions are its invoice lines named after a catalogue item:
// it files no consumption events of its own. An item made of others costs what
// its components of the day of the invoice cost, all of them or none.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/money/domain/purchase.dart';
import '../../../features/money/domain/service_item.dart';
import '../../../features/workspace/domain/kpi_contract.dart';
import '../../../features/workspace/domain/kpi_items.dart';
import '../../text/collation.dart';
import 'demo_sold_parts.dart';
import 'purchase_repository.dart';

class DemoItemKpiRepository implements ItemKpiRepository {
  DemoItemKpiRepository({
    required this.purchases,
    required this.invoices,
    required this.services,
    required this.now,
    this.currency = 'EUR',
    this.ready,
    this.madeOf,
    this.inStockUnit,
  });

  /// What the items sold are made of; null where nothing is composed.
  final DemoMadeOf? madeOf;

  /// A bought quantity in the unit the stock keeps the item in; null when the unit does not convert. Without it a bill
  /// counts in the unit of the stock already.
  final ExactQuantity? Function(String itemId, String unit, ExactQuantity quantity)? inStockUnit;

  /// What the business's stock still writes into its money; the figures wait for it.
  final Future<void>? ready;

  final FakePurchaseRepository purchases;
  final List<Invoice> Function() invoices;
  final List<ServiceItem> Function() services;
  final DateTime now;
  final String currency;

  /// A technical bound on the listed rows, as on the server.
  static const _rows = 20;

  static String _month(DateTime d) => yearMonth(d.year, d.month);

  static int _cost(PurchaseLine l) => switch (l.netCents) {
    null => l.grossCents,
    final net => switch (l.recoverableTaxCents) {
      null => net + (l.taxCents ?? 0),
      final recoverable => net + (l.taxCents ?? 0) - recoverable,
    },
  };

  @override
  Future<ItemMarginsKpi> quality(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    await ready;
    bool inRange(String m) =>
        m.compareTo(fromMonth) >= 0 && m.compareTo(toMonth) <= 0;
    final names = {for (final s in services()) s.id: s.name};
    final lines = _lines(names, toMonth, inRange);
    final sold = _sold(inRange);
    final mixed = lines.any((l) => l.currency != currency);
    int? money(num v) => mixed ? null : v.round();
    final unitCost = _unitCosts(lines);
    final pairs = _pairs(lines);
    final products = _products(sold, unitCost, _partCosts(lines));
    final vendors = _vendors(pairs);
    final costed = products.where((p) => p.cogs != null);
    // None costed: the cost and margin are unknown, never 0.
    int? costedMoney(int Function(int s, ({int net, int? cogs}) p) add) =>
        products.isNotEmpty && costed.isEmpty
        ? null
        : money(
            costed.fold<int>(0, (s, p) => add(s, (net: p.net, cogs: p.cogs))),
          );
    final uncosted = products.length - costed.length;
    final partial = toMonth.compareTo(_month(now)) >= 0;
    return ItemMarginsKpi(
      fromMonth: fromMonth,
      toMonth: toMonth,
      currency: currency,
      costMethod: 'average',
      itemCount: {for (final k in pairs.keys) k.$1}.length,
      itemLines: lines.where((l) => l.inRange).length,
      unresolvedLines: 0,
      ambiguousLines: 0,
      purchaseCostMinor: money(pairs.values.fold<int>(0, (s, p) => s + p.cost)),
      prices: [
        for (final e in pairs.entries.take(_rows))
          (
            itemId: e.key.$1,
            item: names[e.key.$1]!,
            supplierId: e.key.$2,
            supplier: e.value.supplier,
            units: e.value.units,
            costMinor: money(e.value.cost),
            unitPriceMinor: money(e.value.cost / e.value.units),
          ),
      ],
      productCount: products.length,
      uncosted: uncosted,
      unresolvedCostLines: 0,
      revenueMinor: money(products.fold<int>(0, (s, p) => s + p.net)),
      costedRevenueMinor: costedMoney((s, p) => s + p.net),
      salesCostMinor: costedMoney((s, p) => s + p.cogs!),
      productMarginMinor: costedMoney((s, p) => s + p.net - p.cogs!),
      products: [
        for (final p in products.take(_rows))
          (
            itemId: p.item,
            item: names[p.item]!,
            units: p.units,
            revenueMinor: money(p.net),
            unitCostMinor: switch (p.unitCost) {
              final c? => money(c),
              null => null,
            },
            costMinor: p.cogs == null ? null : money(p.cogs!),
            marginMinor: p.cogs == null ? null : money(p.net - p.cogs!),
          ),
      ],
      supplierCount: vendors.length,
      vendorPremiumMinor: money(
        vendors.fold<int>(0, (s, v) => s + v.premium.round()),
      ),
      vendors: [
        for (final v in vendors)
          (
            supplierId: v.id,
            supplier: v.name,
            items: v.items,
            comparedItems: v.compared,
            units: v.units,
            costMinor: money(v.cost),
            premiumMinor: money(v.premium),
          ),
      ],
      quality: {
        if (mixed) KpiQuality.unavailable,
        if (partial || uncosted > 0) KpiQuality.partial,
      },
      reasons: [
        if (mixed) 'currency_mix',
        'no_consumption_link',
        if (uncosted > 0) 'uncosted_items',
        if (partial) 'period_not_over',
      ],
      computedAt: now,
    );
  }

  /// Every line of an approved bill or receipt dated up to the end of the
  /// months that names an item of the catalogue.
  List<_ItemLine> _lines(
    Map<String, String> names,
    String toMonth,
    bool Function(String month) inRange,
  ) => [
    for (final d in purchases.documents)
      if (d.summary.state == PurchaseState.approved &&
          d.summary.kind != PurchaseKind.creditNote)
        if (d.summary.originalDate ?? d.summary.receivedOn case final dated?)
          if (_month(dated).compareTo(toMonth) <= 0)
            for (final l in d.lines)
              if (l.serviceId case final item? when names.containsKey(item))
                (
                  item: item,
                  supplier: d.summary.supplierId,
                  supplierName: d.supplierName ?? '',
                  currency: d.summary.currency,
                  inRange: inRange(_month(dated)),
                  qty: l.quantity,
                  stocked: _stocked(item, l),
                  cost: _cost(l) - _priceCredit(d, l, toMonth),
                ),
  ];

  /// The part of the line [l] of the bill [d] in what credit notes up to [toMonth] took off the price of its item. The lines
  /// before it take theirs first, so that the parts add up to the credit.
  int _priceCredit(PurchaseDetail d, PurchaseLine l, String toMonth) {
    if (d.summary.kind != PurchaseKind.bill) return 0;
    var credited = 0;
    for (final n in purchases.documents) {
      if (n.originalDocumentId != d.summary.id) continue;
      if (!n.summary.isCreditNote || n.summary.state != PurchaseState.approved) continue;
      final dated = n.summary.originalDate ?? n.summary.receivedOn;
      if (dated == null || _month(dated).compareTo(toMonth) > 0) continue;
      for (final x in n.lines) {
        if (x.priceOnly && x.serviceId == l.serviceId) credited += _cost(x);
      }
    }
    if (credited == 0) return 0;
    final alike = d.lines.where((x) => x.serviceId == l.serviceId);
    final billed = alike.fold(0, (s, x) => s + _cost(x));
    if (billed == 0) return 0;
    final before = alike.takeWhile((x) => x.lineNo != l.lineNo).fold(0, (s, x) => s + _cost(x));
    int part(int cost) => (credited * cost / billed).round();
    return part(before + _cost(l)) - part(before);
  }

  /// The quantity of the line [l] in the unit the stock keeps [item] in; null when its unit does not convert.
  double? _stocked(String item, PurchaseLine l) {
    final convert = inStockUnit;
    if (l.unit.isEmpty || convert == null) return l.quantity;
    return switch (convert(item, l.unit, _quantity(l.quantity))) {
      final q? => q.micro.toInt() / _micro,
      null => null,
    };
  }

  /// The millionths a quantity counts in.
  static final double _micro = ExactQuantity.parse('1').micro.toDouble();

  static ExactQuantity _quantity(num units) => ExactQuantity.fromMicro(BigInt.from((units * _micro).round()));

  /// What each item sold in the months: the invoice lines named after it.
  Map<String, _Sold> _sold(
    bool Function(String month) inRange,
  ) {
    final byName = {for (final s in services()) s.name: s.id};
    final sold = <String, _Sold>{};
    for (final i in invoices()) {
      // As the server counts what an item sold: the consumptions charged to the
      // account of a member, by their billing month. A standalone invoice charges none.
      if (i.isVoided || i.period == null || !inRange(i.period!)) continue;
      for (final l in i.lines) {
        final item = byName[l.label];
        if (item == null) continue;
        final was =
            sold[item] ?? (units: 0, net: 0, own: 0, parts: const {}, unread: false);
        final made = madeOf?.partsOf(item, _quantity(l.quantity), i.issuedAt);
        final composed = made != null && (made.unread != null || made.parts.any((p) => p.revision != null));
        sold[item] = (
          units: was.units + l.quantity,
          net:
              was.net +
              (l.netCents ?? vatSplit(l.amountCents, l.vatPercent).netCents),
          own: was.own + (composed ? 0 : l.quantity),
          parts: {
            ...was.parts,
            if (composed)
              for (final p in made.parts)
                p.itemId: (was.parts[p.itemId] ?? 0) + p.quantity.micro.toInt() / _micro,
          },
          unread: was.unread || made?.unread != null,
        );
      }
    }
    return sold;
  }

  /// One unit's average cost of each item, over every purchase up to the
  /// end of the months.
  static Map<String, double> _unitCosts(List<_ItemLine> lines) {
    final totals = <String, ({double qty, int cost})>{};
    for (final l in lines) {
      final t = totals[l.item] ?? (qty: 0, cost: 0);
      totals[l.item] = (qty: t.qty + l.qty, cost: t.cost + l.cost);
    }
    return {
      for (final e in totals.entries)
        if (e.value.qty > 0) e.key: e.value.cost / e.value.qty,
    };
  }

  /// The same per unit of the stock, in which a component counts: unknown when
  /// a bill it rests on names a unit that does not convert.
  static Map<String, double> _partCosts(List<_ItemLine> lines) {
    final totals = <String, ({double? qty, int cost})>{};
    for (final l in lines) {
      final t = totals[l.item] ?? (qty: 0, cost: 0);
      totals[l.item] = (
        qty: t.qty == null || l.stocked == null ? null : t.qty! + l.stocked!,
        cost: t.cost + l.cost,
      );
    }
    return {
      for (final e in totals.entries)
        if (e.value.qty case final qty? when qty > 0) e.key: e.value.cost / qty,
    };
  }

  /// What all that was [sold] of [item] cost: its components, all of them or
  /// none, and what was sold as itself at its own cost; null when unknown.
  static double? _costOf(
    String item,
    _Sold sold,
    Map<String, double> unitCost,
    Map<String, double> partCost,
  ) {
    if (sold.unread) return null;
    var cost = 0.0;
    if (sold.own > 0) {
      final own = unitCost[item];
      if (own == null) return null;
      cost += sold.own * own;
    }
    for (final e in sold.parts.entries) {
      final each = partCost[e.key];
      if (each == null) return null;
      cost += e.value * each;
    }
    return cost;
  }

  /// The item lines of the months by item and supplier, the largest cost
  /// first.
  static Map<(String, String?), ({double units, int cost, String supplier})>
  _pairs(List<_ItemLine> lines) {
    final pairs =
        <(String, String?), ({double units, int cost, String supplier})>{};
    for (final l in lines.where((l) => l.inRange)) {
      final key = (l.item, l.supplier);
      final p = pairs[key] ?? (units: 0, cost: 0, supplier: l.supplierName);
      pairs[key] = (
        units: p.units + l.qty,
        cost: p.cost + l.cost,
        supplier: p.supplier,
      );
    }
    final sorted = pairs.entries.toList()
      ..sort((a, b) {
        final c = b.value.cost.compareTo(a.value.cost);
        return c != 0 ? c : a.key.$1.compareTo(b.key.$1);
      });
    return Map.fromEntries(sorted);
  }

  /// Each item sold: its units, net revenue, cost of one unit and cost of
  /// sales (null when unknown), the largest revenue first.
  static List<({String item, double units, int net, double? unitCost, int? cogs})>
  _products(
    Map<String, _Sold> sold,
    Map<String, double> unitCost,
    Map<String, double> partCost,
  ) =>
      [
        for (final MapEntry(key: item, value: s) in sold.entries)
          if (_costOf(item, s, unitCost, partCost) case final cost)
            (
              item: item,
              units: s.units,
              net: s.net,
              unitCost: cost == null || s.units == 0 ? null : cost / s.units,
              cogs: cost?.round(),
            ),
      ]..sort((a, b) {
        final c = b.net.compareTo(a.net);
        return c != 0 ? c : a.item.compareTo(b.item);
      });

  /// Each supplier against the lowest unit price paid for the same item in
  /// the months: what its units cost above it, the largest first.
  static List<_VendorSum> _vendors(
    Map<(String, String?), ({double units, int cost, String supplier})> pairs,
  ) {
    final bought = [
      for (final e in pairs.entries)
        if (e.key.$2 case final supplier?)
          (item: e.key.$1, supplier: supplier, p: e.value),
    ];
    final lowest = <String, double>{};
    final offers = <String, int>{};
    for (final b in bought) {
      final unit = b.p.cost / b.p.units;
      final was = lowest[b.item];
      lowest[b.item] = was == null || unit < was ? unit : was;
      offers[b.item] = (offers[b.item] ?? 0) + 1;
    }
    final by = <String, _VendorSum>{};
    for (final b in bought) {
      final was =
          by[b.supplier] ??
          (
            id: b.supplier,
            name: b.p.supplier,
            items: 0,
            compared: 0,
            units: 0.0,
            cost: 0,
            premium: 0.0,
          );
      by[b.supplier] = (
        id: b.supplier,
        name: was.name,
        items: was.items + 1,
        compared: was.compared + (offers[b.item]! > 1 ? 1 : 0),
        units: was.units + b.p.units,
        cost: was.cost + b.p.cost,
        premium:
            was.premium + (b.p.cost / b.p.units - lowest[b.item]!) * b.p.units,
      );
    }
    return by.values.toList()..sort((a, b) {
      final c = b.premium.compareTo(a.premium);
      return c != 0 ? c : compareNames(a.name, b.name);
    });
  }
}

/// One purchase line naming an item.
typedef _ItemLine = ({
  String item,
  String? supplier,
  String supplierName,
  String currency,
  bool inRange,
  double qty,
  double? stocked,
  int cost,
});

/// What was sold of one item: its units and net revenue, how many left as
/// themselves, and the components the others took. [unread] when a component's
/// unit has no conversion any more.
typedef _Sold = ({double units, int net, double own, Map<String, double> parts, bool unread});

/// One supplier's items, units, cost and what they cost above the lowest
/// offers.
typedef _VendorSum = ({
  String id,
  String name,
  int items,
  int compared,
  double units,
  int cost,
  double premium,
});
