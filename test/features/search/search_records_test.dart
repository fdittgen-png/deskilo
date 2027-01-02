// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The search finds a quote, an order of a customer, an order to a supplier, an item of the stock and a project by its
// number or name and opens it at its address: only where its function is on and for whoever may read it, and under
// the invented name of its customer while the app is filmed.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/invoice_book_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart';
import 'package:deskilo/features/search/providers/search_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/recording_switch.dart';

/// The business of these tests.
const _ws = 'ws-1';

/// The customer every quote, order and project here is for.
const _customer = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', countryCode: 'FR'),
);

/// A customer who has an invoice too, under the name the invoice was written for.
const _invoiced = BillingParty(
  subjectId: 'member-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Nordlicht Studio', countryCode: 'DE'),
);

/// A customer whose person and town are known too.
const _brewery = BillingParty(
  subjectId: 'c-2',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(
    company: 'Brasserie du Port',
    firstName: 'Ana',
    lastName: 'Ferrand',
    city: 'Sète',
    countryCode: 'FR',
  ),
);

/// A customer of earlier days, taken out of use.
const _former = BillingParty(
  subjectId: 'c-0',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi Ancien', countryCode: 'FR'),
  archived: true,
);

/// What is quoted and ordered.
const _aprons = StandaloneLine(
  description: 'Linen apron',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '24',
);

/// The day of these tests.
final _today = DateTime(2026, 12, 20);

/// The items of the stock; nothing else is read here.
class _Items extends Fake implements StockQueries {
  @override
  Future<List<StockItem>> items(String workspaceId) async => const [
    StockItem(id: 'i-1', name: 'Oat flour', unit: 'kg'),
  ];
}

/// Quotes that cannot be read.
/// A server: it knows the customers by their true names, whatever the app shows.
class _Quotes extends FakeCustomerQuoteRepository {
  _Quotes() : super(clock: () => _today);

  @override
  Future<SalesListPage<CustomerQuoteRow>> quotesPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) => super.quotesPage(workspaceId, query, after: after, limit: limit, known: (names: const {'c-1': 'Atelier Lumi'}, currency: 'EUR'));
}

class _NoQuotes extends FakeCustomerQuoteRepository {
  _NoQuotes() : super(clock: () => _today);

  @override
  Future<List<CustomerQuote>> quotes(String workspaceId) => throw StateError('the quotes are out of reach');
}

/// Customers that cannot be read.
class _NoCustomers extends FakeBillingCustomerRepository {
  @override
  Future<List<BillingParty>> fetch(String workspaceId, {bool includeOneTime = false}) =>
      throw StateError('the customers are out of reach');
}

/// The widget with the value key [key].
Finder _k(String key) => find.byKey(ValueKey(key));

/// What a test looks at after the app is up: the numbers the quote and the order were given, and where they are.
typedef _App = ({ProviderContainer c, CustomerQuote quote, ({String id, String number}) order});

/// Starts the app with one record of each kind, without the functions [off], for a person with the rights [rights]
/// (all when null); [filmed]: while the app is recorded; [quotesFail]: with quotes that cannot be read; [invoiced]: with
/// a second customer, who has an invoice; [customers]: the list the first two are added to, a new one when null.
Future<_App> _pump(
  WidgetTester tester, {
  Set<WorkspaceFeature> off = const {},
  Set<WorkspacePermission>? rights,
  bool filmed = false,
  bool quotesFail = false,
  bool invoiced = false,
  FakeBillingCustomerRepository? customers,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final quotes = _Quotes()
    ..seedSent(
      _ws,
      subjectId: 'c-1',
      lines: const [_aprons],
      issuedOn: _today,
      validUntil: _today.add(const Duration(days: 30)),
    );
  final orders = FakeCustomerOrderRepository(clock: () => _today)
    ..seedConfirmed(_ws, subjectId: 'c-1', lines: const [_aprons], orderedOn: _today);
  final suppliers = FakeSupplierRepository();
  final purchases = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => _today)
    ..orders.add(
      const PurchaseOrder(
        id: 'po-1',
        reference: '2026-0007',
        documentNumber: 'PO-0031',
        supplierId: 's-1',
        supplierName: 'Moulin Brun',
        state: PurchaseOrderState.sent,
        currency: 'EUR',
        revision: 1,
        lines: [],
      ),
    );
  final money = DemoMoney();
  final listed = (customers ?? FakeBillingCustomerRepository())..seed(_ws, _customer);
  if (invoiced) {
    listed.seed(_ws, _invoiced);
    await money.invoiceCommands.createInvoice(workspaceId: _ws, memberId: _invoiced.subjectId, period: kTestPeriod);
  }
  final recording = recordingSwitch(start: filmed);
  final on = {...WorkspaceFeature.values}
    ..remove(WorkspaceFeature.recordingPrivacy)
    ..removeAll(off);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: money,
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {for (final f in WorkspaceFeature.values) f.name: on.contains(f)},
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(on),
        myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
        searchScopeProvider.overrideWithValue((account: 'u1', server: 'https://dev', workspace: _ws)),
        billingCustomerRepositoryProvider.overrideWithValue(listed),
        customerQuoteRepositoryProvider.overrideWithValue(quotesFail ? _NoQuotes() : quotes),
        customerOrderRepositoryProvider.overrideWithValue(orders),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        purchaseOrderRepositoryProvider.overrideWithValue(purchases),
        stockQueriesProvider.overrideWithValue(_Items()),
        projectCommandProvider.overrideWithValue(
          (w, op, data) async => op != 'projects'
              ? const {}
              : const {
                  'projects': [
                    {'id': 'p-1', 'title': 'Shop window', 'category': '', 'customer': 'c-1', 'starts': '2026-11-01'},
                  ],
                  'entries': <Object>[],
                },
        ),
        recording.override,
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final order = (await orders.orders(_ws)).orders.single;
  return (
    c: ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))),
    quote: (await quotes.quotes(_ws)).single,
    order: (id: order.id, number: order.reference!),
  );
}

/// Opens the search and types [text].
Future<void> _find(WidgetTester tester, String text) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
  await _type(tester, text);
}

/// Types [text] in the open search.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_k('search-field'), text);
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
}

/// The texts of the result [id], its name first.
List<String> _said(WidgetTester tester, String id) => [
  for (final t in tester.widgetList<Text>(find.descendant(of: _k('search-result-$id'), matching: find.byType(Text))))
    t.data ?? '',
];

/// Opens the result [id] and gives the address the app is at then.
Future<String> _open(WidgetTester tester, _App app, String id) async {
  await tester.tap(_k('search-result-$id'));
  await tester.pumpAndSettle();
  return app.c.read(routerProvider).routeInformationProvider.value.uri.path;
}

void main() {
  testWidgets('a quote is found by its number and opened at its address', (tester) async {
    final app = await _pump(tester);
    await _find(tester, app.quote.reference!);
    final id = 'quote:${app.quote.id}';
    expect(_said(tester, id), [app.quote.reference, 'Quote · Atelier Lumi']);
    final asked = (app.c.read(customerQuoteRepositoryProvider) as _Quotes).pagesAsked.last;
    expect((asked.query.text, asked.limit), (app.quote.reference, 20), reason: 'the server looks, and a few are taken');
    expect(await _open(tester, app, id), '/money/quotes/${app.quote.id}');
  });

  testWidgets('a sales order is found by its customer and opened at its address', (tester) async {
    final app = await _pump(tester);
    await _find(tester, 'atelier lumi');
    final id = 'order:${app.order.id}';
    expect(_said(tester, id), [app.order.number, 'Sales order · Atelier Lumi']);
    expect(await _open(tester, app, id), '/money/orders/${app.order.id}');
  });

  testWidgets('a purchase order is found by its number and by its supplier, and opened at its address', (tester) async {
    final app = await _pump(tester);
    await _find(tester, 'moulin');
    expect(_k('search-result-purchase-order:po-1'), findsOneWidget);
    await _type(tester, 'po-0031');
    expect(_said(tester, 'purchase-order:po-1'), ['PO-0031', 'Purchase order · Moulin Brun']);
    expect(await _open(tester, app, 'purchase-order:po-1'), '/money/purchase-orders/order/po-1');
  });

  testWidgets('an item is found by its name and opened at its address', (tester) async {
    final app = await _pump(tester);
    await _find(tester, 'oat');
    expect(_said(tester, 'item:i-1'), ['Oat flour', 'Item']);
    expect(await _open(tester, app, 'item:i-1'), '/stock/items/i-1');
  });

  testWidgets('a project is found by its title and opened at its address', (tester) async {
    final app = await _pump(tester);
    await _find(tester, 'shop window');
    expect(_said(tester, 'project:p-1'), ['Shop window', 'Project · Atelier Lumi']);
    expect(await _open(tester, app, 'project:p-1'), '/money/projects/p-1');
  });

  testWidgets('with the quotes switched off no quote is found, the order of the same customer is', (tester) async {
    final app = await _pump(tester, off: {WorkspaceFeature.customerQuotes});
    await _find(tester, 'atelier lumi');
    expect(_k('search-result-quote:${app.quote.id}'), findsNothing);
    expect(_k('search-result-order:${app.order.id}'), findsOneWidget);
  });

  testWidgets('who only sees the stock finds its items and none of the papers', (tester) async {
    final app = await _pump(tester, rights: const {WorkspacePermission.viewStock});
    await _find(tester, 'atelier lumi');
    expect(_k('search-result-quote:${app.quote.id}'), findsNothing);
    expect(_k('search-result-order:${app.order.id}'), findsNothing);
    expect(_k('search-result-project:p-1'), findsNothing);
    await _type(tester, 'moulin');
    expect(_k('search-result-purchase-order:po-1'), findsNothing);
    await _type(tester, 'oat');
    expect(_k('search-result-item:i-1'), findsOneWidget);
  });

  testWidgets('without the right to see the stock no item is found', (tester) async {
    await _pump(tester, rights: const {WorkspacePermission.issueInvoices});
    await _find(tester, 'oat');
    expect(_k('search-result-item:i-1'), findsNothing);
  });

  testWidgets('while the app is filmed a quote names its invented customer and is not found by the true one', (tester) async {
    final app = await _pump(tester, filmed: true);
    final invented = recordingName('c-1', 'Atelier Lumi');
    final id = 'quote:${app.quote.id}';
    await _find(tester, 'atelier lumi');
    expect(_k('search-result-$id'), findsNothing);
    await _type(tester, app.quote.reference!);
    expect(_said(tester, id), [app.quote.reference, 'Quote · $invented']);
    await _type(tester, invented);
    expect(_said(tester, id), [app.quote.reference, 'Quote · $invented'], reason: 'the server is asked for the customer who bears it');
  });

  testWidgets('a customer without an invoice is found by name and opens on the customers page', (tester) async {
    final app = await _pump(tester);
    await _find(tester, 'atelier lumi');
    expect(_said(tester, 'customer:c-1').first, 'Atelier Lumi');
    expect(await _open(tester, app, 'customer:c-1'), '/money/customers');
    expect(app.c.read(routerProvider).routeInformationProvider.value.uri.queryParameters, {'customer': 'c-1'});
  });

  testWidgets('a customer who is in the list and has an invoice is one answer', (tester) async {
    final app = await _pump(tester, invoiced: true);
    final invoice = (await app.c.read(invoicesProvider.future)).single;
    await _find(tester, 'nordlicht');
    expect(_k('search-result-customer:member-1'), findsOneWidget);
    await _type(tester, invoice.clientName);
    expect(_k('search-result-customer:member-1'), findsOneWidget, reason: 'by the name on the invoice as well');
    expect(await _open(tester, app, 'customer:member-1'), '/money/customers');
  });

  testWidgets('with the customers page switched off who has an invoice opens at the address of the invoices', (tester) async {
    final app = await _pump(tester, invoiced: true, off: {WorkspaceFeature.billingCustomers});
    await _find(tester, 'atelier lumi');
    expect(_k('search-result-customer:c-1'), findsNothing, reason: 'no page shows a customer without an invoice');
    await _type(tester, (await app.c.read(invoicesProvider.future)).single.clientName);
    expect(await _open(tester, app, 'customer:member-1'), '/invoices/customer/member-1');
  });

  testWidgets('when the list of customers cannot be read who has an invoice is still found', (tester) async {
    final app = await _pump(tester, invoiced: true, customers: _NoCustomers());
    await _find(tester, (await app.c.read(invoicesProvider.future)).single.clientName);
    expect(await _open(tester, app, 'customer:member-1'), '/invoices/customer/member-1');
  });

  testWidgets('a customer is found by the name of the person and by the town', (tester) async {
    await _pump(tester, customers: FakeBillingCustomerRepository()..seed(_ws, _brewery));
    await _find(tester, 'ferrand');
    expect(_said(tester, 'customer:c-2'), ['Brasserie du Port', 'Customer · Sète']);
    await _type(tester, 'sète');
    expect(_k('search-result-customer:c-2'), findsOneWidget);
  });

  testWidgets('a customer taken out of use is found after those in use', (tester) async {
    await _pump(tester, customers: FakeBillingCustomerRepository()..seed(_ws, _former));
    await _find(tester, 'atelier lumi');
    double top(String customer) => tester.getTopLeft(_k('search-result-customer:$customer')).dy;
    expect(top('c-1'), lessThan(top('c-0')));
  });

  testWidgets('who may not read the customers finds none', (tester) async {
    await _pump(tester, invoiced: true, rights: const {WorkspacePermission.viewStock, WorkspacePermission.viewMyMoney});
    await _find(tester, 'atelier lumi');
    expect(_k('search-result-customer:c-1'), findsNothing);
    await _type(tester, 'nordlicht');
    expect(_k('search-result-customer:member-1'), findsNothing);
  });

  testWidgets('while the app is filmed a customer is found by the invented name only', (tester) async {
    await _pump(tester, filmed: true);
    await _find(tester, 'atelier lumi');
    expect(_k('search-result-customer:c-1'), findsNothing);
    await _type(tester, recordingName('c-1', 'Atelier Lumi'));
    expect(_k('search-result-customer:c-1'), findsOneWidget);
  });

  testWidgets('quotes that cannot be read leave the orders standing', (tester) async {
    final app = await _pump(tester, quotesFail: true);
    await _find(tester, 'atelier lumi');
    expect(_k('search-result-quote:${app.quote.id}'), findsNothing);
    expect(_k('search-result-order:${app.order.id}'), findsOneWidget);
  });
}
