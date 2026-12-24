// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor of an order over a business with two customers and a project book, for the tests of its first card and of where
// its lines stand.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/mock_providers.dart';
import '../../../helpers/pump_app.dart';
import 'four_line_quote.dart' show settleLines;

/// A project of [customer] as the project book answers it, running since long ago unless its days say otherwise.
Map<String, Object?> projectOf(String customer, {required String id, required String title, String starts = '2020-01-01', String? ends}) =>
    {'id': id, 'customer': customer, 'title': title, 'category': 'Works', 'starts': starts, 'ends': ends};

/// The project book of a test: what it answers can change, and it can fail.
class TestProjectBook {
  TestProjectBook(this.projects);

  /// The projects it answers with.
  final List<Map<String, Object?>> projects;

  /// Whether reading it fails.
  bool fails = false;

  /// What the server answers to a reading of the book.
  Map<String, Object?> read() => fails ? throw StateError('no answer') : {'projects': projects, 'entries': const <Object?>[]};
}

/// What a test holds of an open editor.
typedef OpenOrder = ({FakeCustomerOrderRepository orders, String workspaceId});

/// Opens the editor on a page of [size] over the project [book]: a new order, or the draft [saved], read in [locale] at the
/// text [scale]. Its customers are Atelier Lumi (c-1) and Boulangerie Noor (c-2).
Future<OpenOrder> openOrderEditor(
  WidgetTester tester, {
  required TestProjectBook book,
  OrderDraftInput? saved,
  Size size = const Size(1440, 900),
  String locale = 'en',
  double scale = 1,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 20, 9));
  final customers = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    null,
    locale: Locale(locale),
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => CustomerOrderEditorScreen(orderId: saved == null ? newOrderId : 'order-1')),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.salesOrders, WorkspaceFeature.standaloneInvoicing}),
      projectCommandProvider.overrideWithValue((_, _, _) async => book.read()),
    ],
  );
  await settleLines(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  for (final (id, name) in const [('c-1', 'Atelier Lumi'), ('c-2', 'Boulangerie Noor')]) {
    customers.seed(
      workspaceId,
      BillingParty(
        subjectId: id,
        revision: 1,
        capacity: 'business',
        draft: BillingPartyDraft(company: name, city: 'Pezenas', countryCode: 'FR'),
      ),
    );
  }
  if (saved != null) {
    await orders.saveDraft(workspaceId, input: saved);
    container.invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')));
  }
  container.invalidate(billingCustomersProvider(workspaceId));
  await settleLines(tester);
  return (orders: orders, workspaceId: workspaceId);
}

/// Chooses the customer [id] in the order's customer field.
Future<void> chooseOrderCustomer(WidgetTester tester, String id) async {
  await tester.ensureVisible(find.byKey(const ValueKey('order-customer')));
  await tester.tap(find.byKey(const ValueKey('order-customer')));
  await settleLines(tester);
  await tester.tap(find.byKey(ValueKey('customer-pick-$id')));
  await settleLines(tester);
}

/// Opens the picker [field] and takes the choice keyed [choice].
Future<void> chooseInPicker(WidgetTester tester, String field, String choice) async {
  await tester.ensureVisible(find.byKey(ValueKey(field)));
  await tester.tap(find.byKey(ValueKey(field)));
  await settleLines(tester);
  await tester.tap(find.byKey(ValueKey(choice)).last);
  await settleLines(tester);
}
