// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a customer's record says of the business with it: what it owes, its open orders and New. Each part stands only for
// who may use it and only while its feature is on, and a read that fails is never "nothing owed".
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_record.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));
const _numa = BillingParty(subjectId: 'c-2', revision: 1, draft: BillingPartyDraft(company: 'Agence Numa'));
const _line = StandaloneLine(
  description: 'Linen apron',
  quantity: '2',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
);

const _allRights = {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances};
const _allFeatures = {
  WorkspaceFeature.billingCustomers,
  WorkspaceFeature.invoicing,
  WorkspaceFeature.standaloneInvoicing,
  WorkspaceFeature.salesOrders,
  WorkspaceFeature.customerQuotes,
};

/// Orders that can be refused.
class _Orders extends FakeCustomerOrderRepository {
  _Orders() : super(clock: () => DateTime(2026, 12, 20, 9));

  bool fails = false;

  @override
  Future<CustomerOrderList> orders(String workspaceId, {OrderStatus? status, OrderType? type, bool late = false}) {
    if (fails) throw StateError('no answer');
    return super.orders(workspaceId, status: status, type: type, late: late);
  }
}

/// What the test changes between two reads.
class _World {
  final orders = _Orders();
  final customers = FakeBillingCustomerRepository();
  List<StatementCurrency> owes = const [
    StatementCurrency(currency: 'EUR', stillDueCents: 12000, unappliedCents: 0, balanceCents: 12000),
    StatementCurrency(currency: 'CHF', stillDueCents: 3000, unappliedCents: 0, balanceCents: 3000),
  ];
  bool statementFails = false;
  final asked = <String>[];

  CustomerStatement statement(String id) {
    asked.add(id);
    if (statementFails) throw StateError('no answer');
    return CustomerStatement(memberId: id, asOf: DateTime.utc(2026, 12, 20), currencies: owes);
  }
}

/// The record of [customer] for a person with [rights] while [features] are on.
Future<_World> _open(
  WidgetTester tester, {
  _World? world,
  BillingParty customer = _lumi,
  Set<WorkspacePermission> rights = _allRights,
  Set<WorkspaceFeature> features = _allFeatures,
  double width = 390,
  double? textScale,
}) async {
  final w = world ?? _World();
  w.customers
    ..seed('ws-1', _lumi)
    ..seed('ws-1', _numa);
  w.orders
    ..seedConfirmed('ws-1', subjectId: 'c-1', lines: const [_line], orderedOn: DateTime(2026, 12, 16))
    ..seedDraft('ws-1', subjectId: 'c-1', lines: const [_line], orderedOn: DateTime(2026, 12, 18))
    ..seedConfirmed('ws-1', subjectId: 'c-2', lines: const [_line], orderedOn: DateTime(2026, 12, 18));
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: BillingCustomerRecord(
            workspaceId: 'ws-1',
            customer: customer,
            link: null,
            canManage: false,
            onEdit: () {},
          ),
        ),
      ),
      GoRoute(
        path: '/money/orders',
        builder: (_, state) => CustomerOrdersScreen(customerId: state.uri.queryParameters[customerQuery]),
      ),
      GoRoute(path: '/:a/:b', builder: (_, state) => Scaffold(body: Text('at ${state.uri}'))),
      GoRoute(path: '/:a/:b/:c', builder: (_, state) => Scaffold(body: Text('at ${state.uri}'))),
      GoRoute(path: '/:a/:b/:c/:d', builder: (_, state) => Scaffold(body: Text('at ${state.uri}'))),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: Size(width, 1600),
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(w.orders),
      billingCustomerRepositoryProvider.overrideWithValue(w.customers),
      customerStatementProvider.overrideWith((ref, id) async => w.statement(id)),
      myPermissionsProvider.overrideWithValue(rights),
      enabledFeaturesProvider.overrideWith((ref) async => features),
    ],
  );
  await tester.pumpAndSettle();
  return w;
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Brings the control named [key] into view and presses it.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  for (final (width, scale) in const [(390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
    testWidgets('at $width px the record says what is owed per currency, the open orders and New', (tester) async {
      await _open(tester, width: width, textScale: scale);
      final owes = _key('customer-figure-owes'), orders = _key('customer-figure-orders');
      expect(find.descendant(of: owes, matching: find.textContaining('120.00')), findsOneWidget);
      expect(find.descendant(of: owes, matching: find.textContaining('30.00')), findsOneWidget);
      expect(find.descendant(of: orders, matching: find.text('2')), findsOneWidget);
      for (final target in [owes, orders, _key('customer-new')]) {
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a tap on what is owed opens the account of the customer', (tester) async {
    await _open(tester);
    await _press(tester, 'customer-figure-owes');
    expect(find.text('at /invoices/customer/c-1'), findsOneWidget);
  });

  testWidgets('a customer that owes nothing: it says so', (tester) async {
    await _open(tester, world: _World()..owes = const []);
    expect(find.descendant(of: _key('customer-figure-owes'), matching: find.text('Nothing owed')), findsOneWidget);
  });

  testWidgets('a read that fails says so with Try again, never nothing owed', (tester) async {
    final world = _World()..statementFails = true;
    world.orders.fails = true;
    await _open(tester, world: world);
    expect(find.text('Nothing owed'), findsNothing);
    expect(_key('customer-figure-owes'), findsNothing);
    expect(_key('customer-figure-orders'), findsNothing);
    world.statementFails = false;
    world.orders.fails = false;
    await _press(tester, 'customer-figure-owes-retry');
    expect(find.textContaining('120.00'), findsOneWidget);
    await _press(tester, 'customer-figure-orders-retry');
    expect(_key('customer-figure-orders'), findsOneWidget);
  });

  testWidgets('a tap on the open orders shows the orders of this customer, and every order once that is taken away', (
    tester,
  ) async {
    await _open(tester, width: 1440);
    await _press(tester, 'customer-figure-orders');
    expect(find.text('Orders of Atelier Lumi'), findsOneWidget);
    expect(find.text('Agence Numa'), findsNothing);
    expect(find.text('Atelier Lumi'), findsNWidgets(2));
    await tester.tap(find.descendant(of: _key('orders-customer'), matching: find.byIcon(Icons.clear)));
    await tester.pumpAndSettle();
    expect(find.text('Agence Numa'), findsOneWidget);
    expect(find.text('Orders of Atelier Lumi'), findsNothing);
  });

  for (final (line, address) in const [
    ('customer-new-quote', '/money/quotes/new/edit?customer=c-1'),
    ('customer-new-order', '/money/orders/new/edit?customer=c-1'),
    ('customer-new-invoice', '/invoicing/standalone/new?customer=c-1'),
  ]) {
    testWidgets('New opens $address', (tester) async {
      await _open(tester);
      await _press(tester, 'customer-new');
      await _press(tester, line);
      expect(find.text('at $address'), findsOneWidget);
    });
  }

  testWidgets('who only reads the finances sees the figures and no New', (tester) async {
    await _open(tester, rights: const {WorkspacePermission.viewFinances});
    expect(_key('customer-figure-owes'), findsOneWidget);
    expect(_key('customer-figure-orders'), findsOneWidget);
    expect(_key('customer-new'), findsNothing);
  });

  testWidgets('who may do neither sees nothing, and nothing is asked', (tester) async {
    final world = await _open(tester, rights: const {WorkspacePermission.manageBillingCustomers});
    expect(_key('customer-figures'), findsNothing);
    expect(world.asked, isEmpty);
  });

  testWidgets('a part whose feature is off is not there', (tester) async {
    await _open(tester, features: const {WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.billingCustomers, WorkspaceFeature.customerQuotes});
    expect(_key('customer-figure-owes'), findsNothing);
    expect(_key('customer-figure-orders'), findsNothing);
    await _press(tester, 'customer-new');
    expect(_key('customer-new-quote'), findsOneWidget);
    expect(_key('customer-new-order'), findsNothing);
    expect(_key('customer-new-invoice'), findsNothing);
  });

  testWidgets('an archived customer keeps its figures and gets nothing new', (tester) async {
    await _open(
      tester,
      customer: BillingParty(
        subjectId: 'c-1',
        revision: 1,
        draft: _lumi.draft,
        archived: true,
      ),
    );
    expect(_key('customer-figure-owes'), findsOneWidget);
    expect(_key('customer-new'), findsNothing);
  });
}
