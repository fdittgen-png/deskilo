// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of an accepted quote and of a confirmed order offers one press for order, delivery and invoice, and says what is
// missing when a step does not go through.
import 'dart:async';

import 'package:deskilo/app/goods_leave_from.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/ui/form_kit.dart' show AppDateField;
import 'package:deskilo/features/money/domain/all_at_once.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/stock/presentation/delivery_scan_field.dart' show deliveryCodesFromStock, deliveryScannerFromStock;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/at_once_desk.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
Finder _key(String key) => find.byKey(ValueKey(key));

/// What the app puts behind the seams of the sheets; this test answers in their place.
final _seams = [goodsLeaveFromApp, goodsInStockApp, deliveryScannerFromStock, deliveryCodesFromStock];

/// A scan field that takes every code for a piece of the caps.
Widget _scanner(ValueChanged<ScannedGoods> onGoods, {String? error}) => TextField(
  key: const ValueKey('scan'),
  onSubmitted: (code) => onGoods(ScannedGoods(kind: ScannedGoodsKind.piece, code: code, itemId: 'cap')),
);

/// Lets the futures and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the accepted quote of three goods, with [mugs] and two caps in stock at MAIN; the stock answers after [slow].
Future<(AtOnceDesk, GoRouter)> _open(WidgetTester tester, {String mugs = '25', Future<void>? slow}) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final desk = AtOnceDesk();
  final stock = {'mug': mugs, 'cap': '2'};
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold()),
      GoRoute(path: '/quote', builder: (_, _) => const CustomerQuoteScreen(quoteId: 'quote-1')),
      GoRoute(path: '/money/orders/:id', builder: (_, s) => CustomerOrderScreen(orderId: s.pathParameters['id']!)),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      for (final o in standardTestOverrides())
        if (!_seams.any((s) => identical(s, o))) o,
      goodsLeaveFromProvider.overrideWithValue('MAIN'),
      goodsInStockProvider.overrideWith(
        (ref, item) async {
          await slow;
          return <PlaceStock>[(itemId: item, variantId: null, quantity: ExactQuantity.parse(stock[item]!), unit: 'C62')];
        },
      ),
      goodsDeliveryPortProvider.overrideWithValue(desk.port),
      deliveryCodesReadableProvider.overrideWith((ref) => true),
      deliveryScannerProvider.overrideWith((ref) => _scanner),
      businessDayProvider.overrideWithValue(AtOnceDesk.day),
      customerQuoteRepositoryProvider.overrideWithValue(desk.quotes),
      customerOrderRepositoryProvider.overrideWithValue(desk.orders),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
      enabledFeaturesSyncProvider.overrideWithValue(const {
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.billingCustomers,
        WorkspaceFeature.customerQuotes,
        WorkspaceFeature.salesOrders,
        WorkspaceFeature.goodsDelivery,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
    ..listen(currentWorkspaceProvider, (_, _) {});
  await _settle(tester);
  await desk.accept(container.read(currentWorkspaceProvider).value!.id);
  router.go('/quote');
  await _settle(tester);
  return (desk, router);
}

/// The one order the press made.
Future<CustomerOrder> _order(AtOnceDesk desk, WidgetTester tester) async {
  final workspace = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(currentWorkspaceProvider);
  return desk.orders.orderById(workspace.value!.id, 'order-1');
}

void main() {
  testWidgets('two presses (showAllAtOnce) make order, delivery and invoice; the second press twice makes nothing twice', (tester) async {
    final (desk, _) = await _open(tester);
    await tester.tap(_key('quote-all-at-once'));
    await _settle(tester);
    final said = tester.widget<Text>(_key('at-once-said')).data!;
    expect(said, startsWith('Order, delivery of 3 lines today from MAIN, invoice '));
    expect(said, allOf(contains('324.00'), endsWith('incl. VAT')));
    await tester.tap(_key('at-once-submit'));
    await tester.tap(_key('at-once-submit'), warnIfMissed: false);
    await _settle(tester);
    desk.expectOnce();
    expect((await _order(desk, tester)).status, OrderStatus.invoiced);
    expect(find.byType(CustomerOrderScreen), findsOneWidget, reason: 'the order is opened');
  });

  testWidgets('too little stock: the single steps stand as before', (tester) async {
    await _open(tester, mugs: '24');
    expect(_key('quote-all-at-once'), findsNothing);
    expect(_key('quote-make-order'), findsOneWidget);
  });

  /// Whether the button [key] of the page can be pressed.
  bool awake(WidgetTester tester, String key) =>
      tester.widget<ButtonStyleButton>(find.descendant(of: _key(key), matching: find.bySubtype<ButtonStyleButton>(), matchRoot: true)).enabled;

  testWidgets('while the stock is read the one press keeps its place and rests, and no button moves when it comes', (tester) async {
    final stock = Completer<void>();
    await _open(tester, slow: stock.future);
    expect(awake(tester, 'quote-all-at-once'), isFalse);
    expect(awake(tester, 'quote-make-order'), isFalse, reason: 'it may still move');
    final before = [for (final k in ['quote-all-at-once', 'quote-make-order']) tester.getRect(_key(k))];
    stock.complete();
    await _settle(tester);
    expect(awake(tester, 'quote-all-at-once'), isTrue);
    expect(awake(tester, 'quote-make-order'), isTrue);
    expect([for (final k in ['quote-all-at-once', 'quote-make-order']) tester.getRect(_key(k))], before);
  });

  testWidgets('a stock that cannot be read offers the single steps, and an order rests like a quote', (tester) async {
    final stock = Completer<void>();
    final (desk, router) = await _open(tester, slow: stock.future);
    final id = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(currentWorkspaceProvider).value!.id;
    await desk.orders.fromQuote(id, 'quote-1');
    final draft = (await desk.orders.orderById(id, 'order-1')).draft!;
    await desk.orders.confirm(id, 'order-1', revision: draft.revision, version: draft.draftVersion);
    router.go('/money/orders/order-1');
    await _settle(tester);
    expect(awake(tester, 'order-all-at-once'), isFalse);
    expect(awake(tester, 'order-deliver'), isFalse);
    stock.completeError(StateError('no answer'));
    await _settle(tester);
    expect(_key('order-all-at-once'), findsNothing);
    expect(awake(tester, 'order-deliver'), isTrue);
  });

  testWidgets('something is different: nothing is made, the single steps stand beside', (tester) async {
    final (desk, _) = await _open(tester);
    await tester.tap(_key('quote-all-at-once'));
    await _settle(tester);
    await tester.tap(_key('at-once-different'));
    await _settle(tester);
    expect(desk.orders.done, isEmpty);
    expect(_key('quote-make-order'), findsOneWidget);
  });

  testWidgets('the invoice is refused: order and delivery stand, the button and then the page offer the invoice', (tester) async {
    final (desk, router) = await _open(tester);
    desk.orders.refuseInvoice = const OrderRefusal(OrderRefusalKind.notAllowed);
    await tester.tap(_key('quote-all-at-once'));
    await _settle(tester);
    await tester.tap(_key('at-once-submit'));
    await _settle(tester);
    expect(find.textContaining('The order and the delivery stand, the invoice is missing.'), findsOneWidget);
    expect(find.descendant(of: _key('at-once-submit'), matching: find.text(_en.orderInvoice)), findsOneWidget);
    expect(_key('at-once-different'), findsNothing);
    router.go('/money/orders/order-1');
    await _settle(tester);
    expect(_key('order-invoice'), findsOneWidget);
    expect(_key('order-all-at-once'), findsNothing);
    expect((await _order(desk, tester)).invoice, isNull);
    expect(desk.port.made, hasLength(1));
  });

  testWidgets('a confirmed order: the same press delivers what is left of it and invoices it', (tester) async {
    final (desk, router) = await _open(tester);
    final workspace = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(currentWorkspaceProvider).value!.id;
    final made = await desk.orders.fromQuote(workspace, 'quote-1');
    final draft = (await desk.orders.orderById(workspace, made.orderId)).draft!;
    await desk.orders.confirm(workspace, made.orderId, revision: draft.revision, version: draft.draftVersion);
    router.go('/money/orders/${made.orderId}');
    await _settle(tester);
    expect(_key('order-deliver'), findsOneWidget, reason: 'the first single step stands beside it');
    expect(_key('order-invoice'), findsNothing, reason: 'the bar has room for one: the other is behind More');
    await tester.tap(_key('order-more'));
    await _settle(tester);
    expect(_key('order-invoice'), findsOneWidget);
    await tester.tapAt(const Offset(10, 900));
    await _settle(tester);
    await tester.tap(_key('order-all-at-once'));
    await _settle(tester);
    expect(tester.widget<Text>(_key('at-once-said')).data, startsWith('Delivery of 3 lines today from MAIN, invoice '));
    await tester.tap(_key('at-once-submit'));
    await _settle(tester);
    desk.expectOnce();
    expect((await _order(desk, tester)).status, OrderStatus.invoiced);
    expect(_key('order-all-at-once'), findsNothing);
  });

  for (final delivered in [true, false]) {
    testWidgets('caps kept piece by piece: the delivery sheet opens; ${delivered ? 'delivered, the invoice follows' : 'closed, it says what is missing'}', (
      tester,
    ) async {
      final (desk, _) = await _open(tester);
      desk.port.tracked = const {'l3': LineTracking(itemId: 'cap', byPiece: true)};
      await tester.tap(_key('quote-all-at-once'));
      await _settle(tester);
      await tester.tap(_key('at-once-submit'));
      await _settle(tester);
      expect(_key('goods-deliver-submit'), findsOneWidget);
      expect(desk.port.made, isEmpty);
      if (delivered) {
        for (final code in ['A', 'B']) {
          await tester.enterText(_key('scan'), code);
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await _settle(tester);
        }
        await tester.tap(_key('goods-deliver-submit'));
        await _settle(tester);
        await _settle(tester);
        desk.expectOnce();
        expect((await _order(desk, tester)).status, OrderStatus.invoiced);
        expect(find.byType(CustomerOrderScreen), findsOneWidget);
      } else {
        Navigator.of(tester.element(_key('goods-deliver-submit'))).pop(false);
        await _settle(tester);
        expect((await _order(desk, tester)).status, OrderStatus.confirmed);
        expect(find.textContaining(_en.salesAtOncePieces), findsOneWidget);
        expect(desk.port.made, isEmpty);
        expect(_key('at-once-submit'), findsOneWidget);
      }
    });
  }

  for (final (all, day) in [(true, DateTime(2026, 10, 3)), (false, AtOnceDesk.day)]) {
    testWidgets('invoicing afterwards proposes ${all ? 'the day of the last delivery' : 'today while goods are left'}', (tester) async {
      final (desk, router) = await _open(tester);
      final workspace = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(currentWorkspaceProvider).value!.id;
      final made = await desk.orders.fromQuote(workspace, 'quote-1');
      final draft = (await desk.orders.orderById(workspace, made.orderId)).draft!;
      await desk.orders.confirm(workspace, made.orderId, revision: draft.revision, version: draft.draftVersion);
      for (final (request, dayOfMonth, lines) in [('one', 2, {'l1': '20', 'l2': '5'}), if (all) ('two', 3, {'l3': '2'})]) {
        await desk.port.deliver(
          workspace,
          GoodsDeliverySource.order,
          made.orderId,
          lines: {for (final e in lines.entries) e.key: ExactQuantity.parse(e.value)},
          requestId: request,
          extras: DeliveryExtras(day: DateTime(2026, 10, dayOfMonth)),
        );
      }
      router.go('/money/orders/${made.orderId}');
      await _settle(tester);
      if (_key('order-invoice').evaluate().isEmpty) {
        await tester.tap(_key('order-more'));
        await _settle(tester);
      }
      await tester.tap(_key('order-invoice'));
      await _settle(tester);
      expect(tester.widget<AppDateField>(_key('order-invoice-service-date')).value, day);
    });
  }

  testWidgets('the invoice comes to another total: its check opens with both, and nothing is invoiced yet', (tester) async {
    final (desk, _) = await _open(tester);
    desk.orders.otherTotalCents = 33000;
    await tester.tap(_key('quote-all-at-once'));
    await _settle(tester);
    await tester.tap(_key('at-once-submit'));
    await _settle(tester);
    final said = find.textContaining('nothing is invoiced yet');
    expect(said, findsOneWidget);
    expect(tester.widget<Text>(said).data, allOf(contains('330.00'), contains('324.00')));
    expect(desk.port.made, hasLength(1));
    expect(desk.orders.done, isNot(contains('invoice')));
  });
}
