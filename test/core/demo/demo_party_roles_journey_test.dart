// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One party that sells to and buys from the reference business. Atelier Lumi rents its rooms and repairs its lamps: the
// owner reads on the customer's record that it is a supplier too and what is owed to it, and what the customer owes
// stays its own invoices, apart. A colleague who keeps the billing customers without a purchasing right sees the
// customer and no trace of the supplier.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/suppliers_desk.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/customer_statement_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/money/providers/supplier_balance_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

const _customer = 'demo-customer-lumi', _supplier = 'demo-supplier-lumi';

/// A page and its transition, in bounded frames.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Opens the Demo's billing customers as the journey's persona at a desk window, with Atelier Lumi's record beside them.
Future<ProviderContainer> _openLumi(WidgetTester tester, DemoJourney journey) async {
  tester.view.physicalSize = const Size(1440, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  journey.root
      .read(pendingDemoLinkProvider.notifier)
      .hold(DemoLink.parse({'space': 'pezenas', 'persona': journey.persona.name, 'to': '/reserve'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  container.read(routerProvider).go('/money/customers');
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('billing-customer-row-$_customer')));
  await _settle(tester);
  expect(find.byKey(const ValueKey('billing-customer-record-$_customer')), findsOneWidget);
  return container;
}

void main() {
  testWidgets('the owner reads both roles of Atelier Lumi, each balance apart', (tester) async {
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    final container = await _openLumi(tester, journey);
    Future<CustomerStatement> statement() async => (await tester.runAsync(
      () => container.read(customerStatementReaderProvider).read('ws-1', _customer, journey.fixture.seededAt),
    ))!;
    int due(CustomerStatement s) => s.currencies.fold(0, (sum, c) => c.currency == 'EUR' ? sum + c.stillDueCents : sum);
    final before = due(await statement());

    // the business sells to it: two hours of a room
    final commands = container.read(standaloneInvoiceCommandsProvider);
    await tester.runAsync(() async {
      final saved = await commands.saveDraft(
        workspaceId: 'ws-1',
        draft: StandaloneDraft(
          subjectMemberId: _customer,
          serviceDate: journey.fixture.seededAt,
          dueOn: journey.fixture.seededAt.add(const Duration(days: 30)),
          lines: const [
            StandaloneLine(
              description: 'Meeting room',
              quantity: '2',
              unitCode: 'hour',
              unitLabel: 'h',
              unEceCode: 'HUR',
              unitPrice: '100',
            ),
          ],
        ),
      );
      await commands.issue(
        workspaceId: 'ws-1',
        draftId: saved.draftId,
        revision: saved.revision,
        requestId: 'party-roles',
      );
    });
    await _settle(tester);
    final owed = due(await statement()) - before;
    expect(owed, greaterThanOrEqualTo(20000), reason: 'the invoice is owed in full: the bill of the supplier takes nothing off');

    // and buys from it: the lamps' bill
    final balances = await container.read(supplierBalancesProvider('ws-1').future);
    final lumi = balances.where((b) => b.supplierId == _supplier).single;
    expect((lumi.currency, lumi.remainingCents), ('EUR', 9600));
    final tile = find.byKey(const ValueKey('member-role-supplier-$_supplier'));
    await tester.ensureVisible(tile);
    await _settle(tester); // what stands above it, the business with the customer, moved it below the fold
    expect(find.descendant(of: tile, matching: find.text('Also a supplier: Atelier Lumi')), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.text('You owe this supplier: €96.00')), findsOneWidget);

    // the supplier opens by its own address, and Back returns to the customer
    await tester.tap(tile);
    await _settle(tester);
    expect(container.read(routerProvider).routerDelegate.state.uri.path, '/money/suppliers/$_supplier');
    expect(find.byType(SupplierRecord), findsOneWidget);
    expect(find.text('Also a billing customer: Atelier Lumi'), findsOneWidget);
    await tester.pageBack();
    await _settle(tester);
    expect(find.byType(SupplierRecord), findsNothing);
    expect(find.byKey(const ValueKey('billing-customer-record-$_customer')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the record leads to the account and the orders of the customer, and New opens for it', (tester) async {
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    final container = await _openLumi(tester, journey);
    String at() => container.read(routerProvider).routerDelegate.state.uri.toString();
    Future<void> press(String key) async {
      final target = find.byKey(ValueKey(key));
      await tester.ensureVisible(target);
      await _settle(tester);
      await tester.tap(target);
      await _settle(tester);
    }

    await press('customer-figure-owes');
    expect(at(), '/invoices/customer/$_customer');
    await tester.pageBack();
    await _settle(tester);

    // the list stays with this customer while one of its orders is open beside it
    await press('customer-figure-orders');
    expect(find.text('Orders of Atelier Lumi'), findsOneWidget);
    final rows = find.descendant(of: find.byType(CustomerOrdersScreen), matching: find.text('Atelier Lumi'));
    expect(rows, findsWidgets);
    await tester.tap(rows.first);
    await _settle(tester);
    expect(at(), startsWith('/money/orders/'));
    expect(find.text('Orders of Atelier Lumi'), findsOneWidget);
    container.read(routerProvider).pop();
    await _settle(tester);
    container.read(routerProvider).pop();
    await _settle(tester);
    expect(find.byKey(const ValueKey('billing-customer-record-$_customer')), findsOneWidget);

    for (final (line, page, prefix) in const [
      ('customer-new-quote', CustomerQuoteEditorScreen, 'quote'),
      ('customer-new-order', CustomerOrderEditorScreen, 'order'),
      ('customer-new-invoice', StandaloneInvoiceScreen, 'standalone'),
    ]) {
      await press('customer-new');
      await press(line);
      final editor = find.byType(page);
      expect(editor, findsOneWidget, reason: line);
      expect(
        find.descendant(of: editor, matching: find.textContaining('Atelier Lumi')),
        findsWidgets,
        reason: 'the $prefix is for the customer already',
      );
      // nothing was typed: Back leads to the record
      container.read(routerProvider).pop();
      await _settle(tester);
      expect(find.byKey(const ValueKey('billing-customer-record-$_customer')), findsOneWidget, reason: line);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a colleague without a purchasing right sees the customer and no trace of the supplier', (tester) async {
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    // the owner leaves the administrators the billing customers and nothing of the purchases
    await journey.fixture.workspaces.setRolePermissions('ws-1', 'admin', ['manageBillingCustomers']);
    journey.root.read(demoSessionControllerProvider.notifier).viewAs(DemoPersona.admin);
    await _openLumi(tester, journey);
    expect(journey.persona, DemoPersona.admin);
    final record = find.byKey(const ValueKey('billing-customer-record-$_customer'));
    expect(find.descendant(of: record, matching: find.text('Atelier Lumi')), findsWidgets);
    expect(
      find.descendant(
        of: record,
        matching: find.textContaining(RegExp('supplier', caseSensitive: false), skipOffstage: false),
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(find.textContaining('96.00', skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
