// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever stands on a customer or a supplier and starts a document from the search finds them chosen, as if chosen by
// hand: from a supplier's page a purchase order, from an open record on Customers a quote and an order. From a page
// about nobody, or with an id the picker does not offer, nobody is chosen and nothing is said; a form that was only
// opened this way closes without a question. The address says whom a page is about; an open customer's is a link.
import 'package:deskilo/app/address_party.dart';
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_order_page.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_record.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart';
import 'package:deskilo/features/search/providers/search_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/demo_money.dart';
import '../helpers/mock_providers.dart';
import '../helpers/recording_switch.dart';

/// The business of these tests.
const _ws = 'ws-1';

/// The customer the pages here are about.
const _customer = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', countryCode: 'FR'),
);

/// A customer no new document is offered for.
const _gone = BillingParty(
  subjectId: 'c-2',
  revision: 1,
  capacity: 'business',
  archived: true,
  draft: BillingPartyDraft(company: 'Maison Close', countryCode: 'FR'),
);

/// The widget with the value key [key].
Finder _k(String key) => find.byKey(ValueKey(key));

/// The text [text] inside the widget with the value key [key].
Finder _in(String key, String text) => find.descendant(of: _k(key), matching: find.textContaining(text));

/// Whether the document has a customer: only then its button [save] can be pressed.
bool _hasCustomer(WidgetTester tester, String save) => tester.widget<ButtonStyleButton>(_k(save)).enabled;

/// Starts the app at the desk with one customer, one archived customer and one supplier; [filmed]: while it is recorded.
Future<GoRouter> _app(WidgetTester tester, {bool filmed = false}) async {
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final on = {...WorkspaceFeature.values}..remove(WorkspaceFeature.recordingPrivacy);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: DemoMoney(),
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {for (final f in WorkspaceFeature.values) f.name: on.contains(f)},
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(on),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
        attentionProvider.overrideWith((ref) async => const []),
        searchScopeProvider.overrideWithValue((account: 'u1', server: 'https://dev', workspace: _ws)),
        billingCustomerRepositoryProvider.overrideWithValue(
          FakeBillingCustomerRepository()
            ..seed(_ws, _customer)
            ..seed(_ws, _gone),
        ),
        supplierRepositoryProvider.overrideWithValue(
          FakeSupplierRepository()..suppliers.add(const Supplier(id: 's-1', number: '7', name: 'Moulin Brun')),
        ),
        recordingSwitch(start: filmed).override,
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider);
}

/// Goes to [address] and waits for its page.
Future<void> _go(WidgetTester tester, GoRouter router, String address) async {
  router.go(address);
  await tester.pumpAndSettle();
}

/// Opens the search, types [text] and starts the action [id].
Future<void> _start(WidgetTester tester, String text, String id) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
  await tester.enterText(_k('search-field'), text);
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
  await tester.tap(_k('search-result-action:$id'));
  await tester.pumpAndSettle();
}

/// Closes the form of the type [form] by its button [key] and expects that nothing is asked.
Future<void> _closes(WidgetTester tester, Type form, String key) async {
  await tester.tap(_k(key));
  await tester.pumpAndSettle();
  expect(find.byType(AlertDialog), findsNothing);
  expect(find.byType(form), findsNothing);
}

void main() {
  test('the address of a page says whom the page is about', () {
    AddressParty? of(String address) => addressParty(Uri.parse(address));
    expect(of('/money/suppliers/s-1'), (customer: null, supplier: 's-1'));
    expect(of('/invoices/customer/c-1'), (customer: 'c-1', supplier: null));
    expect(of('/invoices/customer/a%20b'), (customer: 'a b', supplier: null));
    expect(of(Routes.moneyCustomer('c-1')), (customer: 'c-1', supplier: null));
    for (final nobody in [
      Routes.moneyCustomers,
      '/money/customers?customer=',
      Routes.moneySuppliers,
      Routes.workspaceOverview,
      '/invoices/i-1',
      '/money/quotes/q-1',
      '/',
    ]) {
      expect(of(nobody), isNull, reason: nobody);
    }
  });

  testWidgets('from the page of a supplier a purchase order starts to that supplier', (tester) async {
    final router = await _app(tester);
    await _go(tester, router, '/money/suppliers/s-1');
    await _start(tester, 'new purchase order', 'new-purchase-order');
    expect(find.byType(PurchaseOrderPage), findsOneWidget);
    expect(_in('purchase-order-supplier', 'Moulin Brun'), findsWidgets);
    await _closes(tester, PurchaseOrderPage, 'long-task-close');
  });

  testWidgets('from the open record of a customer a quote and an order start for that customer', (tester) async {
    final router = await _app(tester);
    await _go(tester, router, Routes.moneyCustomers);
    await tester.tap(find.text('Atelier Lumi').first);
    await tester.pumpAndSettle();
    expect(find.byType(BillingCustomerRecord), findsOneWidget);
    expect(router.state.uri.toString(), Routes.moneyCustomer('c-1'));
    await _start(tester, 'new quote', 'new-quote');
    expect(_in('quote-customer', 'Atelier Lumi'), findsOneWidget);
    await _closes(tester, CustomerQuoteEditorScreen, 'quote-editor-close');

    // the address of the record is a link: it opens the record
    await _go(tester, router, Routes.moneyCustomer('c-1'));
    expect(find.byType(BillingCustomerRecord), findsOneWidget);
    await _start(tester, 'new sales order', 'new-order');
    expect(_in('order-customer', 'Atelier Lumi'), findsOneWidget);
    await _closes(tester, CustomerOrderEditorScreen, 'order-editor-close');
  });

  testWidgets('a new invoice starts for the customer its address names, and keeps them', (tester) async {
    final router = await _app(tester);
    await _go(tester, router, Routes.invoicingStandaloneNewFor('c-1'));
    expect(_in('standalone-customer', 'Atelier Lumi'), findsOneWidget);
    await _go(tester, router, Routes.invoicingStandaloneNew);
    expect(_in('standalone-customer', 'Atelier Lumi'), findsOneWidget, reason: 'the invoice begun is not touched');
  });

  testWidgets('from the Overview nobody is chosen', (tester) async {
    final router = await _app(tester);
    await _go(tester, router, Routes.workspaceOverview);
    await _start(tester, 'new quote', 'new-quote');
    expect(_hasCustomer(tester, 'quote-save-draft'), isFalse);
    expect(find.textContaining('Atelier Lumi'), findsNothing);
    expect(router.state.uri.toString(), Routes.moneyQuoteNew);
  });

  testWidgets('an unknown or an archived one chooses nobody and says nothing', (tester) async {
    final router = await _app(tester);
    for (final id in ['nobody', 'c-2']) {
      await _go(tester, router, Routes.moneyQuoteNewFor(id));
      expect(_hasCustomer(tester, 'quote-save-draft'), isFalse, reason: id);
      await _closes(tester, CustomerQuoteEditorScreen, 'quote-editor-close');
      await _go(tester, router, Routes.moneyOrderNewFor(id));
      expect(_hasCustomer(tester, 'order-save-draft'), isFalse, reason: id);
      await _closes(tester, CustomerOrderEditorScreen, 'order-editor-close');
    }
    await _go(tester, router, Routes.purchaseOrderNewFor('nobody'));
    expect(_k('purchase-order-supplier'), findsOneWidget);
    expect(_in('purchase-order-supplier', 'Moulin Brun'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('while the app is filmed the chosen customer has an invented name', (tester) async {
    final router = await _app(tester, filmed: true);
    await _go(tester, router, Routes.moneyQuoteNewFor('c-1'));
    expect(_hasCustomer(tester, 'quote-save-draft'), isTrue);
    expect(_in('quote-customer', recordingName('c-1', 'Atelier Lumi')), findsOneWidget);
    expect(find.textContaining('Atelier Lumi'), findsNothing);
  });
}
