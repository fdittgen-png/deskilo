// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order for a customer met once, as a seller writes it: with one-time customers on, the order editor offers a
// switch that replaces the customer picker by the identity form of a billing customer, inline. The form is the one the
// customer sheet draws (its keys), and says its problems in the customer form's words under their fields; nothing is
// sent while one stands. The first save makes the customer, marked one-time, which the customer list then leaves out
// and the order still names; a retail order opens on the form; the switch is absent with the feature off. On the
// order's page the customer is said to be one-time and is kept as a regular customer.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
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

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

const _on = {WorkspaceFeature.salesOrders, WorkspaceFeature.oneTimeCustomers};

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens [screen] over fakes holding one regular customer, Atelier Lumi, with [features] on; the order fake makes its
/// one-time customers among those customers, as the Demo does.
Future<({FakeCustomerOrderRepository orders, FakeBillingCustomerRepository customers, String workspaceId})> _open(
  WidgetTester tester,
  Widget screen, {
  Set<WorkspaceFeature> features = _on,
  bool recording = false,
  Future<void> Function(FakeCustomerOrderRepository orders, String workspaceId)? before,
}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final customers = FakeBillingCustomerRepository();
  final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 21, 9))..oneTimeCustomers = customers;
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
      recordingPrivacyProvider.overrideWithValue(recording),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
        WorkspacePermission.manageBillingCustomers,
      }),
      enabledFeaturesSyncProvider.overrideWithValue(features),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(workspaceId, _lumi);
  await before?.call(orders, workspaceId);
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')));
  await _settle(tester);
  return (orders: orders, customers: customers, workspaceId: workspaceId);
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.enterText(find.byKey(ValueKey(key)), text);
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

void main() {
  testWidgets('the switch shows the identity form in place of the picker, with the customer form\'s problems', (
    tester,
  ) async {
    final setup = await _open(tester, const CustomerOrderEditorScreen(orderId: newOrderId));
    expect(find.byKey(const ValueKey('order-customer')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-one-time-fields')), findsNothing);

    await _tap(tester, 'order-one-time-switch');
    // the one form of a customer's identity, by the keys the customer sheet draws, in place of the picker
    expect(find.byKey(const ValueKey('order-one-time-fields')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-customer')), findsNothing);
    for (final key in [
      'billing-customer-company',
      'billing-customer-last-name',
      'billing-customer-street',
      'billing-customer-postal-code',
      'billing-customer-city',
      'billing-customer-country',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }

    // nothing typed: the name is asked for under its field, in the customer form's words, and nothing is sent
    await _tap(tester, 'order-save-draft');
    expect(find.text(_en.billingCustomerNameNeeded), findsWidgets);
    expect(setup.orders.calls, isNot(contains('saveDraft')));

    await _type(tester, 'billing-customer-last-name', 'Martin');
    await _type(tester, 'billing-customer-email', 'not-an-address');
    await _tap(tester, 'order-save-draft');
    expect(find.text(_en.billingCustomerEmailInvalid), findsWidgets);
    expect(setup.orders.calls, isNot(contains('saveDraft')));

    await _type(tester, 'billing-customer-email', 'jeanne@example.test');
    await _type(tester, 'billing-customer-city', 'Sète');
    await _tap(tester, 'order-save-draft');
    expect(setup.orders.calls, contains('saveDraft'));
    expect(find.text(_en.quoteDraftSaved), findsOneWidget);

    // the order made its customer, marked one-time: the list leaves it out, the order names it
    final all = await setup.customers.fetch(setup.workspaceId, includeOneTime: true);
    final made = all.singleWhere((c) => c.oneTime);
    expect((made.draft.lastName, made.draft.city, made.draft.email), ('Martin', 'Sète', 'jeanne@example.test'));
    expect([for (final c in await setup.customers.fetch(setup.workspaceId)) c.subjectId], ['c-1']);
    final order = (await setup.orders.orders(setup.workspaceId)).orders.single;
    expect(order.subjectId, made.subjectId);

    // a later save edits the same customer: none is made
    await _type(tester, 'billing-customer-street', '2 quai d\'Alger');
    await _tap(tester, 'order-save-draft');
    final after = await setup.customers.fetch(setup.workspaceId, includeOneTime: true);
    expect(after.where((c) => c.oneTime).single.draft.street, '2 quai d\'Alger');
    expect(after, hasLength(2));
  });

  testWidgets('a retail order opens on the one-time customer\'s form', (tester) async {
    await _open(tester, const CustomerOrderEditorScreen(orderId: newOrderId));
    expect(find.byKey(const ValueKey('order-one-time-fields')), findsNothing);
    await _tap(tester, 'order-type');
    await tester.tap(find.byKey(ValueKey('order-type-${OrderType.retail.wire}')).last);
    await _settle(tester);
    expect(find.byKey(const ValueKey('order-one-time-fields')), findsOneWidget);
  });

  testWidgets('with one-time customers off there is no switch', (tester) async {
    await _open(
      tester,
      const CustomerOrderEditorScreen(orderId: newOrderId),
      features: const {WorkspaceFeature.salesOrders},
    );
    expect(find.byKey(const ValueKey('order-one-time-switch')), findsNothing);
    expect(find.byKey(const ValueKey('order-customer')), findsOneWidget);
  });

  testWidgets('a draft saved while the app is being filmed keeps its one-time customer', (tester) async {
    final setup = await _open(
      tester,
      const CustomerOrderEditorScreen(orderId: 'order-1'),
      recording: true,
      before: (orders, workspaceId) => orders.saveDraft(
        workspaceId,
        input: const OrderDraftInput(
          subjectId: null,
          lines: [],
          oneTimeParty: BillingPartyDraft(firstName: 'Jeanne', lastName: 'Martin', city: 'Pezenas'),
          requestId: 'req-1',
        ),
      ),
    );
    expect(find.byKey(const ValueKey('order-one-time-form')), findsOneWidget);
    expect(find.textContaining('Martin'), findsNothing);
    int saves() => setup.orders.calls.where((c) => c == 'saveDraft').length;
    final before = saves();
    await _tap(tester, 'order-save-draft');
    expect(saves(), before + 1, reason: 'the draft was saved');
    final stored = (await setup.customers.fetch(setup.workspaceId, includeOneTime: true))
        .where((c) => c.oneTime)
        .single;
    expect((stored.draft.firstName, stored.draft.lastName, stored.draft.city), ('Jeanne', 'Martin', 'Pezenas'));
  });

  testWidgets('the order\'s page says the customer was met once, and keeps it in the list', (tester) async {
    final setup = await _open(
      tester,
      const CustomerOrderScreen(orderId: 'order-1'),
      before: (orders, workspaceId) => orders.saveDraft(
        workspaceId,
        input: const OrderDraftInput(
          subjectId: null,
          lines: [],
          oneTimeParty: BillingPartyDraft(firstName: 'Jeanne', lastName: 'Martin'),
          requestId: 'req-1',
        ),
      ),
    );
    expect(find.byKey(const ValueKey('order-one-time-card')), findsOneWidget);
    // the order names its customer, though the customer list leaves it out
    expect(find.text('Jeanne Martin'), findsWidgets);
    await _tap(tester, 'order-one-time-keep');
    expect(find.text(_en.orderOneTimeKept), findsOneWidget);
    expect(
      [for (final c in await setup.customers.fetch(setup.workspaceId)) c.displayName],
      ['Atelier Lumi', 'Jeanne Martin'],
    );
    expect(find.byKey(const ValueKey('order-one-time-keep')), findsNothing);
  });

  test(
    'the Demo makes the customer once per request, refuses a second order for it and lets it go with the draft',
    () async {
      final customers = FakeBillingCustomerRepository();
      final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 21))..oneTimeCustomers = customers;
      const input = OrderDraftInput(
        subjectId: null,
        lines: [],
        oneTimeParty: BillingPartyDraft(lastName: 'Leroy'),
        requestId: 'req-1',
      );
      final first = await orders.saveDraft('ws', input: input);
      final again = await orders.saveDraft('ws', input: input);
      expect(again.orderId, first.orderId);
      final made = (await customers.fetch('ws', includeOneTime: true)).single;
      expect(made.oneTime, isTrue);
      await expectLater(
        orders.saveDraft(
          'ws',
          input: OrderDraftInput(subjectId: made.subjectId, lines: const []),
        ),
        throwsA(isA<OrderRefusal>().having((r) => r.kind, 'kind', OrderRefusalKind.state)),
      );
      await expectLater(
        orders.saveDraft(
          'ws',
          input: const OrderDraftInput(
            subjectId: null,
            lines: [],
            oneTimeParty: BillingPartyDraft(city: 'Sète'),
            requestId: 'req-2',
          ),
        ),
        throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', [oneTimePartyFact])),
      );
      await orders.discardDraft('ws', first.orderId);
      expect(await customers.fetch('ws', includeOneTime: true), isEmpty);
    },
  );
}
