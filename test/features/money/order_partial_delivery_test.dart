// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Partial delivery of a sales order as a person meets it: the one control on a line, an order, a customer and a group
// names what it inherits and from where, and what is chosen is saved; the delivery sheet fills and locks a stopped line and
// says why; the order list filters the orders delivered in part and shows what is left to deliver as a view of its own;
// with goods deliveries switched off there is no control and no view.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_section.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_sheet.dart';
import 'package:deskilo/features/money/presentation/orders/order_backlog_view.dart';
import 'package:deskilo/features/money/presentation/orders/order_delivery_sheet.dart';
import 'package:deskilo/features/money/presentation/orders/partial_delivery_field.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_groups_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';
final _en = AppLocalizationsEn();
final _now = DateTime(2026, 11, 21);
ExactQuantity _q(String text) => ExactQuantity.parse(text);

const _beans = StandaloneLine(
  description: 'Beans',
  quantity: '5',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: 'goods',
  itemId: 'item-beans',
);
const _cups = StandaloneLine(
  description: 'Cups',
  quantity: '3',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '4',
  supply: 'goods',
  itemId: 'item-cups',
);

/// The customer c-1 of the resellers, whose group stops partial deliveries.
FakeBillingCustomerRepository _customers() {
  final repo = FakeBillingCustomerRepository()
    ..seed(
      _ws,
      const BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi')),
    );
  repo.groups.seed(_ws, const CustomerGroup(id: 'g-1', code: 'RESALE', name: 'Resellers'), members: ['c-1']);
  repo.policies.say(SalesPolicyScope.group, 'g-1', allowed: false);
  return repo;
}

/// The orders of c-1: order-1 with beans and cups confirmed.
FakeCustomerOrderRepository _orders(FakeBillingCustomerRepository customers) => FakeCustomerOrderRepository(clock: () => _now)
  ..partialDeliveryOf = ((ws, id) => customers.policies.holds(ws, SalesPolicyScope.customer, id))
  ..seedConfirmed(_ws, subjectId: 'c-1', lines: const [_beans, _cups], orderedOn: _now);

/// Opens [page] at desk width, with goods deliveries on or off.
Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required FakeBillingCustomerRepository customers,
  FakeCustomerOrderRepository? orders,
  bool deliveries = true,
}) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // a page opened after another starts over, with its own providers
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => page),
        GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('detail-${s.pathParameters['id']}')),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      if (orders != null) customerOrderRepositoryProvider.overrideWithValue(orders),
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in WorkspaceFeature.values)
          // nobody is filming: a customer's form can be saved
          if (f != WorkspaceFeature.recordingPrivacy && (deliveries || f != WorkspaceFeature.goodsDelivery)) f,
      }),
    ],
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  final target = find.byKey(key).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The delivery that a server answers for lines of 5 beans and 3 cups, of which [source] stops `lines`.
OrderDelivery _stopped(SalesPolicySource source, {required Set<String> lines, required bool together}) => OrderDelivery(
  state: OrderDeliveryState.none,
  lines: [
    for (final (id, quantity) in [('l1', '5'), ('l2', '3')])
      OrderDeliveryLine(
        lineId: id,
        ordered: _q(quantity),
        delivered: ExactQuantity.zero,
        left: _q(quantity),
        partial: lines.contains(id) ? PartialDelivery(allowed: false, source: source) : PartialDelivery.standard,
        together: together,
      ),
  ],
);

/// Keeps what was sent.
class _Port implements GoodsDeliveryPort {
  final sent = <Map<String, String>>[];

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async => const [];

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) async {
    sent.add({for (final e in lines.entries) e.key: e.value.text});
    return const DeliveryMade(deliveryId: 'd1', replayed: false);
  }

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => const DeliveryFacts();

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

/// Opens the delivery sheet of an order whose lines the server answered with [delivery].
Future<_Port> _sheet(WidgetTester tester, OrderDelivery delivery) async {
  final port = await _section(tester, delivery);
  await _tap(tester, const ValueKey('goods-deliver'));
  return port;
}

/// Shows the goods of an order whose lines the server answered with [delivery].
Future<_Port> _section(WidgetTester tester, OrderDelivery delivery) async {
  final port = _Port();
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: GoodsDeliverySection(
          workspaceId: _ws,
          source: GoodsDeliverySource.order,
          sourceId: 'order-1',
          lines: [(lineId: 'l1', label: 'Beans', quantity: _q('5')), (lineId: 'l2', label: 'Cups', quantity: _q('3'))],
          canDeliver: true,
          delivery: delivery,
        ),
      ),
    ),
    size: const Size(390, 844),
    overrides: [...standardTestOverrides(), goodsDeliveryPortProvider.overrideWithValue(port)],
  );
  await tester.pumpAndSettle();
  return port;
}

/// The delivery of an order with one line of 5 beans, as a server says it with the words [state] and [source].
OrderDelivery _answered({String? state, String? source}) => OrderDelivery.fromJson(
  JsonReader({
    'state': ?state,
    'lines': [
      {'line_id': 'l1', 'ordered': '5', 'delivered': '0', 'left': '5', 'allowed': false, 'source': ?source, 'together': false},
    ],
  }),
)!;

EditableText _field(WidgetTester tester, String line) => tester.widget<EditableText>(
  find.descendant(of: find.byKey(ValueKey('goods-deliver-$line')), matching: find.byType(EditableText)),
);

void main() {
  final byGroup = _en.partialDeliveryInheritedStopped(_en.partialDeliverySourceGroup);

  testWidgets('the order and its line name what they inherit; a word on the order reaches the line and is saved', (tester) async {
    final customers = _customers();
    final orders = _orders(customers)
      ..seedDraft(_ws, subjectId: 'c-1', lines: const [_beans], orderedOn: _now);
    await _pump(tester, const CustomerOrderEditorScreen(orderId: 'order-2'), customers: customers, orders: orders);
    await openLine(tester, 0);
    expect(find.text(byGroup), findsNWidgets(2), reason: 'on the order and on its line');

    await _tap(tester, const ValueKey('order-partial-delivery'));
    await _tap(tester, const ValueKey('order-partial-delivery-allow'));
    expect(find.text(_en.partialDeliveryInheritedAllowed(_en.partialDeliverySourceOrder)), findsOneWidget);

    await _tap(tester, const ValueKey('order-line-0-partial-delivery'));
    await _tap(tester, const ValueKey('order-line-0-partial-delivery-stop'));
    await _tap(tester, const ValueKey('order-save-draft'));
    final saved = (await orders.orderById(_ws, 'order-2')).draft!;
    expect(saved.header.policies.partialDelivery, isTrue);
    expect(saved.lines.single.policies.partialDelivery, isFalse);
  });

  testWidgets('a customer and a group say their own word, and inherit again', (tester) async {
    final customers = _customers();
    PartialDelivery holds() => customers.policies.holds(_ws, SalesPolicyScope.customer, 'c-1');
    await _pump(tester, const BillingCustomersScreen(), customers: customers);
    await _tap(tester, const ValueKey('billing-customer-row-c-1'));
    await _tap(tester, const ValueKey('billing-customer-edit'));
    expect(find.text(byGroup), findsOneWidget);
    await _tap(tester, const ValueKey('customer-partial-delivery'));
    await _tap(tester, const ValueKey('customer-partial-delivery-allow'));
    await _tap(tester, const ValueKey('billing-customer-save'));
    expect((holds().allowed, holds().source), (true, SalesPolicySource.customer));

    customers.policies.say(SalesPolicyScope.customer, 'c-1', allowed: null);
    await _pump(tester, const CustomerGroupsScreen(), customers: customers);
    await _tap(tester, const ValueKey('customer-group-open-g-1'));
    await _tap(tester, const ValueKey('group-partial-delivery'));
    await _tap(tester, const ValueKey('group-partial-delivery-inherit'));
    await _tap(tester, const ValueKey('customer-group-save'));
    expect((holds().allowed, holds().source), (true, SalesPolicySource.standard));
  });

  testWidgets('the order stops its delivery charges at once in the block, and a goods line is taken out', (tester) async {
    final customers = _customers();
    final orders = _orders(customers)
      ..seedDraft(_ws, subjectId: 'c-1', lines: const [_beans], orderedOn: _now);
    await _pump(tester, const CustomerOrderEditorScreen(orderId: 'order-2'), customers: customers, orders: orders);
    await openLine(tester, 0);
    final charged = _en.deliveryChargesPolicyInheritedAllowed(_en.partialDeliverySourceDefault);
    expect(find.text(charged), findsNWidgets(2), reason: 'on the order and on its line');
    expect(find.byKey(const ValueKey('order-charges-stopped')), findsNothing);

    await _tap(tester, const ValueKey('order-delivery-charges'));
    await _tap(tester, const ValueKey('order-delivery-charges-stop'));
    expect(find.text(_en.documentChargesStoppedBy(_en.partialDeliverySourceOrder)), findsOneWidget);
    expect(find.text(_en.deliveryChargesPolicyInheritedStopped(_en.partialDeliverySourceOrder)), findsOneWidget);

    await _tap(tester, const ValueKey('order-line-0-delivery-charges'));
    expect(find.byKey(const ValueKey('order-line-0-delivery-charges-allow')), findsNothing, reason: 'a line cannot ask for them');
    await _tap(tester, const ValueKey('order-line-0-delivery-charges-stop'));
    await _tap(tester, const ValueKey('order-save-draft'));
    final saved = (await orders.orderById(_ws, 'order-2')).draft!;
    expect((saved.header.policies.deliveryCharges, saved.header.policies.partialDelivery), (false, null));
    expect((saved.lines.single.policies.deliveryCharges, saved.lines.single.policies.partialDelivery), (false, null));
  });

  testWidgets('a customer and a group stop the delivery charges; one not kept is said and saved again', (tester) async {
    final customers = _customers();
    Future<PartialDelivery> holds() => customers.policies.deliveryCharges(_ws, SalesPolicyScope.customer, 'c-1');
    await _pump(tester, const CustomerGroupsScreen(), customers: customers);
    await _tap(tester, const ValueKey('customer-group-open-g-1'));
    await _tap(tester, const ValueKey('group-delivery-charges'));
    await _tap(tester, const ValueKey('group-delivery-charges-stop'));
    await _tap(tester, const ValueKey('customer-group-save'));
    expect(((await holds()).allowed, (await holds()).source), (false, SalesPolicySource.group));

    await _pump(tester, const BillingCustomersScreen(), customers: customers);
    await _tap(tester, const ValueKey('billing-customer-row-c-1'));
    await _tap(tester, const ValueKey('billing-customer-edit'));
    await tester.ensureVisible(find.byKey(const ValueKey('customer-delivery-charges'), skipOffstage: false));
    await tester.pumpAndSettle();
    expect(find.text(_en.deliveryChargesPolicyInheritedStopped(_en.partialDeliverySourceGroup)), findsOneWidget);
    await _tap(tester, const ValueKey('customer-delivery-charges'));
    await _tap(tester, const ValueKey('customer-delivery-charges-allow'));
    customers.policies.failNext = StateError('no answer');
    await _tap(tester, const ValueKey('billing-customer-save'));
    expect(find.text(_en.billingCustomerDeliveryChargesNotSaved), findsOneWidget);
    expect((await holds()).source, SalesPolicySource.group);
    await _tap(tester, const ValueKey('billing-customer-save'));
    expect(((await holds()).allowed, (await holds()).source), (true, SalesPolicySource.customer));
    expect(customers.policies.holds(_ws, SalesPolicyScope.customer, 'c-1').source, SalesPolicySource.group);
  });

  testWidgets('an order stopped as a whole: every line is filled and locked, and says why', (tester) async {
    final port = await _sheet(tester, _stopped(SalesPolicySource.group, lines: {'l1', 'l2'}, together: true));
    expect((_field(tester, 'l1').readOnly, _field(tester, 'l1').controller.text), (true, '5'));
    expect(_field(tester, 'l2').readOnly, isTrue);
    expect(find.textContaining(_en.goodsLineWhole(_en.partialDeliverySourceGroup)), findsWidgets);
    expect(find.byKey(const ValueKey('goods-deliver-now-l1')), findsNothing, reason: 'no line stays behind');
    await _tap(tester, const ValueKey('goods-deliver-submit'));
    expect(port.sent, [
      {'l1': '5', 'l2': '3'},
    ]);
  });

  testWidgets('one stopped line: it leaves whole or waits, the other takes a part', (tester) async {
    final port = await _sheet(tester, _stopped(SalesPolicySource.line, lines: {'l2'}, together: false));
    expect((_field(tester, 'l1').readOnly, _field(tester, 'l2').readOnly), (false, true));
    await tester.enterText(find.descendant(of: find.byKey(const ValueKey('goods-deliver-l1')), matching: find.byType(EditableText)), '2');
    await _tap(tester, const ValueKey('goods-deliver-now-l2'));
    expect(find.byKey(const ValueKey('goods-deliver-l2')), findsNothing);
    await _tap(tester, const ValueKey('goods-deliver-submit'));
    expect(port.sent, [
      {'l1': '2'},
    ]);
  });

  test('the policies of an order keep every yes and no, also of a word this app does not know', () {
    final policies = SalesPolicies.fromJson(const {'partial_delivery': false, 'gift_wrap': true, 'note': 'x', 'none': null});
    expect(policies.toWire(), {'partial_delivery': false, 'gift_wrap': true});
    expect(policies.withPartialDelivery(allowed: null).toWire(), {'gift_wrap': true});
    for (final raw in [null, 'x', 3, const [true]]) {
      expect(SalesPolicies.fromJson(raw).toWire(), isNull, reason: '$raw is no object');
    }
  });

  test('a level or a state the server does not name is the default; one this app does not know keeps its word', () {
    final silent = _answered();
    expect((silent.state, silent.lines.single.partial.source), (OrderDeliveryState.none, SalesPolicySource.standard));
    final held = _answered(state: 'on_hold', source: 'region');
    expect((held.state, held.stateWord), (OrderDeliveryState.unknown, 'on_hold'));
    final partial = held.lines.single.partial;
    expect((partial.source, partial.sourceWord, partial.allowed), (SalesPolicySource.unknown, 'region', false));
    expect(partialDeliverySourceText(_en, partial), _en.partialDeliverySourceUnknown('region'));
    expect(deliveryStateChip(_en, held.state, word: held.stateWord)!.label, _en.orderDeliveryUnknown('on_hold'));
    final customer = PartialDelivery.fromPolicies(const {
      'partial_delivery': {'allowed': false, 'source': 'region', 'own': false},
    });
    expect((customer.source, customer.sourceWord, customer.own), (SalesPolicySource.unknown, 'region', false));
  });

  testWidgets('a delivery state this app does not know is said, and no delivery is offered on it', (tester) async {
    await _section(tester, _answered(state: 'on_hold', source: 'line'));
    expect(find.text(_en.orderDeliveryUnknown('on_hold')), findsOneWidget);
    expect(find.byKey(const ValueKey('goods-deliver')), findsNothing);
  });

  testWidgets('the delivery sheet names a level this app does not know by its word, and the line stays locked', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showGoodsDeliverySheet(
            context,
            document: (workspaceId: _ws, source: GoodsDeliverySource.order, sourceId: 'order-1'),
            open: [DeliverableLine(lineId: 'l1', label: 'Beans', ordered: _q('5'), delivered: ExactQuantity.zero)],
            delivery: _answered(state: 'none', source: 'region'),
          ),
          child: const Text('open'),
        ),
      ),
      size: const Size(390, 844),
      overrides: [...standardTestOverrides(), goodsDeliveryPortProvider.overrideWithValue(_Port())],
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect((_field(tester, 'l1').readOnly, _field(tester, 'l1').controller.text), (true, '5'));
    expect(find.textContaining(_en.goodsLineWhole(_en.partialDeliverySourceUnknown('region'))), findsWidgets);
  });

  testWidgets('what was credited before it left is no more to deliver in the sheet of an order', (tester) async {
    OrderDelivery answered(String? credited) => OrderDelivery.fromJson(JsonReader.of({
      'state': 'partial',
      'lines': [
        {'line_id': 'l1', 'ordered': '6', 'delivered': '2', 'left': '1', 'credited': ?credited, 'allowed': true},
      ],
    }))!;
    expect(answered(null).lines.single.credited, isNull, reason: 'a server that does not say it');
    final orders = _orders(_customers());
    final order = await orders.orderById(_ws, 'order-1');
    final credited = CustomerOrder(
      id: order.id, subjectId: order.subjectId, reference: order.reference, status: OrderStatus.invoiced,
      revisions: order.revisions, delivery: answered('3'), //
    );
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showOrderDeliverySheet(context, workspaceId: _ws, order: credited),
          child: const Text('open'),
        ),
      ),
      size: const Size(390, 844),
      overrides: [...standardTestOverrides(), goodsDeliveryPortProvider.overrideWithValue(_Port())],
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(_field(tester, 'l1').controller.text, '1');
  });

  testWidgets('the list filters the orders delivered in part and shows what is left to deliver', (tester) async {
    final customers = _customers();
    final orders = _orders(customers)
      ..seedConfirmed(_ws, subjectId: 'c-1', lines: const [_cups], orderedOn: _now);
    final beans = orders.linesInForce(_ws, 'order-1').first.lineId!;
    orders.deliveredOf = (order, _) => order == 'order-1' ? {beans: _q('2')} : const {};
    await _pump(tester, const CustomerOrdersScreen(), customers: customers, orders: orders);
    expect(find.text(_en.orderDeliveryPartial), findsWidgets);
    await _tap(tester, const ValueKey('records-chip-part-delivered'));
    expect(find.text('ORD-2026-0001'), findsOneWidget);
    expect(find.text('ORD-2026-0002'), findsNothing);

    await tester.tap(find.text(_en.ordersRemainingToDeliver));
    await tester.pumpAndSettle();
    expect(find.text(_en.ordersRemainingOf('3', '5 pc')), findsOneWidget, reason: 'the beans left');
    expect(find.text(_en.ordersRemainingOf('3', '3 pc')), findsNWidgets(2), reason: 'the cups of both orders');
    expect(find.text(_en.goodsLineWhole(_en.partialDeliverySourceGroup)), findsNWidgets(3));
    await tester.tap(find.text('Beans'));
    await tester.pumpAndSettle();
    expect(find.text('detail-order-1'), findsOneWidget);
  });

  testWidgets('without goods deliveries there is no control and no view', (tester) async {
    final customers = _customers();
    final orders = _orders(customers)
      ..seedDraft(_ws, subjectId: 'c-1', lines: const [_beans], orderedOn: _now);
    await _pump(tester, const CustomerOrderEditorScreen(orderId: 'order-2'), customers: customers, orders: orders, deliveries: false);
    await openLine(tester, 0);
    expect(find.byKey(const ValueKey('order-line-0-wanted-by-field')), findsOneWidget, reason: 'the editor is open');
    expect(find.text(_en.partialDeliveryField), findsNothing);

    await _pump(tester, const CustomerOrdersScreen(), customers: customers, orders: orders, deliveries: false);
    expect(find.text('ORD-2026-0001'), findsOneWidget);
    expect(find.byKey(const ValueKey('orders-view')), findsNothing);
    expect(find.byKey(const ValueKey('records-chip-part-delivered')), findsNothing);

    await _pump(tester, const CustomerGroupsScreen(), customers: customers, deliveries: false);
    await _tap(tester, const ValueKey('customer-group-open-g-1'));
    expect(find.byKey(const ValueKey('customer-group-save')), findsOneWidget);
    expect(find.byKey(const ValueKey('group-partial-delivery')), findsNothing);
  });
}
