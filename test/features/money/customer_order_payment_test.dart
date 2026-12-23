// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How an order is paid, as the issuer meets it. A customer keeps a usual
// method, chosen in the customer's editor while sales orders are on; a new
// order shows it and takes it unless another is chosen. The order's page says
// its method, and both the page and the list say whether the order's invoice
// was paid, partly paid or not: read from the invoice, never stored on the
// order, and nothing at all before the order is invoiced. The printed
// confirmation says the method beside its payment terms.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/invoice_due_terms.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_order_payment.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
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

/// Atelier Lumi, who usually pays by bank transfer.
const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
  paymentMethod: PaymentMethod.bankTransfer,
);

/// [amountMinor] received by bank transfer before an order's invoice.
OrderPaymentInput _deposit(int amountMinor) => OrderPaymentInput(
  amountMinor: amountMinor,
  method: PaymentMethod.bankTransfer,
  paidOn: DateTime(2026, 12, 18),
);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens [screen] with sales orders [on], over fakes holding Atelier Lumi and four of its orders: order-1 confirmed
/// and not invoiced, order-2 invoiced with 10.00 of its 24.00 paid, order-3 invoiced and paid, and order-4 a draft
/// saved naming no method, which took the customer's. [before] seeds more orders, from order-5 on.
Future<(FakeCustomerOrderRepository, FakeBillingCustomerRepository, String)> _open(
  WidgetTester tester,
  Widget screen, {
  bool on = true,
  void Function(FakeCustomerOrderRepository orders, String workspaceId)? before,
}) async {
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
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
        WorkspacePermission.manageBillingCustomers,
      }),
      enabledFeaturesSyncProvider.overrideWithValue({if (on) WorkspaceFeature.salesOrders}),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(workspaceId, _lumi);
  orders
    ..usualMethodOf = ((ws, subject) => customers
        .of(ws)
        .where((c) => c.subjectId == subject)
        .firstOrNull // empty-ok: a customer the fake does not hold has no usual method
        ?.paymentMethod
        ?.wireName)
    ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 14))
    ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 15))
    ..seedInvoicedLast(workspaceId, 'INV-2026-0007', paidMinor: 1000)
    ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 16))
    ..seedInvoicedLast(workspaceId, 'INV-2026-0008', paidMinor: 2400);
  await orders.saveDraft(workspaceId, input: const OrderDraftInput(subjectId: 'c-1', lines: [_mugs]));
  before?.call(orders, workspaceId);
  container
    ..invalidate(customerOrdersProvider(workspaceId))
    ..invalidate(businessOrdersProvider(workspaceId))
    ..invalidate(billingCustomersProvider(workspaceId));
  for (final id in ['order-1', 'order-2', 'order-3', 'order-4', 'order-5']) {
    container.invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: id)));
  }
  await _settle(tester);
  return (orders, customers, workspaceId);
}

/// The payment of an order as the server answers it.
OrderPayment _payment(Map<String, Object?> json) => OrderPayment.fromJson(JsonReader.of(json));

void main() {
  test('the header reads and writes the method by its word; null writes none', () {
    const header = CustomerOrderHeader({'payment_method': 'card'});
    expect(header.paymentMethod, PaymentMethod.card);
    expect(header.statesPaymentMethod, isTrue);
    expect(header.withPaymentMethod(null).toWire(), containsPair('payment_method', null));
    expect(header.withPaymentMethod(PaymentMethod.cash).paymentMethod, PaymentMethod.cash);
    expect(const CustomerOrderHeader().statesPaymentMethod, isFalse);
    expect(const CustomerOrderHeader({'payment_method': 'barter'}).paymentMethod, isNull, reason: 'no word of ours');
  });

  test('the payment reads its states; an unknown word reads as none', () {
    expect(_payment({'state': 'none', 'invoice_id': null, 'paid_minor': 0, 'open_minor': 0}).state,
        OrderPaymentState.none);
    final partly = _payment({'state': 'partly', 'invoice_id': 'i-1', 'paid_minor': 1000, 'open_minor': 1400});
    expect((partly.state, partly.invoiceId, partly.paidMinor, partly.openMinor),
        (OrderPaymentState.partly, 'i-1', 1000, 1400));
    expect(_payment({'state': 'unpaid'}).state, OrderPaymentState.unpaid);
    expect(_payment({'state': 'paid'}).state, OrderPaymentState.paid);
    expect(_payment({'state': 'void', 'invoice_id': 'i-1', 'paid_minor': 0, 'open_minor': 0}).state, OrderPaymentState.voided);
    expect(_payment({'state': 'credited'}).state, OrderPaymentState.credited);
    expect(_payment({'state': 'settled'}).state, OrderPaymentState.none);
    expect(OrderPayment.fromJson(null).state, OrderPaymentState.none, reason: 'an older server sends no payment');
  });

  test('a refusal of the method is worded', () {
    expect(
      orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.incomplete, missing: ['payment_method'])),
      _en.orderIncomplete(_en.orderPaymentMethodFact),
    );
  });

  test('the print says the method after the payment terms, and either alone', () {
    expect(termsWithMethod('Payable within 30 days.', 'Payment method: Card'),
        'Payable within 30 days. Payment method: Card');
    expect(termsWithMethod(null, 'Payment method: Card'), 'Payment method: Card');
    expect(termsWithMethod('Payable within 30 days.', null), 'Payable within 30 days.');
    expect(termsWithMethod(' ', ''), '');
  });

  testWidgets('the customer editor chooses the usual method while sales orders are on', (tester) async {
    final (_, customers, workspaceId) = await _open(tester, const BillingCustomersScreen());
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-1')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-edit')));
    await _settle(tester);
    final field = find.byKey(const ValueKey('billing-customer-payment-method'));
    await tester.ensureVisible(field);
    expect(find.descendant(of: field, matching: find.text(_en.paymentMethodBankTransfer)), findsOneWidget);
    await tester.tap(field);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-payment-method-card')).last);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-save')));
    await _settle(tester);
    expect(customers.calls, contains('setPaymentMethod'));
    expect(customers.of(workspaceId).single.paymentMethod, PaymentMethod.card);
  });

  testWidgets('with sales orders off the customer editor offers no method', (tester) async {
    await _open(tester, const BillingCustomersScreen(), on: false);
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-1')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-edit')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('billing-customer-payment-method')), findsNothing);
  });

  testWidgets('a new order shows its customer\'s usual method; saved naming none, it takes it', (tester) async {
    final (orders, _, workspaceId) = await _open(tester, const CustomerOrderEditorScreen(orderId: newOrderId));
    await tester.tap(find.byKey(const ValueKey('order-customer')));
    await _settle(tester);
    await tester.tap(find.text('Atelier Lumi').last);
    await _settle(tester);
    final field = find.byKey(const ValueKey('order-payment-method'));
    await tester.ensureVisible(field);
    expect(find.descendant(of: field, matching: find.text(_en.paymentMethodBankTransfer)), findsOneWidget);
    expect(find.text(_en.orderPaymentMethodFromCustomer), findsOneWidget);
    // order-4 was saved sending no method: it took the customer's
    final order = await orders.orderById(workspaceId, 'order-4');
    expect(order.revisions.last.header.paymentMethod, PaymentMethod.bankTransfer);
  });

  testWidgets('a method chosen, or none, wins over the customer\'s', (tester) async {
    final (orders, _, workspaceId) = await _open(tester, const CustomerOrderEditorScreen(orderId: newOrderId));
    final cash = await orders.saveDraft(
      workspaceId,
      input: OrderDraftInput(
        subjectId: 'c-1',
        lines: const [_mugs],
        header: const CustomerOrderHeader().withPaymentMethod(PaymentMethod.cash),
      ),
    );
    final none = await orders.saveDraft(
      workspaceId,
      input: OrderDraftInput(
        subjectId: 'c-1',
        lines: const [_mugs],
        header: const CustomerOrderHeader().withPaymentMethod(null),
      ),
    );
    expect((await orders.orderById(workspaceId, cash.orderId)).revisions.last.header.paymentMethod, PaymentMethod.cash);
    expect((await orders.orderById(workspaceId, none.orderId)).revisions.last.header.paymentMethod, isNull);
  });

  testWidgets('the order page says the state of its invoice\'s payment', (tester) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-2'));
    expect(find.byKey(const ValueKey('order-payment')), findsOneWidget);
    expect(find.text(_en.invoicingStatusPartlyPaid('€14.00')), findsOneWidget);
  });

  testWidgets('the order page says its method; a draft has no payment yet', (tester) async {
    final (orders, _, workspaceId) = await _open(tester, const CustomerOrderScreen(orderId: 'order-4'));
    expect(find.text(_en.orderPaymentMethodLine(_en.paymentMethodBankTransfer)), findsOneWidget);
    expect(find.byKey(const ValueKey('order-payment')), findsNothing);
    expect((await orders.orderById(workspaceId, 'order-4')).payment.state, OrderPaymentState.none);
  });

  testWidgets('an order not invoiced shows no payment, as no method when it names none', (tester) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-1'));
    expect(find.byKey(const ValueKey('order-payment')), findsNothing, reason: 'never paid nor owing before an invoice');
    expect(find.byKey(const ValueKey('order-payment-method')), findsNothing);
  });

  testWidgets('a cancelled invoice reads as cancelled, one credited whole as credited, and neither as unpaid', (tester) async {
    final (orders, _, workspaceId) = await _open(tester, const CustomerOrdersScreen());
    orders
      ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 17))
      ..seedInvoicedLast(workspaceId, 'INV-2026-0009', voided: true)
      ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 18))
      ..seedInvoicedLast(workspaceId, 'INV-2026-0010', creditedMinor: 2400)
      ..seedConfirmed(workspaceId, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 19))
      ..seedInvoicedLast(workspaceId, 'INV-2026-0011', creditedMinor: 600, paidMinor: 1800);
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(customerOrdersProvider(workspaceId));
    await _settle(tester);
    expect(find.widgetWithText(StatusChip, _en.orderPaymentVoid), findsOneWidget);
    expect(find.widgetWithText(StatusChip, _en.invoicingStatusCredited), findsOneWidget);
    expect(find.text(_en.invoicingStatusPaidUndated), findsNWidgets(2), reason: 'a quarter credited and the rest paid is paid');
    expect(find.textContaining('Unpaid'), findsNothing);
    expect(find.textContaining(' open'), findsOneWidget, reason: 'only the order paid in part');
  });

  testWidgets('the list says the payment of each invoiced order and nothing for the others', (tester) async {
    await _open(tester, const CustomerOrdersScreen());
    expect(find.text(_en.invoicingStatusPartlyPaid('€14.00')), findsOneWidget);
    expect(find.text(_en.invoicingStatusPaidUndated), findsOneWidget);
    expect(find.textContaining(' open'), findsOneWidget, reason: 'orders 1 and 4 have no invoice: no payment to show');
  });

  test('the advances are read; an older server sends none', () {
    final read = _payment({
      'state': 'none',
      'advance_minor': 4000,
      'advance_pending_minor': 1500,
      'advances': [
        {'payment_id': 'p-1', 'left_minor': 4000},
      ],
    });
    expect((read.advanceMinor, read.advances.single.paymentId, read.advances.single.leftMinor), (4000, 'p-1', 4000));
    expect(read.advancePendingMinor, 1500);
    expect(_payment({'state': 'unpaid'}).advances, isEmpty);
    expect(_payment({'state': 'unpaid'}).advancePendingMinor, 0);
  });

  testWidgets('a payment is recorded from the order: its customer, its method, what is left, each can be changed', (
    tester,
  ) async {
    final (orders, _, workspaceId) = await _open(tester, const CustomerOrderScreen(orderId: 'order-5'), before: (orders, ws) {
      orders
        ..seedConfirmed(ws, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 17))
        ..seedMethodLast(ws, PaymentMethod.card.wireName);
    });
    await tester.tap(find.byKey(const ValueKey('order-record-payment')));
    await _settle(tester);
    expect(find.text(_en.orderAdvanceHint), findsOneWidget);
    expect(find.byKey(const ValueKey('register-payment-customer')), findsOneWidget);
    expect(find.byKey(const ValueKey('register-payment-member')), findsNothing, reason: 'the order knows its customer');
    final method = find.byKey(const ValueKey('register-payment-method'));
    expect(find.descendant(of: method, matching: find.text(PaymentMethod.card.name)), findsOneWidget);
    await tester.tap(method);
    await _settle(tester);
    await tester.tap(find.text(PaymentMethod.cash.name).last);
    await _settle(tester);
    // more than the order comes to: refused, with what can still be recorded, and the sheet stays
    final amount = find.byKey(const ValueKey('register-payment-amount'));
    await tester.enterText(amount, '9999');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('register-payment-submit')));
    await _settle(tester);
    expect(find.text(_en.orderAdvanceTooHigh('€24.00')), findsOneWidget);
    await tester.enterText(amount, '10');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('register-payment-submit')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('register-payment-submit')), findsNothing, reason: 'recorded, the sheet is closed');
    expect(orders.paymentsRecorded(workspaceId, 'order-5'), [
      isA<OrderPaymentInput>()
          .having((p) => p.amountMinor, 'amount', 1000)
          .having((p) => p.method, 'method', PaymentMethod.cash),
    ]);
    expect(find.byKey(const ValueKey('order-advance')), findsNothing, reason: 'no credit before its confirmation');
    expect(find.text(_en.orderAdvancePending('€10.00')), findsOneWidget, reason: 'the page says that it is awaited');
  });

  testWidgets('an advance not yet confirmed is shown as awaited, beside a confirmed one, and is not proposed again', (
    tester,
  ) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-5'), before: (orders, ws) {
      orders
        ..seedConfirmed(ws, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 17))
        ..seedAdvanceLast(ws, _deposit(1000))
        ..seedAdvanceLast(ws, _deposit(600), confirmed: false);
    });
    expect(find.text(_en.orderAdvanceReceived('€10.00')), findsOneWidget);
    expect(find.text(_en.orderAdvancePending('€6.00')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('order-record-payment')));
    await _settle(tester);
    expect(
      tester.widget<EditableText>(
        find.descendant(of: find.byKey(const ValueKey('register-payment-amount')), matching: find.byType(EditableText)),
      ).controller.text,
      '8',
      reason: '24.00 less the 10.00 confirmed and the 6.00 awaited',
    );
  });

  testWidgets('an advance still awaited once the order is invoiced is said, and cannot be assigned yet', (tester) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-5'), before: (orders, ws) {
      orders
        ..seedConfirmed(ws, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 17))
        ..seedAdvanceLast(ws, _deposit(600), confirmed: false)
        ..seedInvoicedLast(ws, 'INV-2026-0011');
    });
    expect(find.text(_en.orderAdvancePending('€6.00')), findsOneWidget);
    expect(find.text(_en.orderAssignAdvance('€6.00')), findsNothing);
  });

  testWidgets('an invoiced order proposes to assign its advance, and applies nothing by itself', (tester) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-5'), before: (orders, ws) {
      orders
        ..seedConfirmed(ws, subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 17))
        ..seedAdvanceLast(ws, _deposit(1000))
        ..seedInvoicedLast(ws, 'INV-2026-0011');
    });
    expect(find.text(_en.orderAdvanceReceived('€10.00')), findsOneWidget);
    expect(find.text(_en.orderAssignAdvance('€10.00')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-record-payment')), findsNothing, reason: 'an invoiced order takes no advance');
    await tester.tap(find.text(_en.orderAssignAdvance('€10.00')));
    await _settle(tester);
    final assignSheet = find.byWidgetPredicate(
      (w) => switch (w.key) {
        ValueKey<String>(:final value) => value.startsWith('assign-payment-'),
        _ => false,
      },
    );
    expect(assignSheet, findsWidgets, reason: 'the sheet that assigns any payment');
  });

  testWidgets('the page of the order\'s invoice records a payment with the order\'s method', (tester) async {
    Invoice invoice(String id) => Invoice.fromRow({
      'id': id,
      'workspace_id': 'ws-1',
      'member_id': 'c-1',
      'member_name': 'Atelier Lumi',
      'number': id,
      'title': 'Order',
      'signature': 'sig',
      'currency': 'EUR',
      'total_cents': 2400,
      'issued_at': '2026-12-15T10:00:00Z',
      'source': 'standalone',
      'lines': const <Object?>[],
    });
    await _open(
      tester,
      Scaffold(
        body: Column(
          children: [
            InvoiceOrderPayment(invoice: invoice('invoice-INV-2026-0007')),
            InvoiceOrderPayment(invoice: invoice('invoice-of-no-order')),
          ],
        ),
      ),
    );
    expect(find.byKey(const ValueKey('invoice-record-payment')), findsOneWidget, reason: 'only the invoice of an order');
    await tester.tap(find.byKey(const ValueKey('invoice-record-payment')));
    await _settle(tester);
    expect(find.text('Atelier Lumi'), findsOneWidget);
    expect(
      tester.widget<EditableText>(
        find.descendant(of: find.byKey(const ValueKey('register-payment-amount')), matching: find.byType(EditableText)),
      ).controller.text,
      '14',
      reason: 'what is still open',
    );
    expect(find.text(_en.registerPaymentHint), findsOneWidget);
  });

  testWidgets('a month\'s invoice and a credit note never ask for the orders', (tester) async {
    Invoice invoice(String source, int total) => Invoice.fromRow({
      'id': 'invoice-$source-$total',
      'workspace_id': 'ws-1',
      'member_id': 'c-1',
      'member_name': 'Atelier Lumi',
      'number': 'INV-2026-0008',
      'title': 'December',
      'signature': 'sig',
      'currency': 'EUR',
      'total_cents': total,
      'issued_at': '2026-12-15T10:00:00Z',
      'source': source,
      'lines': const <Object?>[],
    });
    await _open(
      tester,
      Scaffold(
        body: Column(
          children: [
            InvoiceOrderPayment(invoice: invoice('monthly', 2400)),
            InvoiceOrderPayment(invoice: invoice('standalone', -2400)),
          ],
        ),
      ),
    );
    expect(find.byKey(const ValueKey('invoice-record-payment')), findsNothing);
    final container = ProviderScope.containerOf(tester.element(find.byType(InvoiceOrderPayment).first));
    expect(container.exists(businessOrdersProvider('ws-1')), isFalse);
  });
}
