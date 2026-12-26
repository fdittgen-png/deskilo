// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "New item" while an order to a supplier is typed, in the Demo's business that keeps stock: the form for goods opens over
// the order, and what it made stands on the line with its unit and is bought. "New service" is the second way. A form that
// is left changes nothing, and whoever may not make items is not offered it.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/widgets/line_unit_picker.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo/features/stock/domain/stock_sites.dart';
import 'package:deskilo/features/stock/presentation/stock_items_toolbar.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Frames enough for a page or a sheet to arrive (bounded: a page that keeps a spinner never settles).
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the form of a new order as the owner, in a window [width] wide.
Future<ProviderContainer> _open(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  container.read(routerProvider).go('/money/purchase-orders/new');
  await _frames(tester);
  return container;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.pump();
  await tester.tap(_key(key).last);
  await _frames(tester);
}

/// What the item field of the first line shows.
String? _chosen(WidgetTester tester) => tester.widget<DropdownButton<String>>(
  find.descendant(of: _key('purchase-order-item-0'), matching: find.byType(DropdownButton<String>)),
).value;

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('${width.round()} wide: a new item from an order is goods, bought, and stands on its line with its unit', (tester) async {
      final container = await _open(tester, width);
      await _tap(tester, 'purchase-order-item-0');
      expect(_key('purchase-order-service-new-0'), findsWidgets, reason: 'a service is the second way');
      await _tap(tester, 'purchase-order-item-new-0');
      await tester.enterText(_key('stock-new-item-name'), 'Oat bar');
      await tester.enterText(_key('stock-new-item-price'), '2.50');
      await _tap(tester, 'stock-new-item-save');

      final made = (await container.read(servicesProvider.future)).where((s) => s.name == 'Oat bar').single;
      expect((made.stockable, made.purchasable), (true, true));
      expect(_chosen(tester), made.id);
      final config = await container.read(stockConfigCommandsProvider).item(demoFirstSpaceId, made.id);
      expect(tester.widget<LineUnitPicker>(_key('purchase-order-unit-0')).value, config!.inventoryUnit);
      expect(find.text('Oat bar'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a new item from an order can be delivered and put away on its place', (tester) async {
    final container = await _open(tester, 1440);
    await _tap(tester, 'purchase-order-item-0');
    await _tap(tester, 'purchase-order-item-new-0');
    await tester.enterText(_key('stock-new-item-name'), 'Oat bar');
    await tester.enterText(_key('stock-new-item-price'), '2.50');
    await _tap(tester, 'stock-new-item-save');
    final made = (await container.read(servicesProvider.future)).where((s) => s.name == 'Oat bar').single;

    final suppliers = container.read(supplierRepositoryProvider), orders = container.read(purchaseOrderRepositoryProvider);
    final supplier = await suppliers.save(demoFirstSpaceId, const SupplierDraft(name: 'Oat mill'));
    final draft = await orders.save(demoFirstSpaceId, 'r-order', PurchaseOrderDraft(
      supplierId: supplier,
      lines: [PurchaseOrderLineDraft(serviceId: made.id, description: 'Oat bar', quantity: 5, unit: 'piece', unitPriceCents: 100)],
    ));
    final order = await orders.markSent(demoFirstSpaceId, draft.id, draft.revision, 'r-sent');
    final place = stockRealPlaces(await container.read(stockPlaceConfigsProvider(demoFirstSpaceId).future)).first;
    final done = await container.read(stockReceivingCommandsProvider).recordAndPutAway(
      demoFirstSpaceId,
      DeliveryDraft(orderId: order.id, orderRevision: order.revision, receivedOn: isoDay(container.read(clockProvider).now()), lines: const [(lineNo: 1, quantity: '5')]),
      [PutAwayAllocation(lineNo: 1, quantity: '5', locationId: place.id)],
      'r-put',
    );
    expect(done.allocations.single.itemId, made.id);
  });

  testWidgets('the address of the filter "Free of charge" opens the items with it', (tester) async {
    final container = await _open(tester, 1440);
    container.read(routerProvider).go(Routes.stockItemsFree);
    await _frames(tester);
    final chips = tester.widget<StockItemsFilters>(_key('stock-items-filters'));
    expect(chips.keep, StockItemsKeep.free);
  });

  testWidgets('a form that is left changes nothing, and "New service" makes a service', (tester) async {
    final container = await _open(tester, 1440);
    final before = (await container.read(servicesProvider.future)).length;
    await _tap(tester, 'purchase-order-item-0');
    await _tap(tester, 'purchase-order-item-new-0');
    await tester.binding.handlePopRoute();
    await _frames(tester);
    expect(_key('stock-new-item-name'), findsNothing);
    expect((await container.read(servicesProvider.future)).length, before);
    expect(_chosen(tester), isEmpty, reason: 'the line is of free text, as it was');

    await _tap(tester, 'purchase-order-item-0');
    await _tap(tester, 'purchase-order-service-new-0');
    await tester.enterText(_key('services-name'), 'Window cleaning');
    await tester.enterText(_key('services-price'), '40');
    await _tap(tester, 'services-save');
    final made = (await container.read(servicesProvider.future)).where((s) => s.name == 'Window cleaning').single;
    expect(made.stockable, isFalse);
    expect(_chosen(tester), made.id);
  });
}
