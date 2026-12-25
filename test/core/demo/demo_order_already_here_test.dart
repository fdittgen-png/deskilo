// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo workspace does what the server does: goods brought back from the wholesaler are typed as an order, "Already here" sends and
// receives it, the goods are in stock, and the new price is the supplier's article the next time. An order is saved and marked as
// sent with one press, and the page of an order opens the bill recorded for it.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

Future<ProviderContainer> _open(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
}

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _frames(tester);
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  for (final size in const [Size(390, 1600), Size(1440, 1200)]) {
    testWidgets('at ${size.width.toInt()} px the page of an order opens its bill, and Back returns to the order', (tester) async {
      final container = await _open(tester, size);
      final orders = container.read(purchaseOrderRepositoryProvider) as FakePurchaseOrderRepository;
      final MapEntry(key: billId, value: orderId) = orders.billOrders.entries.first;
      container.read(routerProvider).go('/money/purchase-orders/order/$orderId');
      await _frames(tester);
      final bill = _key('purchase-order-bill-open-$billId');
      await _tap(tester, bill);
      expect(find.byType(PurchaseRecord), findsOneWidget);
      expect(tester.widget<PurchaseRecord>(find.byType(PurchaseRecord)).purchaseId, billId);
      await tester.binding.handlePopRoute();
      await _frames(tester);
      expect(find.byType(PurchaseRecord), findsNothing);
      expect(bill, findsOneWidget, reason: 'the order stands as it was left');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('on a phone: an order is saved and marked as sent with one press, and its page follows', (tester) async {
    final container = await _open(tester, const Size(390, 2400));
    container.read(routerProvider).go('/money/purchase-orders/new');
    await _frames(tester);
    final supplier = (await container.read(suppliersProvider(demoFirstSpaceId).future)).firstWhere((s) => s.isActive);
    await _tap(tester, _key('purchase-order-supplier'));
    await _tap(tester, find.textContaining(supplier.name).last);
    await tester.enterText(_key('purchase-order-desc-0'), 'Shelf for the hall');
    await tester.enterText(_key('purchase-order-qty-0'), '1');
    await tester.enterText(_key('purchase-order-price-0'), '56.78');
    await tester.pump();
    if (find.descendant(of: _key('purchase-order-vat-0'), matching: _key('vat-undecided')).evaluate().isNotEmpty) {
      await _tap(tester, _key('purchase-order-vat-0'));
      await _tap(tester, find.text('No VAT').last);
    }
    await _tap(tester, _key('purchase-order-save-sent'));
    final orders = container.read(purchaseOrderRepositoryProvider) as FakePurchaseOrderRepository;
    final made = orders.orders.singleWhere((o) => o.lines.any((l) => l.unitPriceCents == 5678));
    expect(made.state, PurchaseOrderState.sent);
    expect(_key('purchase-order-panel-${made.reference}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone: goods that are already here are ordered, received and their price is remembered', (tester) async {
    final container = await _open(tester, const Size(390, 2400));
    final commands = container.read(stockConfigCommandsProvider);
    const itemId = 'demo-item-mugs';
    container.read(routerProvider).go('/money/purchase-orders/new');
    await _frames(tester);
    final supplier = (await container.read(suppliersProvider(demoFirstSpaceId).future)).firstWhere((s) => s.isActive);
    final item = (await container.read(servicesProvider.future)).firstWhere((s) => s.id == itemId);

    await _tap(tester, _key('purchase-order-supplier'));
    await _tap(tester, find.textContaining(supplier.name).last);
    await _tap(tester, _key('purchase-order-item-0'));
    await _tap(tester, find.text(item.name).last);
    await tester.enterText(_key('purchase-order-qty-0'), '3');
    await tester.enterText(_key('purchase-order-price-0'), '12.34');
    await tester.pump();
    if (find.descendant(of: _key('purchase-order-vat-0'), matching: _key('vat-undecided')).evaluate().isNotEmpty) {
      await _tap(tester, _key('purchase-order-vat-0'));
      await _tap(tester, find.text('No VAT').last);
    }
    expect(_key('purchase-order-remember-0'), findsOneWidget, reason: 'the supplier has no article of the item');
    await _tap(tester, _key('purchase-order-here'));

    final orders = container.read(purchaseOrderRepositoryProvider) as FakePurchaseOrderRepository;
    PurchaseOrder made() => orders.orders.singleWhere((o) => o.lines.any((l) => l.unitPriceCents == 1234));
    expect(made().state, PurchaseOrderState.sent);
    final article = (await commands.mappings(demoFirstSpaceId)).singleWhere((m) => m.supplierId == supplier.id && m.itemId == itemId);
    expect((article.articleRef, article.terms.netPriceCents), (item.name, 1234));

    await _tap(tester, _key('purchase-order-receive-confirm'));
    expect(tester.takeException(), isNull);
    expect(made().state, PurchaseOrderState.received);
  });
}
