// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4170 / #4365 -- one goods ledger per business: the Stock screen's reads, a delivery put away and every stock
// command of a business share its own, so what one does the others show. Each is made when its business is first
// read (the reference business mirrors into the shop: the same four items and places, the same movements).
// #4718: its own unit, apart from the overrides that read it.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/demo_credited_goods.dart';
import '../data/demo_customer_item_codes.dart';
import '../data/demo_item_compositions.dart';
import '../data/demo_item_example.dart';
import '../data/demo_item_groups.dart';
import '../data/demo_items_on_sale.dart';
import '../data/demo_money.dart' show DemoMoney;
import '../data/demo_order_supply.dart';
import '../data/demo_orders_domain.dart' show CodeArticle, CodeMatch, CodeMeaning;
import '../data/demo_stock_candidates.dart';
import '../data/demo_stock_code_resolver.dart';
import '../data/demo_stock_config_commands.dart';
import '../data/demo_stock_cycle_counts.dart';
import '../data/demo_stock_domain.dart' show StockItemConfig, StockUnitDraft;
import '../data/demo_stock_expiry.dart';
import '../data/demo_stock_handling_units.dart';
import '../data/demo_stock_ledger.dart';
import '../data/demo_stock_operations.dart';
import '../data/demo_stock_receiving_commands.dart';
import '../data/demo_stock_registry.dart';
import '../data/demo_stock_reorder.dart';
import '../data/demo_stock_reversals.dart';
import '../data/demo_stock_tags.dart';
import '../data/demo_unit_conversions.dart';
import '../data/demo_workspace_units.dart';
import '../data/money/demo_consumed_goods.dart';
import '../data/money/demo_credit_note_goods.dart' show DemoCreditNoteGoods;
import '../data/money/demo_delivery_store.dart';
import '../data/money/demo_goods_delivery.dart' show DemoGoodsDelivery, demoGoodsDeliveryOf;
import '../data/money/demo_goods_going_again.dart' show DemoGoodsGoingAgain;
import '../data/money/demo_goods_with_customer.dart';
import '../data/purchase_order_repository.dart' show FakePurchaseOrderRepository;
import '../data/purchase_repository.dart' show FakePurchaseRepository;
import '../data/purchases/demo_purchase_tax.dart' show demoInputVatOn;
import '../demo_fixture.dart';
import '../demo_plan_places.dart';
import '../demo_space_orders.dart'
    show demoCustomerCodes, demoCustomerOrders, demoPromisedGoods, seedDemoOrderDelivery;
import '../demo_space_pick.dart';
import '../seed/demo_customer_quote_seed.dart'
    show seedDemoCreditedGoods, seedDemoDeliveredGoods;
import 'demo_closed_orders.dart' show DemoClosedOrdersOfSpace;
import 'demo_routing_features.dart' show WorkspacePermission;
import 'demo_viewer.dart';

/// The stock kits of a Demo session, one per business that keeps stock, and the units of measure they count in. They
/// belong to the session's fixture, so the goods a visitor moved stand whoever they look as; a Demo left and entered
/// again, or started over, has another fixture and with it goods of its own.
class DemoStocks {
  DemoStocks._(this._fixture) {
    conversions.unitsOf = units.heldBy;
    units.onSaved = conversions.unitSaved;
  }

  /// The one [DemoStocks] of [fixture], whichever container asks.
  factory DemoStocks.on(DemoFixture fixture) => _byFixture[fixture] ??= DemoStocks._(fixture);

  /// Kept beside the fixture and not in it: the fixture knows no routing.
  static final _byFixture = Expando<DemoStocks>('demo stocks');

  final DemoFixture _fixture;
  final Map<DemoSpaceKey, DemoStock> _kits = {};

  /// The units of measure of every business of the session.
  final units = DemoWorkspaceUnits();

  /// What one of those units is in another.
  final conversions = DemoUnitConversions();

  /// The kit of the open business as [ref]'s container looks at it: whoever asks is the kit's viewer from here on, since
  /// a kit made for the person before would ask a container that is gone what this one may do.
  DemoStock of(Ref ref) {
    // the reference business and the shop keep stock; every other one answers as the reference does for an id not
    // its own: nothing
    final key = demoOpenSpace(ref) == DemoSpaceKey.shop
        ? DemoSpaceKey.shop
        : DemoSpaceKey.home;
    return at(key)..viewer = DemoViewer.of(ref);
  }

  /// The kit of [key]'s business as the Demo starts with it: on the session's own clock, and with nobody looking yet.
  DemoStock at(DemoSpaceKey key) {
    _fixture.space(key); // whole first: it books what moved before the visit into this kit itself, once
    return _kits[key] ??= DemoStock(
      _fixture,
      key,
      now: () => _fixture.seededAt,
      conversions: conversions,
      viewer: const DemoViewer.nobody(),
    );
  }
}

/// One business's stock: its ledger and every store and command over it, the deliveries put away and the counts
/// included. It outlives the container it is made in, so it takes no ref: what it asks of a person goes to [viewer].
class DemoStock {
  DemoStock(
    DemoFixture fixture,
    DemoSpaceKey key, {
    required DateTime Function() now,
    required DemoUnitConversions conversions,
    required this.viewer,
  }) {
    id = key.id;
    final money = fixture.space(key).money;
    final orders = fixture.stores.at(key).orders;
    final candidates = DemoStockCandidates(
      () async => [
        for (final s in await money.commercialTerms.fetchServices(id))
          if (s.active) (id: s.id, name: s.name),
      ],
    );
    config = DemoStockConfigCommands(id, candidates: candidates, plan: () => demoPlanPlaces(fixture.space(key), key))
      // an article may be of any supplier the business buys from
      ..purchasing = fixture.stores.at(key).buying.suppliers;
    ledger = DemoStockLedger(
      id,
      config,
      now,
      candidates,
      conversions,
    );
    // #4871 -- the ledger follows the business's own setting: stock may go below zero when it says so
    ledger.core.allowNegative = () => viewer.settings?.read<bool>('stock.allow_negative') ?? false;
    compositions = DemoItemCompositions(
      ledger,
      config,
      () => conversions.rows(id),
      permissions: () => viewer.permissions,
      isOn: () => viewer.namesComponents,
    );
    registry = DemoStockRegistry(id, ledger, config)
      ..prices = () async => {
        for (final s in await money.commercialTerms.fetchServices(id, includeInactive: true)) s.id: s.priceCents,
      };
    config.goods = (nameOf: ledger.nameOf, movedSince: ledger.movedSince);
    // one table of services on the server: the choices of a purchase read the switches from the catalogue
    config.onItemSaved = (saved) => _switchesSaved(money, saved);
    config.newItems = (
      service: (name, price, vat, request) async =>
          (await money.commercialTerms.createService(
            id,
            name: name,
            priceCents: price,
            vatRateId: vat,
            requestId: request,
          )).id,
      home: (item, place, request) => registry.setHome(
        id,
        itemId: item,
        variantId: null,
        placeId: place,
        requestId: request,
      ),
    );
    Future<List<DemoPromisedLine>> promised() async => demoPromisedGoods(fixture, key, money, ledger);

    reorder = DemoStockReorder(id, ledger, config, orders: orders, promised: promised);
    supply = DemoOrderSupply(ledger, config, reorder, orders, promised, now);
    goodsKept = DemoGoodsWithCustomer(money, ledger, reversals = DemoStockReversals(ledger));
    itemGroups = DemoItemGroups(id, config, now, namesOf: () async => {for (final i in ledger.itemList) i.id: i.name});
    config.exampleOf = DemoItemExample(_exampleBooks(money, conversions)).answer;
    tags = DemoStockTags(
      tagModeOf: (item) async =>
          (await itemGroups.effective(id, item)).params['tag_mode']?.value
              as String?,
      nameOf: (item) async =>
          DemoStockLedger.items.where((i) => i.id == item).firstOrNull?.name,
    );
    operations = DemoStockOperations(ledger, config: config, tags: tags, mayOpen: () => viewer.mayOpenStock);
    codeResolver = DemoStockCodeResolver(id, config, registry, tags, ledger);
    customerCodes = DemoCustomerItemCodes(
      demoCustomerCodes(fixture, key)..on = () => viewer.usesCustomerCodes,
      mayRead: () => viewer.readsCustomers,
      mayConfigure: () => viewer.permissions.contains(WorkspacePermission.manageStock),
      mayWriteOrders: () => viewer.permissions.contains(WorkspacePermission.issueInvoices),
      customerName: (customer) => fixture.stores
          .at(key)
          .billingCustomers
          .of(id)
          .where((c) => c.subjectId == customer)
          .firstOrNull // empty-ok: a customer the space does not keep has no codes
          ?.draft
          .company,
      article: (item) => switch (ledger.itemOf(item)) {
        final kept? => CodeArticle(id: kept.id, name: kept.name, unit: kept.unit),
        null => null,
      },
      unitsOf: (item) async => {
        for (final u in (await config.item(id, item))?.units ?? const <StockUnitDraft>[]) u.unit,
      },
      variantsOf: (item) async => {
        for (final v in await config.variants(id, item))
          if (v.active) ?v.id: v.label,
      },
      ownMeaning: (code) async => switch (await codeResolver.article(code)) {
        final own? => CodeMeaning(
          code: code,
          matchedBy: CodeMatch.fromWire(own.matchedBy),
          article: CodeArticle(id: own.item?.id ?? '', name: own.item?.name ?? '', unit: own.item?.unit),
          unit: own.unit?.unit,
        ),
        null => null,
      },
    );
    units = DemoStockHandlingUnits(ledger);
    receiving = DemoStockReceivingCommands(id, orders, config, ledger, tags: tags);
    _creditsLowerGoods(fixture.stores.at(key).buying.purchases, orders, money);
    cycleCounts = DemoStockCycleCounts(id, ledger, reversals, registry, tags, () => viewer.permissions, orders.now);
    ledger.expiryOf = (expiry = DemoStockExpiry(
      now,
      tags,
      itemsOfGroup: (item, group) async =>
          (await itemGroups.effective(id, item)).groupId == group,
    )).expiresOn;
    final store = DemoDeliveryStore(ledger, tags, expiry, itemGroups.trackingOf);
    creditedGoods = _credited(fixture, key, store, now);
  }

  /// What moved before the visitor came to the business [key] of [fixture]: goods sold and credited, goods delivered from
  /// an invoice and from the orders, and what members consumed; and the count of its shelf that was due, over what is left.
  /// From then on every consumption takes its goods at once.
  Future<void> seed(DemoFixture fixture, DemoSpaceKey key) async {
    final money = fixture.space(key).money;
    if (key == DemoSpaceKey.home) {
      await seedDemoCreditedGoods(money, ledger, id, fixture.seededAt);
      await seedDemoDeliveredGoods(money, ledger, id, fixture.seededAt);
    }
    await seedDemoOrderDelivery(fixture, key, money, ledger);
    Future<void> take(DemoConsumedGoods c) => ledger.sellOnCharge(c.eventId, c.itemId, c.quantity);
    for (final c in [...money.consumedGoods]) {
      await take(c);
    }
    money.onConsumedGoods = (c) => unawaited(take(c));
    await cycleCounts.seed();
  }

  /// Lets the page of a supplier's credit note in [purchases] say what the credited price did to the goods of [orders].
  void _creditsLowerGoods(FakePurchaseRepository purchases, FakePurchaseOrderRepository orders, DemoMoney money) {
    purchases.booksClosedOn = (day) => money.booksClosedOn?.call(day) ?? false;
    purchases.creditedGoodsOf = (noteId) => demoCreditedGoods(
      noteId,
      receiving: receiving,
      ledger: ledger,
      orders: orders,
      purchases: purchases,
      deductsVat: demoInputVatOn(money),
    );
  }

  /// Writes the switches of the item [saved] into the catalogue of [money].
  void _switchesSaved(DemoMoney money, StockItemConfig saved) {
    money.services.setAll(0, [
      for (final s in money.services)
        if (s.id == saved.itemId)
          s.copyWith(stockable: saved.stockable, sellable: saved.sellable, purchasable: saved.purchasable)
        else
          s,
    ]);
  }

  /// What an example of an item asks of this business: its goods and groups, the units [conversions] joins,
  /// and the rates and offers of [money].
  DemoExampleBooks _exampleBooks(DemoMoney money, DemoUnitConversions conversions) => DemoExampleBooks(
    parts: compositions.partsRule(),
    knows: (item) => config.itemNow(item) != null || money.services.any((s) => s.id == item),
    nameOf: (goods) => [
      ledger.itemOf(goods.$1)?.name ?? goods.$1,
      if (goods.$2 case final size?) ?config.variantLabel(goods.$1, size),
    ].join(' '),
    sizesOf: config.variantIds,
    groupValues: itemGroups.valuesOf,
    unitCodes: () => {for (final u in conversions.unitsOf(id)) u.code},
    vatPercents: () => {for (final r in money.vatRates) r.id: r.percent},
    chargesVat: () => viewer.chargesVat,
    promoOf: (item) {
      final offer = viewer.usesPromotions ? money.services.where((s) => s.id == item).firstOrNull?.promotion : null;
      return offer != null && offer.runsOn(ledger.today) ? offer.priceCents : null;
    },
    maySetUp: () => viewer.setsUpItems,
    seesFinances: () => viewer.seesFinances,
  );

  /// What the credit notes of the business [key] bring back from the deliveries that took it out of [store]; [now] is the
  /// clock of the session.
  DemoCreditNoteGoods _credited(
    DemoFixture fixture,
    DemoSpaceKey key,
    DemoDeliveryStore store,
    DateTime Function() now,
  ) {
    final money = fixture.space(key).money;
    final deliveries = demoGoodsDeliveryOf(money, () => ledger, now)..follow(store, reversals);
    _saysBack(fixture, key, deliveries);
    return DemoCreditNoteGoods(
      money,
      ledger,
      reversals,
      DemoGoodsGoingAgain(deliveries, store),
      DemoClosedOrdersOfSpace(fixture, key, id),
    );
  }

  /// Has what a credit note or a return brings back said on the one of the [deliveries] it left with, to a linked customer
  /// of the business [key] too.
  void _saysBack(DemoFixture fixture, DemoSpaceKey key, DemoGoodsDelivery deliveries) {
    deliveries.orderBehind = (invoiceId) => demoCustomerOrders(fixture, key).orderInvoicedAs(id, invoiceId);
    ledger
      ..deliveriesOf = ((invoiceId) => [
        for (final d in deliveries.shippedOf({invoiceId, ?deliveries.orderBehind(invoiceId)})) d.delivery.id,
      ])
      ..onBack = () async => demoCustomerOrders(fixture, key).onShipped?.call(id);
  }

  /// Who looks at this business now: whose rights and settings its rules follow.
  DemoViewer viewer;

  /// The business this kit belongs to: what every command, trace and count of the kit is scoped to.
  late final String id;
  late final DemoStockConfigCommands config;
  late final DemoStockLedger ledger;

  late final DemoItemCompositions compositions;
  late final DemoStockRegistry registry;

  /// What the business has on sale at its till.
  late final DemoItemsOnSale onSale = DemoItemsOnSale(
    ledger,
    config,
    () async => await registry.prices?.call() ?? const {},
  );
  late final DemoStockReorder reorder;

  /// What the business's customer orders still need, and who can bring it.
  late final DemoOrderSupply supply;
  late final DemoStockOperations operations;
  late final DemoStockReversals reversals;

  /// What credit notes brought in: what their cancellation asks about.
  late final DemoCreditNoteGoods creditedGoods;

  /// What customers keep of invoiced goods.
  late final DemoGoodsWithCustomer goodsKept;
  late final DemoItemGroups itemGroups;
  late final DemoStockTags tags;
  late final DemoStockExpiry expiry;
  late final DemoStockHandlingUnits units;

  /// The deliveries of the business's own orders put away, and what is left of each.
  late final DemoStockReceivingCommands receiving;

  /// The count tasks with the lines counted so far; what a counter is told follows [viewer].
  late final DemoStockCycleCounts cycleCounts;
  late final DemoStockCodeResolver codeResolver;

  /// What the customers call the articles of this stock.
  late final DemoCustomerItemCodes customerCodes;
}
