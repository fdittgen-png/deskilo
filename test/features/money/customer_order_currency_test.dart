// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The currency of an order, as the issuer meets it: each revision says the
// currency the server states for it (a revision of an older server reads the
// currency of its totals). The list shows every order's amount in its own
// currency and adds amounts of one currency only, so two currencies give two
// totals, never one. The order's page says its currency, and the editor shows
// the currency the order is priced in without offering another.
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
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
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
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// A confirmed revision as the server answers it, with the extra keys [extra].
Map<String, Object?> _revision(Map<String, Object?> extra) => {
  'revision': 1,
  'status': 'draft',
  'draft_version': 1,
  'ordered_on': '2026-12-16',
  'buyer_reference': '',
  'notes': '',
  'lines': const <Object?>[],
  ...extra,
};

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens [screen] over a fake holding a confirmed order in euros (order-1,
/// ORD-2026-0001) and a confirmed order in Swiss francs (order-2,
/// ORD-2026-0002), both of Atelier Lumi.
Future<void> _open(WidgetTester tester, Widget screen) async {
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
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.salesOrders}),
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
    )
    ..seedCurrencyLast(workspaceId, 'CHF');
  container
    ..invalidate(customerOrderPagesProvider)
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-2')));
  await _settle(tester);
}

void main() {
  test('a revision says the currency the server states, else the currency of its totals', () {
    final stated = OrderRevision.fromJson(JsonReader.of(_revision({'currency': 'CHF'})));
    expect(stated.currency, 'CHF');
    final older = OrderRevision.fromJson(
      JsonReader.of(
        _revision({
          'status': 'confirmed',
          'totals': {'total_cents': 4800, 'currency': 'JPY'},
        }),
      ),
    );
    expect(older.currency, 'JPY', reason: 'a server before the stated currency: the totals name it');
    expect(OrderRevision.fromJson(JsonReader.of(_revision(const {}))).currency, isNull);
  });

  test('the header reads the currency key; none is no currency stated', () {
    expect(const CustomerOrderHeader({'currency': 'CHF'}).currency, 'CHF');
    expect(const CustomerOrderHeader().currency, isNull);
    expect(const CustomerOrderHeader({'currency': 756}).currency, isNull, reason: 'a key that is no code states none');
  });

  test('a save answers the currency the server kept, which the header then states with its other keys', () {
    final saved = OrderSaved.fromJson(const {'order_id': 'o-1', 'revision': 1, 'version': 2, 'currency': 'CHF'});
    expect(saved.currency, 'CHF');
    expect(
      OrderSaved.fromJson(const {'order_id': 'o-1', 'revision': 1, 'version': 2}).currency,
      isNull,
      reason: 'an older server names no currency',
    );
    final header = const CustomerOrderHeader({'currency': 'EUR', 'payment_method': 'cash'}).withCurrency('CHF');
    expect(header.currency, 'CHF');
    expect(header.toWire(), {'currency': 'CHF', 'payment_method': 'cash'});
  });

  test('a refusal of the currency is worded', () {
    expect(
      orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.incomplete, missing: ['currency'])),
      _en.orderIncomplete(_en.orderCurrencyFact),
    );
  });

  testWidgets('the list shows two orders in two currencies, each with its own sign, and no common total', (
    tester,
  ) async {
    await _open(tester, const CustomerOrdersScreen());
    // 2 mugs at 10.00 net with 20 % VAT: 24.00 in each currency
    expect(find.textContaining('€'), findsWidgets);
    expect(find.textContaining('CHF'), findsWidgets);
    expect(find.byKey(const ValueKey('records-total-EUR')), findsOneWidget);
    expect(find.byKey(const ValueKey('records-total-CHF')), findsOneWidget);
    expect(find.textContaining('48.00'), findsNothing, reason: 'the amounts of two currencies are never added');
  });

  testWidgets('the order page says its currency', (tester) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-2'));
    expect(find.byKey(const ValueKey('order-currency')), findsOneWidget);
    expect(find.text(_en.orderCurrencyLine('CHF')), findsOneWidget);
  });

  testWidgets('the editor shows the currency of a new order, the business\'s, and offers no other', (tester) async {
    await _open(tester, const CustomerOrderEditorScreen(orderId: newOrderId));
    final field = find.byKey(const ValueKey('order-currency'));
    await tester.ensureVisible(field);
    expect(field, findsOneWidget);
    expect(find.descendant(of: field, matching: find.textContaining('EUR')), findsWidgets);
    expect(find.text(_en.orderCurrencyHelper), findsOneWidget);
  });
}
