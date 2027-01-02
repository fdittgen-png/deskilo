// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What kind an order is, as the issuer meets it: an order says whether it is a
// sales, a return, a project or a retail order; a server that names no kind
// answers a sales order. The editor offers the kinds, the project order only
// while the project book is available (standalone invoicing on), and sends the
// kind with what it names as keys of the header. The order's page and its
// printed title name the kind; a sales order keeps the words it had. A return
// order offers neither delivery nor invoice, and the server's refusals of a
// return order are worded. The list filters by kind through the server.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _mugs = StandaloneLine(
  description: 'Mugs',
  quantity: '2',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: 'goods',
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// An order as the server answers it, with the kind keys of [kind] (none: a server before the kinds).
Map<String, Object?> _wire({Map<String, Object?> kind = const {}}) => {
  'order_id': 'o-2',
  'subject_id': 'c-1',
  'reference': 'ORD-2026-0002',
  'status': 'confirmed',
  ...kind,
  'revisions': const <Object?>[],
};

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens [screen] over a fake holding a confirmed order (order-1, ORD-2026-0001) of Atelier Lumi and a confirmed return
/// order of it (order-2, ORD-2026-0002), with [features] on and one project in the project book.
Future<({FakeCustomerOrderRepository orders, String workspaceId, ProviderContainer container})> _open(
  WidgetTester tester,
  Widget screen, {
  Set<WorkspaceFeature> features = const {
    WorkspaceFeature.standaloneInvoicing,
    WorkspaceFeature.salesOrders,
    WorkspaceFeature.goodsDelivery,
  },
}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 20, 9));
  final customers = FakeBillingCustomerRepository();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => screen),
      GoRoute(path: '/money/orders', builder: (_, _) => const Text('list-page')),
      GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('detail-${s.pathParameters['id']}')),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
      enabledFeaturesSyncProvider.overrideWithValue(features),
      projectCommandProvider.overrideWithValue(
        (_, _, _) async => {
          'projects': [
            {'id': 'p-1', 'customer': 'c-1', 'title': 'Shop fitting', 'category': 'Works', 'starts': '2026-01-01'},
          ],
          'entries': const <Object?>[],
        },
      ),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(workspaceId, _lumi);
  orders
    ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 16))
    ..seedConfirmed(
      workspaceId,
      subjectId: 'c-1',
      lines: const [_mugs],
      orderedOn: DateTime(2026, 12, 18),
      kind: const DemoOrderKind(type: OrderType.returnOrder, returnsOrderId: 'order-1'),
    );
  container
    ..invalidate(customerOrderPagesProvider)
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-2')));
  await _settle(tester);
  return (orders: orders, workspaceId: workspaceId, container: container);
}

/// Opens the order type picker of the editor and answers which kinds it offers.
Future<List<OrderType>> _offeredTypes(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('order-type')));
  await tester.tap(find.byKey(const ValueKey('order-type')));
  await _settle(tester);
  final offered = [
    for (final type in OrderType.values)
      if (find.byKey(ValueKey('order-type-${type.wire}')).evaluate().isNotEmpty) type,
  ];
  // the menu closes without a choice
  await tester.tapAt(Offset.zero);
  await _settle(tester);
  return offered;
}

void main() {
  test('a server that names no kind answers a sales order; each kind is read by its word', () {
    final old = CustomerOrder.fromJson(_wire());
    expect(old.type, OrderType.sales);
    expect(old.returnsOrderId, isNull);
    final returned = CustomerOrder.fromJson(
      _wire(kind: {'order_type': 'return', 'returns_order_id': 'o-1', 'returns_order_reference': 'ORD-2026-0001'}),
    );
    expect(returned.type, OrderType.returnOrder);
    expect((returned.returnsOrderId, returned.returnsOrderReference), ('o-1', 'ORD-2026-0001'));
    final project = CustomerOrder.fromJson(
      _wire(kind: {'order_type': 'project', 'project_id': 'p-1', 'project_title': 'Shop fitting'}),
    );
    expect((project.type, project.projectId, project.projectTitle), (OrderType.project, 'p-1', 'Shop fitting'));
    expect(CustomerOrder.fromJson(_wire(kind: {'order_type': 'retail'})).type, OrderType.retail);
    expect([for (final t in OrderType.values) t.wire], ['sales', 'return', 'project', 'retail']);
  });

  test('the kind travels as keys of the header, beside the keys it already held', () {
    const held = CustomerOrderHeader({'later': 'kept'});
    final asReturn = held.withKind(OrderType.returnOrder, returnsOrderId: 'o-1');
    expect(asReturn.toWire(), {'later': 'kept', 'order_type': 'return', 'returns_order_id': 'o-1', 'project_id': null});
    expect((asReturn.type, asReturn.returnsOrderId), (OrderType.returnOrder, 'o-1'));
    expect(held.type, OrderType.sales, reason: 'a header without the kind reads the default');
  });

  test('the refusals of a return order are worded, each its own', () {
    final notMoved = orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.returnNotMoved));
    final exceeds = orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.returnExceeds));
    expect(notMoved, _en.orderReturnNotMoved);
    expect(exceeds, _en.orderReturnExceeds);
    expect(
      orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.incomplete, missing: ['returns_order_id'])),
      _en.orderIncomplete(_en.orderTypeFactReturns),
    );
  });

  testWidgets('the type picker hides the project order while the project book is off', (tester) async {
    // orders without invoices: a business that worked so before the need was known, and has no project book
    await _open(
      tester,
      const CustomerOrderEditorScreen(orderId: newOrderId),
      features: const {WorkspaceFeature.salesOrders, WorkspaceFeature.goodsDelivery},
    );
    expect(await _offeredTypes(tester), [OrderType.sales, OrderType.returnOrder, OrderType.retail]);
  });

  testWidgets('the type picker offers the project order while the project book is on', (tester) async {
    await _open(
      tester,
      const CustomerOrderEditorScreen(orderId: newOrderId),
      features: const {WorkspaceFeature.salesOrders, WorkspaceFeature.standaloneInvoicing},
    );
    expect(await _offeredTypes(tester), OrderType.values);
  });

  testWidgets('the record and the print title name a return order; a sales order keeps its words', (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-2'));
    final returned = await setup.orders.orderById(setup.workspaceId, 'order-2');
    expect(find.text(_en.orderTypedTitle(_en.orderTypeReturn, 'ORD-2026-0002')), findsWidgets);
    expect(find.byKey(const ValueKey('order-returns')), findsOneWidget);
    expect(find.text(_en.orderReturnsLine('ORD-2026-0001')), findsOneWidget);
    expect(orderDocumentTitle(_en, returned), _en.orderTypedTitle(_en.orderTypeReturn, 'ORD-2026-0002'));
    // a return order is a document: nothing is delivered from it and it is not invoiced
    expect(find.byKey(const ValueKey('order-invoice')), findsNothing);
    expect(find.byKey(const ValueKey('goods-delivery')), findsNothing);

    final sold = await setup.orders.orderById(setup.workspaceId, 'order-1');
    expect(orderDocumentTitle(_en, sold), _en.reportDocOrderTitle('ORD-2026-0001'));
    expect(orderPageTitle(_en, sold), _en.orderPageTitle('ORD-2026-0001'));
  });

  testWidgets('the list filters by kind through the server', (tester) async {
    final setup = await _open(tester, const CustomerOrdersScreen());
    expect(find.text('ORD-2026-0001'), findsWidgets);
    expect(find.text('ORD-2026-0002'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('orders-type-filter')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('orders-type-return')).last);
    await _settle(tester);
    expect(find.text('ORD-2026-0002'), findsWidgets);
    expect(find.text('ORD-2026-0001'), findsNothing);
    expect(setup.orders.pagesAsked.last.query.type, OrderType.returnOrder.wire);
  });

  test('the Demo refuses a return order of another customer, and its invoice', () async {
    final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 20))
      ..seedConfirmed('ws', subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 16))
      ..seedConfirmed(
        'ws',
        subjectId: 'c-1',
        lines: const [_mugs],
        orderedOn: DateTime(2026, 12, 18),
        kind: const DemoOrderKind(type: OrderType.returnOrder, returnsOrderId: 'order-1'),
      );
    await expectLater(
      orders.saveDraft(
        'ws',
        input: OrderDraftInput(
          subjectId: 'c-2',
          lines: const [_mugs],
          header: const CustomerOrderHeader().withKind(OrderType.returnOrder, returnsOrderId: 'order-1'),
        ),
      ),
      throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', ['returns_order_id'])),
    );
    await expectLater(
      orders.prepareInvoice('ws', 'order-2', serviceDate: DateTime(2026, 12, 20), dueOn: DateTime(2027, 1, 19)),
      throwsA(isA<OrderRefusal>().having((r) => r.kind, 'kind', OrderRefusalKind.returnNotMoved)),
    );
  });
}
