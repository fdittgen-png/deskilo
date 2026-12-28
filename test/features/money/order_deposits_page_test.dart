// SPDX-License-Identifier: AGPL-3.0-or-later
// The deposit invoices of an order in the app: what the reader answers, what the form of a payment says before it is
// recorded, what goes to the server, and the list on the order's page.
import 'dart:async';

import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/all_at_once.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/orders/order_payment_deposit.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// Whose order it is.
const OrderDepositCustomer _customer = (workspaceId: 'w', id: 'c-1', name: 'Atelier Lumi');

final _en = AppLocalizationsEn();
const _format = AppFormat(locale: 'en', currencyCode: 'EUR');

/// The payment of an order with one deposit paid, one unpaid and one payment without its invoice.
Map<String, Object?> _payment({bool deposits = true}) => {
  'state': 'none',
  'advance_minor': 1000,
  'advance_pending_minor': 500,
  'advances': [
    {'payment_id': 'p-3', 'left_minor': 1000},
  ],
  if (deposits) ...{
    'deposits': [
      {'invoice_id': 'i-1', 'number': 'A-1', 'amount_minor': 30000, 'vat_minor': 5000, 'due_minor': 0, 'from_payment': true, 'asked_on': '2026-12-27'},
      {'invoice_id': 'i-2', 'number': 'A-2', 'amount_minor': 20000, 'vat_minor': 3333, 'due_minor': 20000, 'from_payment': false},
    ],
    'deposits_missing': [
      {'payment_id': 'p-3', 'amount_minor': 1000, 'missing': ['buyer_address']},
    ],
    'deposits_apply': true,
  },
};

OrderPayment _read(Map<String, Object?> json) => OrderPayment.fromJson(JsonReader.of(json, context: 'payment'));

/// The day the money of the payment came in.
final _day = DateTime(2026, 11, 18);

/// Shows what [answer] says, as the form does under its amount.
Future<void> _show(WidgetTester tester, OrderPaymentDepositAnswer answer) => tester.pumpWidget(
  ProviderScope(
    overrides: standardTestOverrides(),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: ListenableBuilder(listenable: answer, builder: (context, _) => answer.view(context))),
    ),
  ),
);

void main() {
  test('each payment counts once: the deposits that stand and the payments without one', () {
    final payment = _read(_payment());
    expect(payment.prepaidMinor, 51500);
    expect(payment.deposits!.unpaid!.number, 'A-2');
    expect(payment.deposits!.missing.single.missing, ['buyer_address']);
  });

  test('an older server names no deposits, and its figures stay what they were', () {
    final payment = _read(_payment(deposits: false));
    expect(payment.deposits, isNull);
    expect(payment.prepaidMinor, 1500);
  });

  test('an order whose payment became a deposit is not done all at once', () {
    const order = CustomerOrder(
      id: 'o-1',
      subjectId: 'c-1',
      reference: 'O-1',
      status: OrderStatus.confirmed,
      revisions: [],
      payment: OrderPayment(
        state: OrderPaymentState.none,
        deposits: OrderDeposits(standing: [OrderDeposit(invoiceId: 'i-1', number: 'A-1', amountMinor: 100)]),
      ),
    );
    expect(allAtOnceOfOrder(order, today: DateTime(2026, 12, 27)), isNull);
  });

  test('a word this app does not know is no answer', () {
    expect(() => PaymentDeposit.fromJson(JsonReader.of({'state': 'later'}, context: 'answer')), throwsFormatException);
  });

  test('the refusals name the invoice and the amounts', () {
    expect(
      orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.depositUnpaid, missing: ['A-2', '20000']), format: _format),
      allOf(contains('A-2'), contains('200.00')),
    );
    expect(orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.belowDeposits, missing: ['1250']), format: _format), contains('12.50'));
  });

  testWidgets('the form asks once the amount rests, and an old answer never stands beside a new amount', (tester) async {
    final asked = <int, Completer<CommandOutcome<PaymentDeposit>>>{};
    final answer = OrderPaymentDepositAnswer(customer: _customer, ask: (minor, _) => (asked[minor] = Completer()).future);
    addTearDown(answer.dispose);
    await _show(tester, answer);
    answer.entryChanged(30000, _day);
    await tester.pump(const Duration(milliseconds: 1));
    expect(asked.keys, [30000]);
    expect(answer.readyFor(30000, _day), isFalse, reason: 'the button waits for the answer');
    asked[30000]!.complete(const CommandDone(PaymentDeposit(PaymentDepositState.made, vatMinor: 5000)));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('order-payment-deposit-made')), findsOneWidget);
    expect((answer.readyFor(30000, _day), answer.shownVatMinor), (true, 5000));
    answer
      ..entryChanged(3000, _day)
      ..entryChanged(300, _day);
    await tester.pump();
    expect(find.byKey(const ValueKey('order-payment-deposit-made')), findsNothing);
    expect((answer.readyFor(300, _day), answer.shownVatMinor), (false, null));
    await tester.pump(const Duration(milliseconds: 600));
    expect(asked.keys, [30000, 300], reason: 'the amount passed on the way is not asked about');
    answer.entryChanged(400, _day);
    asked[300]!.complete(const CommandDone(PaymentDeposit(PaymentDepositState.made, vatMinor: 50)));
    await tester.pump();
    expect(find.byKey(const ValueKey('order-payment-deposit-made')), findsNothing, reason: 'a late answer is dropped');
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('another day asks again, and the VAT of the day before is not sent', (tester) async {
    final asked = <DateTime>[];
    final answer = OrderPaymentDepositAnswer(
      customer: _customer,
      ask: (_, paidOn) async {
        asked.add(paidOn);
        return CommandDone(PaymentDeposit(PaymentDepositState.made, vatMinor: paidOn == _day ? 1000 : 1179));
      },
    );
    addTearDown(answer.dispose);
    await _show(tester, answer);
    final later = DateTime(2026, 12, 20);
    answer.entryChanged(11000, _day);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect((answer.readyFor(11000, _day), answer.shownVatMinor), (true, 1000));
    expect(answer.readyFor(11000, later), isFalse, reason: 'what is said belongs to the other day');
    answer.entryChanged(11000, later);
    expect((answer.readyFor(11000, later), answer.shownVatMinor), (false, null));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect((answer.readyFor(11000, later), answer.shownVatMinor), (true, 1179));
    expect(asked, [_day, later]);
    answer.entryChanged(11000, null);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const ValueKey('order-payment-deposit-made')), findsNothing, reason: 'without a day nothing is said');
    expect((answer.readyFor(11000, null), asked.length), (false, 2));
  });

  testWidgets('what is missing is named with its way, and the payment can be recorded', (tester) async {
    final answer = OrderPaymentDepositAnswer(
      customer: _customer,
      ask: (_, _) async => const CommandDone(PaymentDeposit(PaymentDepositState.missing, missing: ['buyer_address'])),
    );
    addTearDown(answer.dispose);
    await _show(tester, answer);
    answer.entryChanged(100, _day);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.byKey(const ValueKey('order-payment-deposit-missing')), findsOneWidget);
    expect(find.byKey(const ValueKey('order-deposit-complete-customer')), findsOneWidget);
    expect((answer.readyFor(100, _day), answer.shownVatMinor), (true, null));
  });

  testWidgets('an unread answer holds the payment up until it is read; a changed VAT is said beside the new one', (tester) async {
    var reads = 0;
    final answer = OrderPaymentDepositAnswer(
      customer: _customer,
      ask: (_, _) async => ++reads == 1
          ? CommandUnreached(appFailureFrom(TimeoutException('no answer')))
          : CommandDone(PaymentDeposit(PaymentDepositState.made, vatMinor: reads)),
    );
    addTearDown(answer.dispose);
    await _show(tester, answer);
    answer.entryChanged(100, _day);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(answer.readyFor(100, _day), isFalse);
    await tester.tap(find.byKey(const ValueKey('order-payment-deposit-again')));
    await tester.pump();
    await tester.pump();
    expect((answer.readyFor(100, _day), answer.shownVatMinor), (true, 2));
    answer.askAgain(vatChanged: true);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('order-payment-deposit-changed')), findsOneWidget);
    expect(answer.shownVatMinor, 3);
  });
}
