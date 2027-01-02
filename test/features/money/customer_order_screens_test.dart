// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the order screens as an issuer uses them: the list reads as
// the seller's own with its states and the amounts a confirmed revision froze, a
// list that could not be read is not an empty one, a draft is confirmed and
// takes its number, a confirmed order offers Amend and Cancel (with a reason)
// and each is the server's decision, and the editor saves a draft at its version
// and says a stale save.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show invoicesProvider;
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _now = DateTime(2026, 11, 21);

const _aprons = StandaloneLine(
  description: 'Linen apron',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '24',
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

class _Setup {
  _Setup(this.orders, this.workspaceId);

  final FakeCustomerOrderRepository orders;
  final String workspaceId;
}

/// Opens [screen] over a fake with one confirmed order (order-1, ORD-2026-0001
/// for Atelier Lumi, 12 aprons at 24.00 net: EUR 345.60 with 20 % VAT) and one
/// draft (order-2).
Future<_Setup> _open(
  WidgetTester tester,
  Widget screen, {
  Set<WorkspacePermission>? permissions,
  bool withOrders = true,
  Size size = const Size(900, 1600),
  FakeCustomerOrderRepository Function(DateTime Function() clock)? ordersOf,
  List<Override> extra = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var clockNow = _now;
  final orders = (ordersOf ?? (clock) => FakeCustomerOrderRepository(clock: clock))(() => clockNow);
  final customers = FakeBillingCustomerRepository();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => screen),
      GoRoute(path: '/money/orders', builder: (_, _) => const Text('list-page')),
      GoRoute(path: '/money/orders/:id', builder: (_, s) => Text('detail-${s.pathParameters['id']}')),
      GoRoute(path: '/money/orders/:id/edit', builder: (_, s) => Text('edit-${s.pathParameters['id']}')),
      GoRoute(path: '/money/quotes/:id', builder: (_, s) => Text('quote-${s.pathParameters['id']}')),
      GoRoute(path: '/invoices/:id', builder: (_, s) => Text('invoice-${s.pathParameters['id']}')),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      ...extra,
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(
        permissions ?? const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
      ),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  final read = container.read(clockProvider).now();
  final today = DateTime(read.year, read.month, read.day);
  clockNow = today;
  customers.seed(workspaceId, _lumi);
  if (withOrders) {
    orders
      ..seedConfirmed(
        workspaceId,
        subjectId: 'c-1',
        lines: const [_aprons],
        orderedOn: DateTime(2026, 11, 16),
        extras: (requestedOn: DateTime(2026, 11, 19), buyerReference: 'By telephone', notes: ''),
      )
      ..seedDraft(workspaceId, subjectId: 'c-1', lines: const [_aprons], orderedOn: addCalendarDays(today, 0));
  }
  container
    ..invalidate(customerOrderPagesProvider)
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-2')));
  await _settle(tester);
  return _Setup(orders, workspaceId);
}

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Presses [key] among the corrections behind the page's worded More.
Future<void> _more(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const ValueKey('order-more')));
  await _settle(tester);
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// [key] among the buttons of the page's bottom bar.
/// [key] among the page's actions: the bottom bar's on a phone, the page bar's main action at the desk (#4795).
Finder _inBar(String key) => find.descendant(
  of: find.byWidgetPredicate((w) => w is BottomActionBar || w is AppBar),
  matching: find.byKey(ValueKey(key)),
);

void main() {
  testWidgets('the list shows each order with its number, state and the amount its confirmed revision froze', (
    tester,
  ) async {
    await _open(tester, const CustomerOrdersScreen());
    expect(find.text(_en.ordersIntro), findsOneWidget);
    expect(find.textContaining('ORD-2026-0001'), findsOneWidget);
    expect(find.textContaining('Atelier Lumi'), findsWidgets);
    expect(find.widgetWithText(StatusChip, _en.orderStatusConfirmed), findsOneWidget);
    expect(find.widgetWithText(StatusChip, _en.orderStatusOpen), findsOneWidget);
    // 12 aprons at 24.00 net, 20 % VAT: EUR 345.60, worked out when it was confirmed
    expect(find.textContaining('345'), findsWidgets);
  });

  testWidgets('on a phone an order is a card; a draft is named by its number and its customer', (tester) async {
    await _open(tester, const CustomerOrdersScreen(), size: const Size(390, 844));
    final confirmed = find.byKey(const ValueKey('order-row-order-1'));
    final draft = find.byKey(const ValueKey('order-row-order-2'));
    expect(find.descendant(of: confirmed, matching: find.textContaining('ORD-2026-0001')), findsOneWidget);
    expect(find.descendant(of: confirmed, matching: find.textContaining('345')), findsOneWidget);
    expect(find.descendant(of: draft, matching: find.textContaining(RegExp(r'^ORD-\S+ ·$'))), findsOneWidget);
    expect(find.descendant(of: draft, matching: find.text('Atelier Lumi')), findsOneWidget);
  });

  testWidgets('a row opens its order', (tester) async {
    await _open(tester, const CustomerOrdersScreen());
    await tester.tap(find.text('ORD-2026-0001'));
    await _settle(tester);
    expect(find.text('detail-order-1'), findsOneWidget);
  });

  testWidgets('a list that could not be read says so and tries again; it is never an empty list', (tester) async {
    final setup = await _open(tester, const CustomerOrdersScreen(), withOrders: false);
    expect(find.byKey(const ValueKey('orders-empty')), findsOneWidget);
    setup.orders.failNext = Exception('offline');
    ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    ).invalidate(customerOrderPagesProvider);
    await _settle(tester);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.byKey(const ValueKey('orders-empty')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('orders-retry')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('orders-empty')), findsOneWidget);
  });

  testWidgets('a list the server refuses says why in its own words', (tester) async {
    final setup = await _open(tester, const CustomerOrdersScreen(), withOrders: false);
    setup.orders.failNext = const OrderRefusal(OrderRefusalKind.featureOff);
    ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    ).invalidate(customerOrderPagesProvider);
    await _settle(tester);
    expect(find.textContaining(_en.orderFeatureOff), findsOneWidget);
  });

  testWidgets('a person without the right to issue reads the orders and finds no New order', (tester) async {
    await _open(tester, const CustomerOrdersScreen(), permissions: const {WorkspacePermission.viewFinances});
    expect(find.textContaining('ORD-2026-0001'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-new')), findsNothing);
  });

  testWidgets('a confirmed order shows what was frozen, says it is no invoice, and offers Amend and Cancel', (
    tester,
  ) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-1'));
    expect(find.text(_en.orderPageTitle('ORD-2026-0001')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-total')), findsOneWidget);
    expect(find.byKey(const ValueKey('document-vat')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-wanted-by')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-no-invoice-yet')), findsOneWidget);
    // a confirmed order's main action is its invoice (#4623 SO3): nothing is left to confirm
    expect(_inBar('order-invoice'), findsOneWidget);
    expect(_inBar('order-confirm'), findsNothing);
    await _more(tester, 'order-amend');
    expect(setup.orders.calls, contains('amend'));
    final after = await setup.orders.orderById(setup.workspaceId, 'order-1');
    expect(after.revisions, hasLength(2));
    expect(after.draft, isNotNull);
  });

  testWidgets('cancelling asks why: keeping the order does nothing, cancelling records the reason', (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-1'));
    await _more(tester, 'order-cancel');
    await tester.tap(find.byKey(const ValueKey('order-cancel-keep')));
    await _settle(tester);
    expect(setup.orders.calls, isNot(contains('cancel')));
    await _more(tester, 'order-cancel');
    await tester.enterText(find.byKey(const ValueKey('order-cancel-reason-field')), 'The customer changed their mind');
    await tester.tap(find.byKey(const ValueKey('order-cancel-confirm')));
    await _settle(tester);
    final after = await setup.orders.orderById(setup.workspaceId, 'order-1');
    expect(after.status, OrderStatus.cancelled);
    expect(after.cancelReason, 'The customer changed their mind');
    expect(find.byKey(const ValueKey('order-cancel-reason')), findsOneWidget);
  });

  testWidgets('a draft is confirmed from its page and keeps the number it was created with (#4996)', (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-2'));
    final before = await setup.orders.orderById(setup.workspaceId, 'order-2');
    expect(before.reference, startsWith('ORD-'));
    expect(find.text(_en.orderPageTitle(before.reference!)), findsOneWidget);
    expect(find.byKey(const ValueKey('order-amounts-on-confirm')), findsOneWidget);
    await tester.tap(_inBar('order-confirm'));
    await _settle(tester);
    final after = await setup.orders.orderById(setup.workspaceId, 'order-2');
    expect(after.status, OrderStatus.confirmed);
    expect(after.reference, before.reference);
  });

  testWidgets('a refused confirmation is said and nothing changes', (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-2'));
    setup.orders.failNext = const OrderRefusal(OrderRefusalKind.incomplete, missing: ['line_1_quantity']);
    await tester.tap(_inBar('order-confirm'));
    await _settle(tester);
    // the line and what to do there, never the identifier
    expect(find.text(_en.orderNotConfirmedMissing('1', _en.lineAskQuantity)), findsOneWidget);
    expect(find.byKey(const ValueKey('order-show-missing')), findsOneWidget);
    expect((await setup.orders.orderById(setup.workspaceId, 'order-2')).status, OrderStatus.draft);
  });

  testWidgets('a first draft is discarded with its order, and the page goes back to the list', (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-2'));
    await _more(tester, 'order-discard');
    expect(setup.orders.calls, contains('discardDraft'));
    expect(find.text('list-page'), findsOneWidget);
    expect((await setup.orders.orders(setup.workspaceId)).orders, hasLength(1));
  });

  testWidgets('the editor saves the draft at the version it read and says a stale save', (tester) async {
    final setup = await _open(tester, const CustomerOrderEditorScreen(orderId: 'order-2'));
    expect(find.byKey(const ValueKey('order-composer')), findsOneWidget);
    // an order is the order itself: no purchase order field, no payment terms before it is invoiced
    expect(find.byKey(const ValueKey('order-order')), findsNothing);
    expect(find.byKey(const ValueKey('order-terms')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('order-save-draft')));
    await _settle(tester);
    expect(find.text(_en.quoteDraftSaved), findsOneWidget);
    // someone else saved meanwhile: the next save names a version that is no longer current
    final current = (await setup.orders.orderById(setup.workspaceId, 'order-2')).draft!;
    await setup.orders.saveDraft(
      setup.workspaceId,
      input: const OrderDraftInput(subjectId: 'c-1', lines: [_aprons]),
      orderId: 'order-2',
      expectedVersion: current.draftVersion,
    );
    await tester.tap(find.byKey(const ValueKey('order-save-draft')));
    await _settle(tester);
    expect(find.text(_en.orderStale), findsOneWidget);
  });

  testWidgets('#4623 SO2 an order made from a quote names it, one tap from the quote', (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-3'));
    setup.orders.quoteOf = (_, quoteId) => (
      subjectId: 'c-1',
      reference: 'QUO-0009',
      revision: 1,
      lines: const [_aprons],
      customerReference: 'PO-77',
      notes: '',
      termsProfileId: null,
      wantedOn: null,
    );
    final made = await setup.orders.fromQuote(setup.workspaceId, 'quote-9');
    expect(made.orderId, 'order-3');
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        .invalidate(customerOrderProvider((workspaceId: setup.workspaceId, orderId: 'order-3')));
    await _settle(tester);
    expect(find.text(_en.orderFromQuote('QUO-0009')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('order-from-quote')));
    await _settle(tester);
    expect(find.text('quote-quote-9'), findsOneWidget);
  });

  group('#4623 SO3 a confirmed order is invoiced once', () {
    testWidgets('the invoice is checked against what the order froze, issued once, and the order then opens it', (
      tester,
    ) async {
      var listReads = 0;
      final setup = await _open(
        tester,
        const CustomerOrderScreen(orderId: 'order-1'),
        extra: [
          invoicesProvider.overrideWith((ref) {
            listReads++;
            return const [];
          }),
        ],
      );
      // the menu's count of what waits keeps the list of invoices alive
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).listen(invoicesProvider, (_, _) {});
      await tester.tap(_inBar('order-invoice'));
      await _settle(tester);
      expect(find.text(_en.orderInvoiceIntro), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('order-invoice-check')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('order-invoice-accepted')), findsOneWidget);
      expect(find.textContaining('345.60'), findsWidgets, reason: 'the total the order froze');
      expect(find.byKey(const ValueKey('order-invoice-document')), findsOneWidget, reason: 'the frozen lines and their tax');
      expect(listReads, 1);
      await tester.tap(find.byKey(const ValueKey('order-invoice-issue')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('order-invoice-done')), findsOneWidget);
      expect(listReads, 2, reason: "the invoice's page looks it up in this list");
      expect(setup.orders.calls.where((c) => c == 'invoice'), hasLength(1));
      final again = await setup.orders.invoice(setup.workspaceId, 'order-1', draftRevision: 1, requestId: 'another');
      expect((again.invoiceId, again.replayed), ('demo-order-invoice-order-1', true));
      final order = await setup.orders.orderById(setup.workspaceId, 'order-1');
      expect(order.status, OrderStatus.invoiced);
      await tester.tap(find.byKey(const ValueKey('order-invoice-open')));
      await _settle(tester);
      expect(find.text('invoice-demo-order-invoice-order-1'), findsOneWidget);
    });

    testWidgets('an invoiced order opens its invoice and offers no correction', (tester) async {
      final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-1'));
      await setup.orders.invoice(setup.workspaceId, 'order-1', draftRevision: 1, requestId: 'r-1');
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .invalidate(customerOrderProvider((workspaceId: setup.workspaceId, orderId: 'order-1')));
      await _settle(tester);
      expect(_inBar('order-open-invoice'), findsOneWidget);
      expect(_inBar('order-invoice'), findsNothing);
      await expectLater(
        setup.orders.cancel(setup.workspaceId, 'order-1', reason: 'late'),
        throwsA(isA<OrderRefusal>()),
      );
    });

    testWidgets('a draft, and a confirmed order with an open amendment, offer no invoice', (tester) async {
      final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-2'));
      expect(_inBar('order-invoice'), findsNothing);
      await setup.orders.amend(setup.workspaceId, 'order-1');
      await expectLater(
        setup.orders.prepareInvoice(setup.workspaceId, 'order-1', serviceDate: _now, dueOn: _now),
        throwsA(isA<OrderRefusal>()),
      );
    });

    testWidgets('a lost answer to the invoicing is looked up in the order: the invoice is found, never issued twice', (
      tester,
    ) async {
      final setup = await _open(
        tester,
        const CustomerOrderScreen(orderId: 'order-1'),
        ordersOf: (clock) => _LostAfterInvoice(clock: clock),
      );
      await tester.tap(_inBar('order-invoice'));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('order-invoice-check')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('order-invoice-issue')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('order-invoice-done')), findsOneWidget);
      expect(setup.orders.calls.where((c) => c == 'invoice'), hasLength(1));
    });
  });

  group('#4623 SO4 goods are delivered from the order', () {
    const mugs = StandaloneLine(
      description: 'Mugs',
      quantity: '2',
      unitCode: 'piece',
      unitLabel: 'pc',
      unEceCode: 'C62',
      unitPrice: '10',
      supply: 'goods',
    );
    final features = enabledFeaturesSyncProvider.overrideWithValue({
      WorkspaceFeature.standaloneInvoicing,
      WorkspaceFeature.salesOrders,
      WorkspaceFeature.goodsDelivery,
    });

    testWidgets('a confirmed order of goods shows its deliveries, delivered from the order', (tester) async {
      final port = _Deliveries();
      final setup = await _open(
        tester,
        const CustomerOrderScreen(orderId: 'order-3'),
        extra: [features, goodsDeliveryPortProvider.overrideWithValue(port)],
      );
      setup.orders.seedConfirmed(setup.workspaceId, subjectId: 'c-1', lines: const [mugs], orderedOn: _now);
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .invalidate(customerOrderProvider((workspaceId: setup.workspaceId, orderId: 'order-3')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('goods-delivery')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('goods-deliver')));
      await tester.tap(find.byKey(const ValueKey('goods-deliver')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
      await _settle(tester);
      expect(port.asked.map((a) => a.$1), [GoodsDeliverySource.order]);
    });

    testWidgets('delivered in full: the order, the list and "To deliver" change together, and Deliver rests until then', (tester) async {
      final port = _DeliversAll();
      final setup = await _open(
        tester,
        const Row(
          children: [
            Expanded(child: CustomerOrdersScreen()),
            Expanded(child: CustomerOrderScreen(orderId: 'order-3')),
          ],
        ),
        extra: [
          features,
          goodsDeliveryPortProvider.overrideWithValue(port),
        ],
        size: const Size(1900, 1600),
      );
      port.orders = setup.orders
        ..seedConfirmed(setup.workspaceId, subjectId: 'c-1', lines: const [mugs], orderedOn: _now)
        ..seedConfirmed(setup.workspaceId, subjectId: 'c-1', lines: const [mugs], orderedOn: _now);
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
        ..invalidate(customerOrderProvider)
        ..invalidate(customerOrderPagesProvider);
      await _settle(tester);
      String chip() => [
        for (final text in tester.widgetList<Text>(
          find.descendant(of: find.byKey(const ValueKey('records-chip-to-deliver')), matching: find.byType(Text)),
        ))
          text.data ?? text.textSpan?.toPlainText() ?? '',
      ].join(' ');
      expect(chip(), contains('2'));
      final deliver = find.byKey(const ValueKey('goods-deliver'));
      await tester.ensureVisible(deliver);
      await tester.tap(deliver);
      await _settle(tester);
      port.held = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // delivered, the form closed after its wait, and what is left is still being read
      expect(find.byKey(const ValueKey('goods-deliver-submit')), findsNothing);
      expect(tester.widget<ButtonStyleButton>(deliver).enabled, isFalse);
      port.held!.complete();
      await _settle(tester);
      expect(chip(), contains('1'));
      expect(chip(), isNot(contains('2')));
    });

    testWidgets('an order of services, or a draft, shows no deliveries', (tester) async {
      await _open(
        tester,
        const CustomerOrderScreen(orderId: 'order-1'),
        extra: [features, goodsDeliveryPortProvider.overrideWithValue(_Deliveries())],
      );
      expect(find.byKey(const ValueKey('goods-delivery')), findsNothing);
    });

    testWidgets('the list filters the orders with goods left to deliver', (tester) async {
      // on a phone each order is a card keyed by its id
      final setup = await _open(tester, const CustomerOrdersScreen(), extra: [features], size: const Size(390, 844));
      setup.orders
        ..seedConfirmed(setup.workspaceId, subjectId: 'c-1', lines: const [mugs], orderedOn: _now)
        ..seedConfirmed(setup.workspaceId, subjectId: 'c-1', lines: const [mugs], orderedOn: _now)
        ..markDelivered('order-4');
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
          .invalidate(customerOrderPagesProvider);
      await _settle(tester);
      expect(find.textContaining(_en.ordersToDeliver), findsWidgets);
      // a phone keeps the chips on one sideways row: the third is scrolled in
      await tester.ensureVisible(find.byKey(const ValueKey('records-chip-to-deliver')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('records-chip-to-deliver')));
      await _settle(tester);
      expect(find.byKey(const ValueKey('order-row-order-3')), findsOneWidget);
      expect(find.byKey(const ValueKey('order-row-order-4')), findsNothing, reason: 'all of it was delivered');
      expect(find.byKey(const ValueKey('order-row-order-1')), findsNothing, reason: 'an order of services delivers no goods');
    });
  });
}

/// A delivery port that records what was asked of it: the source and the lines.
class _Deliveries implements GoodsDeliveryPort {
  final asked = <(GoodsDeliverySource, String)>[];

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
    asked.add((source, sourceId));
    return const DeliveryMade(deliveryId: 'd1', replayed: false);
  }

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => const DeliveryFacts();

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

/// A server that delivers all of the order asked for; what was delivered is read when the test says so.
class _DeliversAll extends _Deliveries {
  late FakeCustomerOrderRepository orders;
  Completer<void>? held;

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async {
    await held?.future;
    return const [];
  }

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) {
    orders.markDelivered(sourceId);
    return super.deliver(workspaceId, source, sourceId, lines: lines, requestId: requestId, extras: extras);
  }
}

/// A server that invoiced the order and whose answer was lost on the way back.
class _LostAfterInvoice extends FakeCustomerOrderRepository {
  _LostAfterInvoice({required super.clock});

  @override
  Future<QuoteConverted> invoice(
    String workspaceId,
    String orderId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    await super.invoice(workspaceId, orderId, draftRevision: draftRevision, requestId: requestId);
    throw StateError('the answer was lost');
  }
}
