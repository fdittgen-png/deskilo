// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4170 / #4365 -- one goods ledger per business: the Stock screen's reads, a delivery put away and every stock
// command of a business share its own, so what one does the others show. Each is made when its business is first
// read (the reference business mirrors into the shop: the same four items and places, the same movements).
// #4718: its own unit, apart from the overrides that read it.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../time/clock.dart';
import '../data/demo_item_groups.dart';
import '../data/demo_stock_candidates.dart';
import '../data/demo_stock_code_resolver.dart';
import '../data/demo_stock_config_commands.dart';
import '../data/demo_stock_expiry.dart';
import '../data/demo_stock_handling_units.dart';
import '../data/demo_stock_ledger.dart';
import '../data/demo_stock_operations.dart';
import '../data/demo_stock_registry.dart';
import '../data/demo_stock_reorder.dart';
import '../data/demo_stock_reversals.dart';
import '../data/demo_stock_tags.dart';
import '../data/money/demo_consumed_goods.dart';
import '../data/money/demo_goods_delivery.dart' show demoGoodsDeliveryOf;
import '../demo_fixture.dart';
import '../demo_space_orders.dart' show demoPromisedGoods, seedDemoOrderDelivery;
import '../demo_space_pick.dart';
import '../seed/demo_customer_quote_seed.dart'
    show seedDemoCreditedGoods, seedDemoDeliveredGoods;
import 'demo_routing_features.dart';

/// The stock kits of a Demo scope, one per business that keeps stock.
class DemoStocks {
  DemoStocks(this._fixture);

  final DemoFixture _fixture;
  final Map<DemoSpaceKey, DemoStock> _kits = {};

  DemoStock of(Ref ref) {
    // the reference business and the shop keep stock; every other one answers as the reference does for an id not
    // its own: nothing
    final key = demoOpenSpace(ref) == DemoSpaceKey.shop
        ? DemoSpaceKey.shop
        : DemoSpaceKey.home;
    return _kits.putIfAbsent(key, () => DemoStock(_fixture, key, ref));
  }
}

/// One business's stock: its ledger and every store and command over it.
class DemoStock {
  DemoStock(DemoFixture fixture, DemoSpaceKey key, Ref ref) {
    id = key.id;
    final (now, money) = (
      ref.watch(clockProvider).now,
      fixture.space(key).money,
    );
    final candidates = DemoStockCandidates(
      () async => [
        for (final s in await money.commercialTerms.fetchServices(id))
          if (s.active) (id: s.id, name: s.name),
      ],
    );
    config = DemoStockConfigCommands(id, candidates: candidates)
      // an article may be of any supplier the business buys from
      ..purchasing = fixture.stores.at(key).buying.suppliers;
    ledger = DemoStockLedger(
      id,
      config,
      now,
      candidates,
      ref.read(unitConversionsProvider),
    );
    registry = DemoStockRegistry(id, ledger, config);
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
    reorder = DemoStockReorder(
      id,
      ledger,
      config,
      orders: fixture.stores.at(key).orders,
      promised: () async {
        await seeded; // what the seed delivers is no longer promised
        return demoPromisedGoods(fixture, key, money, ledger);
      },
    );
    operations = DemoStockOperations(ledger);
    reversals = DemoStockReversals(ledger);
    itemGroups = DemoItemGroups(id, config, now);
    tags = DemoStockTags(
      tagModeOf: (item) async =>
          (await itemGroups.effective(id, item)).params['tag_mode']?.value
              as String?,
      nameOf: (item) async =>
          DemoStockLedger.items.where((i) => i.id == item).firstOrNull?.name,
    );
    codeResolver = DemoStockCodeResolver(id, config, registry, tags);
    units = DemoStockHandlingUnits(ledger);
    expiry = DemoStockExpiry(
      now,
      tags,
      itemsOfGroup: (item, group) async =>
          (await itemGroups.effective(id, item)).groupId == group,
    );
    // #4558, #4561; #4623 SO5: the orders deliver too
    seeded =
        (key == DemoSpaceKey.home
                ? seedDemoCreditedGoods(money, ledger, id, now()).then(
                    (_) => seedDemoDeliveredGoods(money, ledger, id, now()),
                  )
                : Future<void>.value())
            .then((_) => seedDemoOrderDelivery(fixture, key, money, ledger))
            .then((_) async {
              // #4904 -- what members consumed before the stock opened, then each new consumption
              Future<void> take(DemoConsumedGoods c) => ledger.sellOnCharge(c.eventId, c.itemId, c.quantity);

              for (final c in [...money.consumedGoods]) {
                await take(c);
              }
              money.onConsumedGoods = (c) => unawaited(take(c));
            });
    demoGoodsDeliveryOf(money, () => ledger, now).seeded = seeded;
  }

  /// The business this kit belongs to: what every command, trace and count of the kit is scoped to.
  late final String id;
  late final DemoStockConfigCommands config;
  late final DemoStockLedger ledger;

  /// What the business's seed still writes into the ledger; the reads wait for it.
  late final Future<void> seeded;
  late final DemoStockRegistry registry;
  late final DemoStockReorder reorder;
  late final DemoStockOperations operations;
  late final DemoStockReversals reversals;
  late final DemoItemGroups itemGroups;
  late final DemoStockTags tags;
  late final DemoStockExpiry expiry;
  late final DemoStockHandlingUnits units;
  late final DemoStockCodeResolver codeResolver;
}
