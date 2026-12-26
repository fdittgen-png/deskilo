// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A quote or an order half written, on its own page and in its editor: two lines, of which the second has no price.
import 'package:deskilo/core/demo/data/demo_document_charges.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quotes_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/charge_code_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';

/// The stores behind the pages, and the business the drafts are in.
typedef UnfinishedDraftBench = ({
  FakeCustomerQuoteRepository quotes,
  FakeCustomerOrderRepository orders,
  FakeBillingCustomerRepository customers,
  String workspaceId,
});

/// A line numbered [no] whose price is [price]; empty is left out.
StandaloneLine _line(String description, String no, String price) => StandaloneLine(
  description: description,
  quantity: '2',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: price,
  lineNo: no,
);

/// The lines of the half written draft as the server keeps them, by their numbers: the apron has no price.
final _lines = [_line('Mug', '10', '8'), _line('Apron', '20', '')];

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> settleDraft(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps the control [key].
Future<void> tapDraft(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await settleDraft(tester);
}

/// The text field in the control [key].
EditableText draftField(WidgetTester tester, String key) =>
    tester.widget(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)));

/// Opens [address] in a window [width] wide and [height] high, read in [locale] at the text [scale], over a half written `quote-1` and a half written `order-1`.
/// [orderHeader] is the header of the order, [lines] stand in place of the half written ones, and [extra] adds to what the pages read.
Future<UnfinishedDraftBench> openUnfinishedDraft(
  WidgetTester tester,
  String address, {
  required double width,
  List<StandaloneLine>? lines,
  List<Override> extra = const [],
  CustomerOrderHeader? orderHeader,
  double height = 900,
  double scale = 1,
  Locale? locale,
}) async {
  tester.view
    ..physicalSize = Size(width, height)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var now = DateTime(2026, 11, 21);
  final quotes = FakeCustomerQuoteRepository(clock: () => now);
  final orders = FakeCustomerOrderRepository(clock: () => now);
  final customers = FakeBillingCustomerRepository();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const CustomerQuotesScreen()),
      GoRoute(path: '/money/quotes/:id', builder: (_, s) => CustomerQuoteScreen(quoteId: s.pathParameters['id']!)),
      GoRoute(path: '/money/orders/:id', builder: (_, s) => CustomerOrderScreen(orderId: s.pathParameters['id']!)),
      GoRoute(
        path: '/money/quotes/:id/edit',
        builder: (_, s) => CustomerQuoteEditorScreen(quoteId: s.pathParameters['id']!, showMissing: Routes.showsMissing(s.uri)),
      ),
      GoRoute(
        path: '/money/orders/:id/edit',
        builder: (_, s) => CustomerOrderEditorScreen(orderId: s.pathParameters['id']!, showMissing: Routes.showsMissing(s.uri)),
      ),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    textScale: scale,
    locale: locale,
    overrides: replacingOverrides(standardTestOverrides(), [
      ...extra,
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
    ]),
  );
  await settleDraft(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  now = container.read(clockProvider).now();
  customers.seed(
    workspaceId,
    const BillingParty(
      subjectId: 'c-1',
      revision: 1,
      capacity: 'business',
      draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
    ),
  );
  final today = DateTime(now.year, now.month, now.day);
  await quotes.saveDraft(
    workspaceId,
    input: QuoteDraftInput(
      subjectId: 'c-1',
      issuedOn: today,
      validUntil: DateTime(now.year, now.month, now.day + 30),
      lines: lines ?? _lines,
    ),
  );
  await orders.saveDraft(workspaceId, input: OrderDraftInput(subjectId: 'c-1', orderedOn: today, lines: lines ?? _lines, header: orderHeader));
  // from now on a save treats the delivery charges as the server does; the drafts above stand as they were given
  final charges = DemoDocumentCharges(
    on: () => featureOn(container.read(enabledFeatureKeysProvider), 'deliveryCharges', byDefault: false),
    codes: (id) => container.read(chargeCodeRepositoryProvider).list(id),
    heldFor: (id, subjectId) => customers.policies.holdsCharges(id, SalesPolicyScope.customer, subjectId),
  );
  quotes.charges = charges;
  orders.charges = charges;
  router.go(address);
  await settleDraft(tester);
  return (quotes: quotes, orders: orders, customers: customers, workspaceId: workspaceId);
}
