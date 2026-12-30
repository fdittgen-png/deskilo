// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The put-away of a delivery starts from the variant the order names and says which one that is. Another one that arrived can be
// chosen and is what is sent; an ordered variant that is out of use is asked, never guessed, and so is a line that names none.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/purchase_match.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/purchase_order_stock_seam.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/domain/put_away_progress.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/purchase_order_stock_seam_impl.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/purchase_orders_app.dart';

final _en = AppLocalizationsEn();
final _today = DateTime(2026, 11, 4);

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

/// The Demo's receiving, which keeps what each put-away sent.
class _Receiving extends DemoStockReceivingCommands {
  _Receiving(super.workspaceId, super._orders, super._config, super._ledger);

  final sent = <PutAwayAllocation>[];

  @override
  Future<PutAwayResult> putAway(String workspaceId, String receiptId, List<PutAwayAllocation> allocations, String requestId) {
    sent.addAll(allocations);
    return super.putAway(workspaceId, receiptId, allocations, requestId);
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 9; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await _settle(tester);
}

/// Coffee beans in red and blue bags: an order of twelve kilograms that names the variant [ordered] ('' for none), its delivery
/// recorded, and the put-away of it opened. [retired] goes out of use between the order and the delivery.
Future<({_Receiving receiving, FakePurchaseOrderRepository orders})> _open(
  WidgetTester tester, {
  String ordered = '',
  String retired = '',
}) async {
  final config = DemoStockConfigCommands('ws-1');
  await config.saveDimension(
    'ws-1',
    dimension: const StockDimension(
      id: '',
      revision: 0,
      name: 'Bag',
      active: true,
      values: [StockDimensionValue(id: 'red', label: 'Red', active: true), StockDimensionValue(id: 'blue', label: 'Blue', active: true)],
    ),
    requestId: 'dimension',
  );
  final dimension = (await config.dimensions('ws-1')).firstWhere((d) => d.name == 'Bag').id;
  Future<void> inUse(String without) async => config.saveVariants(
    'ws-1',
    'demo-item-beans',
    variants: [
      for (final v in ['red', 'blue']) StockVariant(id: 'v-$v', values: {dimension: v}, priceCents: null, active: v != without, label: ''),
    ],
    expectedRevision: (await config.item('ws-1', 'demo-item-beans'))!.revision,
    requestId: 'variants$without',
  );
  await inUse('');
  final suppliers = FakeSupplierRepository();
  final alpha = await suppliers.save('ws-1', const SupplierDraft(name: 'Alpha'));
  final orders = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => _today)
    ..variantsOf = (_, item) async => [for (final v in await config.variants('ws-1', item)) (id: v.id!, label: v.label, active: v.active)];
  final o = await orders.save(
    'ws-1',
    'seed',
    PurchaseOrderDraft(
      supplierId: alpha,
      lines: [
        PurchaseOrderLineDraft(
          serviceId: 'demo-item-beans',
          description: 'Coffee beans',
          quantity: 12,
          unit: 'kg',
          unitPriceCents: 900,
          variantId: ordered.isEmpty ? null : 'v-$ordered',
          saysVariant: true,
        ),
      ],
    ),
  );
  await orders.markSent('ws-1', o.id, o.revision, 'sent');
  if (retired.isNotEmpty) await inUse(retired);
  final receiving = _Receiving('ws-1', orders, config, DemoStockLedger('ws-1', config));
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(purchaseOrdersApp([
    currentWorkspaceProvider.overrideWith((ref) async => _workspace),
    myMemberProvider.overrideWith((ref) async => null),
    myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageStock}),
    enabledFeaturesSyncProvider.overrideWithValue({
      WorkspaceFeature.purchases,
      WorkspaceFeature.purchaseOrders,
      WorkspaceFeature.stockManagement,
      WorkspaceFeature.stockReceiving,
    }),
    supplierRepositoryProvider.overrideWithValue(suppliers),
    purchaseOrderRepositoryProvider.overrideWithValue(orders),
    purchaseOrderStockSeamProvider.overrideWithValue(const StockPurchaseOrderSeam()),
    stockQueriesProvider.overrideWithValue(DemoStockQueries(DemoStockLedger('ws-1', config))),
    stockConfigCommandsProvider.overrideWithValue(config),
    stockReceivingCommandsProvider.overrideWithValue(receiving),
    servicesProvider.overrideWith((ref) async => const <ServiceItem>[]),
    clockProvider.overrideWithValue(FixedClock(_today)), realClockProvider.overrideWithValue(FixedClock(_today)),
  ]));
  await _settle(tester);
  await openOrder(tester, '2026-0001');
  await _tap(tester, 'purchase-order-receive-2026-0001');
  await _tap(tester, 'purchase-order-receive-also');
  await tester.enterText(_key('purchase-order-receive-line-1'), '12');
  await _tap(tester, 'purchase-order-receive-confirm');
  await _tap(tester, 'purchase-order-putaway-2026-0001-${orders.receipts.single.id}');
  return (receiving: receiving, orders: orders);
}

/// The variant the form has chosen; null while it asks.
String? _chosen(WidgetTester tester) => tester.widget<AppDropdownField<String?>>(_key('putaway-1-variant')).value;

void main() {
  testWidgets('it starts from the ordered variant, says it, and sends it', (tester) async {
    final (:receiving, :orders) = await _open(tester, ordered: 'red');
    expect(find.text(_en.stockPutAwayOrdered('Bag: Red')), findsOneWidget);
    expect(_chosen(tester), 'v-red');
    await _tap(tester, 'putaway-confirm');
    expect(receiving.sent.single.variantId, 'v-red');
    expect(orders.orders.single.lines.single.variantId, 'v-red');
  });

  testWidgets('another one that arrived is chosen and sent, and the order stays as it was', (tester) async {
    final (:receiving, :orders) = await _open(tester, ordered: 'red');
    await _tap(tester, 'putaway-1-variant');
    await tester.tap(find.text('Bag: Blue').last);
    await _settle(tester);
    await _tap(tester, 'putaway-confirm');
    expect(receiving.sent.single.variantId, 'v-blue');
    expect(orders.orders.single.lines.single.variantId, 'v-red');
  });

  testWidgets('an ordered variant out of use is asked, not guessed', (tester) async {
    final (:receiving, orders: _) = await _open(tester, ordered: 'red', retired: 'red');
    expect(find.text(_en.stockPutAwayOrdered('Bag: Red')), findsOneWidget, reason: 'what was ordered is still said');
    expect(_chosen(tester), isNull);
    await _tap(tester, 'putaway-1-variant');
    await tester.tap(find.text('Bag: Blue').last);
    await _settle(tester);
    await _tap(tester, 'putaway-confirm');
    expect(receiving.sent.single.variantId, 'v-blue');
  });

  test('what is left to put away of a delivery names the variant of its line', () {
    PurchaseOrderLine line(int no, String variant) =>
        PurchaseOrderLine(lineNo: no, description: 'Shirt', variant: variant, quantity: 2, unitPriceCents: 900);
    final order = PurchaseOrder(
      id: 'o',
      reference: 'PO-1',
      supplierId: 's',
      supplierName: 'Metro',
      state: PurchaseOrderState.received,
      currency: 'EUR',
      revision: 1,
      lines: [line(1, 'Colour: Red'), line(2, 'Colour: Blue'), line(3, '')],
    );
    final delivery = PurchaseOrderReceipt(
      id: 'r',
      orderId: 'o',
      receivedOn: DateTime(2026, 11, 4),
      lines: {for (final no in [1, 2, 3]) no: orderQuantityOf(2)},
    );
    expect([for (final p in progressOfDelivery(order, delivery, const [])) p.description], ['Shirt · Colour: Red', 'Shirt · Colour: Blue', 'Shirt']);
  });

  testWidgets('a line without one asks as before', (tester) async {
    await _open(tester);
    expect(_key('putaway-1-variant'), findsOneWidget);
    expect(_chosen(tester), isNull);
    expect(find.textContaining(_en.stockPutAwayOrdered('')), findsNothing);
  });
}
