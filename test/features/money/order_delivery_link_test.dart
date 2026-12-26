// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The history of an order leads to what it names: a delivery to its row on the same page, the invoice to its page.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _now = DateTime(2026, 10, 5);

/// Answers the deliveries of the order: its two, or a refusal while [fails].
class _Port implements GoodsDeliveryPort {
  _Port({this.fails = false});

  final bool fails;

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async {
    if (fails) throw StateError('not read');
    return [
      for (final (id, n) in const [('d1', '5'), ('d2', '3')])
        GoodsDelivery(id: id, deliveredAt: _now, lines: {'mugs': ExactQuantity.parse(n)}),
    ];
  }

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) => throw UnimplementedError();

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => const DeliveryFacts();

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

/// Lets the futures and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the page of an order of mugs with two deliveries in its history, on a phone's height.
Future<void> _open(WidgetTester tester, {bool fails = false, bool deliveriesOn = true}) async {
  tester.view.physicalSize = const Size(390, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final orders = FakeCustomerOrderRepository(clock: () => _now);
  Widget page = const SizedBox();
  late StateSetter show;
  await pumpApp(
    tester,
    StatefulBuilder(
      builder: (_, set) {
        show = set;
        return page;
      },
    ),
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      goodsDeliveryPortProvider.overrideWithValue(_Port(fails: fails)),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.salesOrders,
        if (deliveriesOn) WorkspaceFeature.goodsDelivery,
      }),
    ],
  );
  final container = ProviderScope.containerOf(tester.element(find.byType(StatefulBuilder).first))
    ..listen(currentWorkspaceProvider, (_, _) {});
  await _settle(tester);
  orders
    ..seedConfirmed(
      container.read(currentWorkspaceProvider).value!.id,
      subjectId: 'c-1',
      lines: const [
        StandaloneLine(
          lineId: 'mugs',
          description: 'Mugs',
          quantity: '20',
          unitCode: 'C62',
          unitLabel: 'piece',
          unitPrice: '10',
          supply: 'goods',
        ),
      ],
      orderedOn: _now,
    )
    ..noteDelivered('order-1', 'd1', _now)
    ..noteDelivered('order-1', 'd2', _now);
  show(() => page = const CustomerOrderScreen(orderId: 'order-1'));
  await _settle(tester);
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Whether the row of the delivery [id] has the focus.
bool _focused(WidgetTester tester, String id) =>
    Focus.of(tester.element(find.descendant(of: _key('goods-delivery-$id'), matching: find.byType(ListTile)))).hasPrimaryFocus;

void main() {
  testWidgets('the delivery in the history leads to its row, in sight and with the focus', (tester) async {
    await _open(tester);
    // newest first: the first delivery is the lower one
    final event = _key('order-event-delivery-1');
    await tester.ensureVisible(event);
    await tester.pump();
    await tester.tap(event);
    await _settle(tester);
    expect(_focused(tester, 'd1'), isTrue);
    expect(_focused(tester, 'd2'), isFalse);
    expect(_key('goods-delivery-d1').hitTestable(), findsOneWidget);
  });

  testWidgets('deliveries that were not read: the link leads to the section that says so', (tester) async {
    await _open(tester, fails: true);
    final event = _key('order-event-delivery-0');
    await tester.ensureVisible(event);
    await tester.pump();
    await tester.tap(event);
    await _settle(tester);
    expect(find.text(_en.goodsToDeliverTitle).hitTestable(), findsOneWidget);
  });

  testWidgets('without goods deliveries on the page the event is words only', (tester) async {
    await _open(tester, deliveriesOn: false);
    expect(_key('order-event-delivery-0'), findsNothing);
    expect(find.text(_en.orderEventDelivered), findsNWidgets(2));
  });
}
