// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods over the real services of the business: a new item's description and sale unit follow the command
// that makes it, although the list of services was read before it was there; and a change of the item leaves every
// field of its service that the form does not show as it was.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';

/// The stock's commands over the business's services: a new item is a service from then on, as on the server.
class _Commands implements StockConfigCommands {
  _Commands(this.money);

  final DemoMoney money;
  final units = <ItemUnitsChange>[];

  /// The next save of a unit is refused.
  bool refuseUnits = false;

  @override
  Future<StockSaved> createItem(String workspaceId, NewStockItemDraft item, String requestId) async {
    money.services.add(ServiceItem(id: 'i-new', workspaceId: 'ws-1', name: item.name, priceCents: item.priceCents ?? 0, active: true, stockable: true));
    return (id: 'i-new', revision: 1, replayed: false);
  }

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => StockItemConfig(
    itemId: itemId, revision: 1, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'piece', tracking: 'none',
    shelfLifeDays: null, units: const [], codes: const [],
  );

  @override
  Future<StockSaved> saveItemUnits(
    String workspaceId, {
    required String itemId,
    required int expectedRevision,
    required String requestId,
    required ItemUnitsChange change,
  }) async {
    if (refuseUnits) {
      refuseUnits = false;
      throw const StockConfigRefused('sale', StockRefusal.unitUnknown);
    }
    units.add(change);
    return (id: itemId, revision: expectedRevision + 1, replayed: false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Registry implements StockRegistry {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The one new item's service.
ServiceItem _made(DemoMoney money) => money.services.singleWhere((s) => s.id == 'i-new');

/// The services of the business as a page of the stock keeps them read, and the port over them.
Future<StockServiceCreator> _services(DemoMoney money) async {
  final container = ProviderContainer(overrides: standardTestOverrides(money: money).cast());
  addTearDown(container.dispose);
  container.listen(allServicesProvider, (_, _) {});
  await container.read(allServicesProvider.future);
  final StockServiceCreator? services = container.read(stockServiceCreatorProvider);
  return services!;
}

const _values = StockItemValues(name: 'Beer', priceCents: 500, vatRateId: null, unit: 'piece', description: 'Cold', saleUnit: 'box');

void main() {
  test('a new item with a description and a sale unit of its own is saved whole', () async {
    final money = DemoMoney();
    final commands = _Commands(money);
    final save = StockItemSave(services: await _services(money), commands: commands, registry: _Registry(), workspaceId: 'ws-1');
    await save.save(_values);
    expect(_made(money).description, 'Cold');
    expect(commands.units, hasLength(1));
    expect(save.open(_values), isEmpty);
  });

  test('a new name, price, rate and description change these and nothing else of the service', () async {
    final before = ServiceItem(
      id: 'i-1', workspaceId: 'ws-1', name: 'Wine', priceCents: 1250, active: true, vatRateId: 'vat-std', stockable: true,
      supplyClass: SupplyClass.general, description: 'Red', durationMinutes: 45, category: 'Bar', categoryId: 'cat-1', isPublic: true,
      sortOrder: 3, session: const ServiceSessionFacts(level: 'all'), promotion: ItemPromotion(priceCents: 990, from: DateTime(2026, 12)),
      offerTerms: const ServiceOfferTerms(partySize: 2),
    );
    final money = DemoMoney()..services.add(before);
    final services = await _services(money);
    await services.change(
      'i-1',
      const StockServiceChange(name: 'Red wine', priceCents: 1300, vatRateId: 'vat-red', description: 'Dry'),
      seen: (name: 'Wine', priceCents: 1250, vatRateId: 'vat-std', description: 'Red'),
    );
    expect(
      money.services.singleWhere((s) => s.id == 'i-1'),
      before.copyWith(name: 'Red wine', priceCents: 1300, vatRateId: 'vat-red', description: 'Dry'),
    );
  });

  test('refused after the item was made: the next press sends the rest and makes no second item', () async {
    final money = DemoMoney();
    final commands = _Commands(money)..refuseUnits = true;
    final save = StockItemSave(services: await _services(money), commands: commands, registry: _Registry(), workspaceId: 'ws-1');
    await expectLater(save.save(_values), throwsA(isA<StockConfigRefused>()));
    expect(save.open(_values), [StockItemPart.saleUnit]);
    await save.save(_values);
    expect(_made(money).description, 'Cold');
    expect(commands.units, hasLength(1));
  });
}
