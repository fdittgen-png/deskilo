// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order whose invoice was taken into a collective invoice: what the server says of it is read and said, the page leads to the
// collective invoice, and whoever may not open that one gets no dead link. A deposit in one says it on its quote, on its order and
// where it holds the final invoice up.
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/quote_deposit.dart';
import 'package:deskilo/features/money/presentation/orders/order_collective_card.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_deposit_card.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show MatchResolution;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'quote_deposit_kit.dart';

/// The line of every order here: 100.00 with its VAT.
const _line = StandaloneLine(
  description: 'Work',
  quantity: '1',
  unitCode: 'unit',
  unitLabel: 'unit',
  unEceCode: 'C62',
  unitPrice: '83.33',
);

/// The whole page of an order whose invoice is in the collective invoice [collective], as the server names it to this reader.
Future<void> _showPage(WidgetTester tester, String state, Map<String, Object?> collective) async {
  final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 20, 9));
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          key: const ValueKey('start'),
          body: Consumer(builder: (_, ref, _) => Text(ref.watch(currentWorkspaceProvider).value?.id ?? '')),
        ),
      ),
      GoRoute(path: '/order/:id', builder: (_, s) => CustomerOrderScreen(orderId: s.pathParameters['id']!)),
      GoRoute(path: '/invoices/:id', builder: (_, s) => Scaffold(body: Text('invoice ${s.pathParameters['id']}'))),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: const Size(390, 2400),
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.salesOrders}),
    ],
  );
  await settleDeposit(tester);
  final container = ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('start'))));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  orders
    ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_line], orderedOn: DateTime(2026, 12, 18))
    ..seedInvoicedLast(workspaceId, 'INV-1')
    ..seedPaymentLast(workspaceId, {
      'state': state,
      'invoice_id': 'i1',
      'paid_minor': 0,
      'open_minor': 10000,
      'collective': collective,
    });
  router.go('/order/${orders.lastSeeded(workspaceId).id}');
  await settleDeposit(tester);
}

/// The unpaid deposit of the Demo's quote and the invoice of another order of that customer, taken into one collective
/// invoice, by its id.
Future<String> _gather(WidgetTester tester, DepositBusiness business, String depositInvoice) async {
  late final String all;
  await tester.runAsync(() async {
    final orders = business.container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
    final money = business.money;
    final customer = money.invoices.firstWhere((i) => i.id == depositInvoice).memberId;
    final saved = await orders.saveDraft(depositHome, input: OrderDraftInput(subjectId: customer, lines: const [_line]));
    await orders.confirm(depositHome, saved.orderId, revision: saved.revision, version: saved.version);
    final today = money.standaloneInvoiceCommands.today;
    final prep = await orders.prepareInvoice(depositHome, saved.orderId, serviceDate: today, dueOn: today);
    final other = await orders.invoice(depositHome, saved.orderId, draftRevision: prep.draftRevision, requestId: 'other');
    all = await money.invoiceCommands.settleInvoices(
      workspaceId: depositHome,
      memberId: customer,
      invoiceIds: [depositInvoice, other.invoiceId],
    );
  });
  return all;
}

/// The payment of an order as the server answers it, in the state [state] with [collective].
OrderPayment _payment(String state, Map<String, Object?>? collective) => OrderPayment.fromJson(
  JsonReader.of({'state': state, 'invoice_id': 'i1', 'paid_minor': 0, 'open_minor': 10000, 'collective': collective}, context: 'payment'),
);

void main() {
  test('the collective invoice is read, and a part payment is not divided', () {
    final partly = _payment('partly', {'invoice_id': 's1', 'number': 'INV-3', 'divided': false});
    expect(partly.collective?.invoiceId, 's1');
    expect(partly.collective?.number, 'INV-3');
    expect(partly.amountsKnown, isFalse, reason: 'what is left of this order is unknown');
    expect(_payment('unpaid', null).collective, isNull);
    expect(_payment('unpaid', null).amountsKnown, isTrue);
  });

  test('a payment for such an order is refused with the way to the collective invoice', () {
    final l10n = AppLocalizationsEn();
    expect(
      orderRefusalText(l10n, const OrderRefusal(OrderRefusalKind.collected, missing: ['INV-3'])),
      'The invoice of this order is in collective invoice INV-3. Record the payment there.',
    );
  });

  testWidgets('the page names the collective invoice and offers to open it', (tester) async {
    await pumpApp(tester, OrderCollectiveCard(payment: _payment('unpaid', {'invoice_id': 's1', 'number': 'INV-3', 'divided': true})));
    expect(find.textContaining('collective invoice INV-3'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-collective-open')), findsOneWidget);
  });

  testWidgets('whoever may not open it reads that there is one, without a link', (tester) async {
    await pumpApp(tester, OrderCollectiveCard(payment: _payment('paid', {'invoice_id': null, 'number': null, 'divided': true})));
    expect(find.textContaining('in a collective invoice'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-collective-open')), findsNothing);
  });

  testWidgets('the whole page of the order says partly without an amount, and its link opens the collective invoice', (tester) async {
    await _showPage(tester, 'partly', {'invoice_id': 's1', 'number': 'INV-3', 'divided': false});
    expect(find.byKey(const ValueKey('order-collective-card')), findsOneWidget);
    expect(find.text('Partly paid'), findsOneWidget);
    expect(find.textContaining('collective invoice INV-3'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tapDeposit(tester, 'order-collective-open');
    expect(find.text('invoice s1'), findsOneWidget);
  });

  testWidgets('the page has the card and no link for whoever may not open the collective invoice', (tester) async {
    await _showPage(tester, 'unpaid', {'invoice_id': null, 'number': null, 'divided': true});
    expect(find.byKey(const ValueKey('order-collective-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-collective-open')), findsNothing);
  });

  testWidgets('the deposit of a quote names its collective invoice; a part payment of that one has no amount', (tester) async {
    QuoteDeposit deposit(String state, {required bool divided}) => QuoteDeposit.fromJson(
      JsonReader.of({
        'invoice_id': 'd1', 'number': 'INV-1', 'amount_minor': 3000, 'net_minor': 2500, 'vat_minor': 500, 'currency': 'EUR',
        'due_minor': state == 'given_up' ? 0 : 3000, 'given_up_minor': state == 'given_up' ? 3000 : 0, 'state': state,
        'collective': {'invoice_id': 's1', 'number': 'INV-3', 'divided': divided},
      }, context: 'deposit'),
    );
    await pumpApp(tester, Scaffold(body: QuoteDepositCard(deposit: deposit('partly', divided: false), keys: 'quote')));
    expect(find.text('Partly paid'), findsOneWidget);
    expect(find.textContaining('still due'), findsNothing);
    expect(find.text('This deposit invoice is in collective invoice INV-3. The payment is asked and recorded there.'), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-deposit-collective-open')), findsOneWidget);
    await pumpApp(tester, Scaffold(body: QuoteDepositCard(deposit: deposit('given_up', divided: false), keys: 'quote')));
    expect(find.text('Partly paid, the rest given up'), findsOneWidget);
  });

  testWidgets('a deposit in a collective invoice holds the final invoice up and leads there, until that one is paid', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    final all = await _gather(tester, business, asked.invoiceId);
    await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), 390);
    await tapDeposit(tester, 'quote-convert');
    await tapDeposit(tester, 'quote-convert-check');
    expect(find.byKey(const ValueKey('quote-convert-deposit-hold')), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-convert-deposit-record')), findsNothing, reason: 'the deposit invoice takes no payment');
    await tapDeposit(tester, 'quote-convert-deposit-collective-open');
    expect(find.text('invoice $all'), findsOneWidget);
    // paid while its page is open; back on the sheet, the final invoice is checked again
    await tester.runAsync(() async {
      final collective = business.money.invoices.firstWhere((i) => i.id == all);
      await business.money.invoiceCommands.matchInvoice(
        invoiceId: all,
        paymentLedgerId: business.money.seedPayment(collective.memberId, collective.totalCents),
        resolution: MatchResolution.exact,
        note: 'all of it',
      );
    });
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await settleDeposit(tester);
    expect(find.byKey(const ValueKey('quote-convert-deposit-hold')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page of an order says of each deposit that a collective invoice takes its money', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    final all = await _gather(tester, business, asked.invoiceId);
    final order = await business.orderOfQuote(tester);
    await business.show(tester, CustomerOrderScreen(orderId: order), 390);
    await tapDeposit(tester, 'order-deposit-${asked.invoiceId}-collective-open');
    expect(find.text('invoice $all'), findsOneWidget);
  });
}
