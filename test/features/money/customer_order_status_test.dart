// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where an order stands, as the issuer reads it: the stored `draft` is said
// "Open" in each of the five languages while the server's word stays `draft`
// in the order's JSON and in the workspace export; the list's state chips carry
// the counts the server answered with the list; a confirmed order whose
// amendment is open says so; the order's page tells its history, and a history
// that could not be read says so and tries again. The header store travels
// whole: a key this app does not know is read and sent back unchanged.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/dataset/demo_cast.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_export_sources.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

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

/// An order as the server answers it, in [status], with [header] on its one revision.
Map<String, Object?> _wire(String status, {Object? header}) => {
  'order_id': 'o-1',
  'subject_id': 'c-1',
  'reference': 'ORD-2026-0001',
  'status': status,
  'revisions': [
    {
      'revision': 1,
      'status': 'draft',
      'draft_version': 1,
      'ordered_on': '2026-12-20',
      'lines': const <Object?>[],
      'header': ?header,
    },
  ],
};

/// The Demo repository, answering the counts of a server that knows [cancelledElsewhere] cancelled orders more than
/// the rows it lists: the chips must say the server's number, not count the rows.
class _CountingServer extends FakeCustomerOrderRepository {
  _CountingServer({required super.clock});

  int cancelledElsewhere = 0;

  @override
  Future<SalesListPage<CustomerOrderRow>> ordersPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) async {
    final read = await super.ordersPage(workspaceId, query, after: after, limit: limit, known: known, fresh: fresh);
    return SalesListPage(
      rows: read.rows,
      counts: {...read.counts, 'cancelled': (read.counts['cancelled'] ?? 0) + cancelledElsewhere},
      matched: read.matched,
      totals: read.totals,
      withoutTotal: read.withoutTotal,
      next: read.next,
    );
  }
}

/// Opens [screen] over a fake with one confirmed order (order-1) and one draft (order-2) of Atelier Lumi.
Future<({_CountingServer orders, String workspaceId, ProviderContainer container})> _open(
  WidgetTester tester,
  Widget screen,
) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final orders = _CountingServer(clock: () => DateTime(2026, 12, 20, 9));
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
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(workspaceId, _lumi);
  orders
    ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_aprons], orderedOn: DateTime(2026, 12, 16))
    ..seedDraft(workspaceId, subjectId: 'c-1', lines: const [_aprons], orderedOn: DateTime(2026, 12, 18));
  container
    ..invalidate(customerOrderPagesProvider)
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')))
    ..invalidate(customerOrderHistoryProvider((workspaceId: workspaceId, orderId: 'order-1')));
  await _settle(tester);
  return (orders: orders, workspaceId: workspaceId, container: container);
}

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('the chip of a draft order reads Open in each language', (tester) async {
    final draft = CustomerOrder.fromJson(_wire('draft'));
    const open = {'en': 'Open', 'fr': 'Ouverte', 'de': 'Offen', 'es': 'Abierto', 'it': 'Aperto'};
    for (final MapEntry(key: language, value: word) in open.entries) {
      final l10n = lookupAppLocalizations(Locale(language));
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: orderStatusChip(l10n, draft, format: AppFormat.fallback))));
      expect(find.widgetWithText(StatusChip, word), findsOneWidget, reason: language);
      expect(find.text(l10n.invoicingStatusDraft), findsNothing, reason: '$language: a draft order is not said as a draft');
    }
  });

  testWidgets('the state chips of the list carry the counts the server answered', (tester) async {
    final setup = await _open(tester, const CustomerOrdersScreen());
    setup.orders.cancelledElsewhere = 3;
    setup.container.invalidate(customerOrderPagesProvider);
    await _settle(tester);
    expect(find.text('${_en.orderStatusOpen} 1'), findsOneWidget);
    expect(find.text('${_en.orderStatusConfirmed} 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('records-chip-invoiced')), findsNothing, reason: 'the server counts none: no filter');
    expect(find.text('${_en.orderStatusCancelled} 3'), findsOneWidget, reason: 'the count of the server, not of the rows held');
    await tester.tap(find.byKey(const ValueKey('records-chip-draft')));
    await _settle(tester);
    expect(find.widgetWithText(StatusChip, _en.orderStatusOpen), findsOneWidget);
    expect(find.widgetWithText(StatusChip, _en.orderStatusConfirmed), findsNothing);
  });

  testWidgets('a confirmed order with an amendment open reads "Revision 2 in draft" in the list', (tester) async {
    final setup = await _open(tester, const CustomerOrdersScreen());
    await setup.orders.amend(setup.workspaceId, 'order-1');
    setup.container.invalidate(customerOrderPagesProvider);
    await _settle(tester);
    expect(find.widgetWithText(StatusChip, _en.salesRevisionInDraft('2')), findsOneWidget);
    expect(find.text('${_en.orderStatusConfirmed} 1'), findsOneWidget,
        reason: 'the order is still counted as confirmed');
  });

  testWidgets('the order page tells its history; a history not read says so and tries again', (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-1'));
    final history = find.byKey(const ValueKey('order-history'));
    await tester.scrollUntilVisible(history, 200);
    expect(find.descendant(of: history, matching: find.text(_en.orderHistoryTitle.toUpperCase())), findsOneWidget);
    expect(find.descendant(of: history, matching: find.text(_en.orderEventCreated)), findsOneWidget);
    expect(find.descendant(of: history, matching: find.text(_en.orderEventConfirmed('1'))), findsOneWidget);

    setup.orders.failNext = Exception('offline');
    setup.container.invalidate(customerOrderHistoryProvider((workspaceId: setup.workspaceId, orderId: 'order-1')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('order-history-retry')), findsOneWidget);
    expect(find.descendant(of: history, matching: find.text(_en.orderEventCreated)), findsNothing);
    await tester.tap(find.byKey(const ValueKey('order-history-retry')));
    await _settle(tester);
    expect(find.descendant(of: history, matching: find.text(_en.orderEventCreated)), findsOneWidget);
  });

  testWidgets('a long history comes a page at a time; an earlier page not read keeps the events and asks again', (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-1'));
    for (var i = 0; i < 45; i++) {
      setup.orders.markDelivered('order-1');
    }
    setup.container.invalidate(customerOrderHistoryProvider((workspaceId: setup.workspaceId, orderId: 'order-1')));
    await _settle(tester);
    final history = find.byKey(const ValueKey('order-history'));
    int shown(String words) => find.descendant(of: history, matching: find.text(words)).evaluate().length;
    Future<void> tap(String key) async {
      final button = find.byKey(ValueKey(key), skipOffstage: false);
      await tester.ensureVisible(button);
      await _settle(tester);
      await tester.tap(button);
      await _settle(tester);
    }

    await tester.scrollUntilVisible(history, 200);
    expect((shown(_en.orderEventDelivered), shown(_en.orderEventCreated)), (20, 0), reason: 'the newest twenty');

    setup.orders.failNext = Exception('offline');
    await tap('order-history-earlier');
    expect(shown(_en.orderEventDelivered), 20, reason: 'the first page stays');
    expect(find.byKey(const ValueKey('order-history-earlier'), skipOffstage: false), findsNothing);
    await tap('order-history-earlier-retry');
    expect((shown(_en.orderEventDelivered), shown(_en.orderEventCreated)), (40, 0));

    await tap('order-history-earlier');
    expect((shown(_en.orderEventDelivered), shown(_en.orderEventConfirmed('1')), shown(_en.orderEventCreated)), (45, 1, 1),
        reason: 'every event once');
    expect(find.byKey(const ValueKey('order-history-earlier'), skipOffstage: false), findsNothing);
  });

  test('a page of the history reads its events and gives its cursor back as it came', () {
    const next = {'at': '2026-12-20T09:00:00.123456+00:00', 'rank': 2, 'id': 'r-1'};
    final page = OrderHistoryPage.fromJson(const {
      'events': [
        {'kind': 'cancelled', 'at': '2026-12-20T10:00:00Z', 'member_id': 'm-1', 'actor': 'Ada', 'reason': 'changed plans'},
      ],
      'next': next,
    });
    expect((page.events.single.kind, page.events.single.actor), (OrderEventKind.cancelled, 'Ada'));
    expect(page.next, next);
    expect(OrderHistoryPage.fromJson(const {'events': <Object?>[], 'next': null}).next, isNull);
    expect(() => OrderHistoryPage.fromJson(const <Object?>[]), throwsA(anything), reason: 'never read as no history');
  });

  test('the Demo names the person who cancelled its cancelled order', () async {
    final orders = demoCustomerOrders(DemoFixture.build(), DemoSpaceKey.home);
    final cancelled = (await orders.orders(DemoSpaceKey.home.id, status: OrderStatus.cancelled)).orders.single;
    final events = (await orders.history(DemoSpaceKey.home.id, cancelled.id)).events;
    expect((events.first.kind, events.first.actor), (OrderEventKind.cancelled, demoCast.first.name));
  });

  test('the order JSON and the workspace export keep the stored word draft', () {
    final draft = CustomerOrder.fromJson(_wire('draft'));
    expect(draft.status, OrderStatus.draft);
    expect(draft.status.name, 'draft', reason: 'the filter and every check send the stored word');
    // the orders travel whole into the workspace export: the status column is written as stored
    final source = workspaceExportSources.singleWhere((s) => s.table == 'customer_orders');
    expect(source.everyColumn, isTrue);
    expect(source.headers, isEmpty);
  });

  test('the header store keeps a key this app does not know and sends it back', () {
    final order = CustomerOrder.fromJson(_wire('draft', header: {'later': 'kept'}));
    expect(order.draft!.header.toWire(), {'later': 'kept'});
    expect(CustomerOrder.fromJson(_wire('draft')).draft!.header.toWire(), isEmpty,
        reason: 'a revision without a header reads the empty one');
  });

  test('the Demo answers the status filter with its counts over every order', () async {
    final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 20))
      ..seedConfirmed('ws', subjectId: 'c-1', lines: const [_aprons], orderedOn: DateTime(2026, 12, 16))
      ..seedDraft('ws', subjectId: 'c-1', lines: const [_aprons], orderedOn: DateTime(2026, 12, 18));
    final open = await orders.orders('ws', status: OrderStatus.draft);
    expect([for (final o in open.orders) o.status], [OrderStatus.draft]);
    expect(open.counts!.of(OrderStatus.confirmed), 1);
    expect(open.counts!.of(OrderStatus.draft), 1);
  });

  test('an event of a kind this app does not know is read as unknown, never as another', () {
    final e = OrderEvent.fromJson(const {'kind': 'a kind of later', 'at': '2026-12-20T09:00:00Z'});
    expect(e.kind, OrderEventKind.unknown);
    expect(orderEventText(_en, e), _en.orderEventOther);
  });
}
