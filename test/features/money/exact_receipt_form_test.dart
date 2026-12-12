// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4963 -- on the order's card, an order of 0.3 kg of beans received 0.1, then what is left: the form offers the 0.2
// left (in the member's own decimal mark, never 0.19999999999999998) and records it, so the order is received. With
// "also put away" the 0.3 kg are in stock, one movement per receipt line. A comma locale and a point locale agree.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/purchase_order_stock_seam.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/presentation/purchase_order_stock_seam_impl.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/purchase_orders_app.dart';

final _today = DateTime(2026, 11, 4);

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

typedef _World = ({FakePurchaseOrderRepository repo, FakeSupplierRepository suppliers, DemoStockConfigCommands config, DemoStockLedger ledger});

/// A sent order to Alpha of 0.3 kg of the shop's coffee beans.
Future<_World> _world() async {
  final suppliers = FakeSupplierRepository();
  final alpha = await suppliers.save('ws-1', const SupplierDraft(name: 'Alpha'));
  final repo = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => _today);
  final o = await repo.save(
    'ws-1',
    'seed',
    PurchaseOrderDraft(
      supplierId: alpha,
      lines: const [
        PurchaseOrderLineDraft(serviceId: 'demo-item-beans', description: 'Coffee beans', quantity: 0.3, unit: 'kg', unitPriceCents: 900),
      ],
    ),
  );
  await repo.markSent('ws-1', o.id, o.revision, 'sent');
  final config = DemoStockConfigCommands('ws-1');
  return (repo: repo, suppliers: suppliers, config: config, ledger: DemoStockLedger('ws-1', config));
}

Widget _app(_World w, String locale) => purchaseOrdersApp([
  appFormatProvider.overrideWithValue(AppFormat(locale: locale, currencyCode: 'EUR')),
  currentWorkspaceProvider.overrideWith((ref) async => _workspace),
  myMemberProvider.overrideWith((ref) async => null),
  myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageStock}),
  enabledFeaturesSyncProvider.overrideWithValue({
    WorkspaceFeature.purchases,
    WorkspaceFeature.purchaseOrders,
    WorkspaceFeature.stockManagement,
    WorkspaceFeature.stockReceiving,
  }),
  supplierRepositoryProvider.overrideWithValue(w.suppliers),
  purchaseOrderRepositoryProvider.overrideWithValue(w.repo),
  purchaseOrderStockSeamProvider.overrideWithValue(const StockPurchaseOrderSeam()),
  stockQueriesProvider.overrideWithValue(DemoStockQueries(w.ledger)),
  stockConfigCommandsProvider.overrideWithValue(w.config),
  stockReceivingCommandsProvider.overrideWithValue(DemoStockReceivingCommands('ws-1', w.repo, w.config, w.ledger)),
  servicesProvider.overrideWith((ref) async => const <ServiceItem>[]),
  clockProvider.overrideWithValue(FixedClock(_today)),
]);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

String _field(WidgetTester tester, String key) => tester
    .widget<TextField>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField)))
    .controller!
    .text;

/// Opens the delivery form, checks what it offers for the line, types [typed] when given, and records it.
Future<void> _receive(WidgetTester tester, {required String offered, String? typed, required bool putAway}) async {
  await _tap(tester, 'purchase-order-receive-2026-0001');
  expect(_field(tester, 'purchase-order-receive-line-1'), offered, reason: 'what is left, in the member\'s format');
  if (typed != null) await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), typed);
  if (putAway) await _tap(tester, 'purchase-order-receive-also');
  await _tap(tester, 'purchase-order-receive-confirm');
}

void main() {
  for (final (locale, mark) in [('en_GB', '.'), ('de_DE', ',')]) {
    for (final putAway in [false, true]) {
      testWidgets('$locale, ${putAway ? 'with' : 'without'} put-away: 0.1 then the 0.2 left of 0.3 kg is received', (tester) async {
        tester.view.physicalSize = const Size(1440, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final w = await _world();
        final before = w.ledger.balance('demo-item-beans', 'demo-place-main');
        final moves = w.ledger.movements.length;
        await tester.pumpWidget(_app(w, locale));
        await _settle(tester);
        await openOrder(tester, '2026-0001');
        await _settle(tester);
        await _receive(tester, offered: '0${mark}3', typed: '0${mark}1', putAway: putAway);
        expect(w.repo.orders.single.state, PurchaseOrderState.partlyReceived);
        await _receive(tester, offered: '0${mark}2', putAway: putAway);
        final o = w.repo.orders.single;
        expect((o.state, o.lines.single.remaining), (PurchaseOrderState.received, ExactQuantity.zero));
        expect(w.repo.receipts.map((r) => r.lines[1]?.text), ['0.1', '0.2']);
        expect(find.byKey(const ValueKey('purchase-order-receive-2026-0001')), findsNothing, reason: 'nothing is left to receive');
        final moved = w.ledger.balance('demo-item-beans', 'demo-place-main') - before;
        expect(moved, ExactQuantity.parse(putAway ? '0.3' : '0'));
        expect(w.ledger.movements.length - moves, putAway ? 2 : 0, reason: 'one movement per posted receipt line');
      });
    }
  }
}
