// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the invoice of an order is paid on its own page: "Payment received" proposes the method the order agreed and what
// is still open, and the order then says it is paid. A month's invoice is paid the same way without a look at the
// orders; a credit note, and a person without the right, get no button.
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/features/money/domain/invoice_payment.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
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

/// The Demo's money, which says when a payment of an invoice was booked.
class _Money extends DemoMoney {
  /// Called after each payment that was booked.
  void Function()? onBooked;

  @override
  DemoInvoiceCommands get invoiceCommands => _watched;
  late final _watched = _Commands(this);
}

/// The Demo's commands of [_Money].
class _Commands extends DemoInvoiceCommands {
  _Commands(this._money) : super(_money);

  final _Money _money;

  @override
  Future<InvoicePaymentTaken> takeInvoicePayment(InvoicePaymentRequest payment) async {
    final taken = await super.takeInvoicePayment(payment);
    _money.onBooked?.call();
    return taken;
  }
}

/// Atelier Lumi's invoice [id] of 24.00, which names the [method] of the order behind it.
Invoice _invoice(String id, {String source = 'standalone', int totalMinor = 2400, PaymentMethod? method}) =>
    Invoice.fromRow({
      'id': id,
      'workspace_id': 'ws-1',
      'member_id': 'c-1',
      'member_name': 'Atelier Lumi',
      'number': id,
      'title': 'Order',
      'signature': 'sig',
      'currency': 'EUR',
      'total_cents': totalMinor,
      'issued_at': '2026-12-15T10:00:00Z',
      'source': source,
      'payment_method': method?.wireName,
      'lines': const <Object?>[],
    }, clock: (at) => at);

/// [amountMinor] paid on [invoice] by bank transfer, [on] this day.
InvoicePaymentRequest _paymentOf(Invoice invoice, int amountMinor, {required DateTime on}) => InvoicePaymentRequest(
  requestId: 'paid-before',
  workspaceId: invoice.workspaceId,
  invoiceId: invoice.id,
  amountCents: amountMinor,
  method: PaymentMethod.bankTransfer,
  paidOn: DateTime(on.year, on.month, on.day),
);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The page of [invoice], of which [paidMinor] was paid before, in the hands of a person with [rights]; [beside] it stands
/// another page. The one order there is agreed on a cheque and was invoiced as INV-2026-0012.
Future<void> openInvoice(
  WidgetTester tester,
  Invoice invoice, {
  int paidMinor = 0,
  Widget? beside,
  Set<WorkspacePermission> rights = const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
}) async {
  tester.view.physicalSize = const Size(1600, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = _Money()..invoices.add(invoice);
  if (paidMinor > 0) {
    await money.invoiceCommands.takeInvoicePayment(_paymentOf(invoice, paidMinor, on: money.clock()));
  }
  final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 12, 20, 9))
    ..seedConfirmed('ws-1', subjectId: 'c-1', lines: const [_mugs], orderedOn: DateTime(2026, 12, 14))
    ..seedMethodLast('ws-1', PaymentMethod.cheque.wireName)
    ..seedInvoicedLast('ws-1', 'INV-2026-0012', paidMinor: paidMinor);
  // the server reads the order's payment off its invoice; the Demo's orders have to be told
  money.onBooked = () => orders.seedInvoicedLast('ws-1', 'INV-2026-0012', paidMinor: invoice.totalCents);
  final page = InvoicePage(invoiceId: invoice.id);
  await pumpApp(
    tester,
    beside == null ? page : Row(children: [Expanded(child: beside), Expanded(child: page)]),
    overrides: [
      ...standardTestOverrides(money: money),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(rights),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.salesOrders}),
    ],
  );
  await _settle(tester);
}

void main() {
  final receive = find.byKey(const ValueKey('invoice-page-receive'));
  /// [text] on the page of the order, which stands beside the invoice's.
  Finder onOrder(String text) => find.descendant(of: find.byType(CustomerOrderScreen), matching: find.text(text));
  final amount = find.descendant(
    of: find.byKey(const ValueKey('invoice-payment-amount')),
    matching: find.byType(EditableText),
  );

  /// The way that is chosen in the open form.
  PaymentMethod? way(WidgetTester tester) => tester
      .widget<AppChoiceChips<PaymentMethod>>(find.byKey(const ValueKey('invoice-payment-way')))
      .selected;

  testWidgets('the invoice of an order: its method, what is open, and the order says it is paid', (tester) async {
    await openInvoice(
      tester,
      _invoice('invoice-INV-2026-0012', method: PaymentMethod.cheque),
      paidMinor: 1000,
      beside: const CustomerOrderScreen(orderId: 'order-1'),
    );
    expect(onOrder(_en.invoicingStatusPartlyPaid('€14.00')), findsOneWidget);
    expect(find.text(_en.moneyRecordPayment), findsNothing, reason: 'one way to record a payment, not two');
    await tester.tap(receive);
    await _settle(tester);
    expect(tester.widget<EditableText>(amount).controller.text, '14.00', reason: 'what is still open');
    expect(way(tester), PaymentMethod.cheque, reason: 'the method the order agreed');
    await tester.tap(find.byKey(const ValueKey('invoice-payment-save')));
    await _settle(tester);
    expect(onOrder(_en.invoicingStatusPaidUndated), findsOneWidget, reason: 'the order is read again');
    expect(find.text(_en.invoicingStatusPartlyPaid('€14.00')), findsNothing);
  });

  testWidgets('a month\'s invoice is paid the same way, and no order is asked for', (tester) async {
    await openInvoice(tester, _invoice('month', source: 'monthly'));
    await tester.tap(receive);
    await _settle(tester);
    expect(tester.widget<EditableText>(amount).controller.text, '24.00');
    final container = ProviderScope.containerOf(tester.element(find.byType(InvoicePage)));
    expect((container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository).pagesAsked, isEmpty);
  });

  testWidgets('a credit note takes no payment', (tester) async {
    await openInvoice(tester, _invoice('credit-1', totalMinor: -2400));
    expect(find.textContaining('credit-1'), findsWidgets, reason: 'the page is read');
    expect(receive, findsNothing);
  });

  testWidgets('a person without the right to issue invoices records none', (tester) async {
    await openInvoice(
      tester,
      _invoice('invoice-INV-2026-0012', method: PaymentMethod.cheque),
      rights: const {WorkspacePermission.viewFinances},
    );
    expect(find.textContaining('invoice-INV-2026-0012'), findsWidgets, reason: 'the page is read');
    expect(receive, findsNothing);
  });
}
