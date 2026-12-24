// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo workspace does what the server does: goods brought back from the wholesaler are typed as an order, "Already here" sends and
// receives it, the goods are in stock, and the new price is the supplier's article the next time.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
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
