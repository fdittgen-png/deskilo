// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3961 — the online payments the reference business already holds when the
// Demo opens, on the Demo's day, each of a bill that exists: one captured (its
// bill paid), one failed (a card that was declined), one captured and then
// reversed by the provider (waiting for someone who sees the finances), one
// whose order the provider never answered. Amounts are the bills' own, in the
// business's currency; the reversal names its amount and currency.
import 'package:deskilo/features/money/domain/payment_adjustment.dart';
import 'package:deskilo/features/money/domain/payment_intent.dart';

import '../../time/calendar_days.dart';
import '../data/demo_money.dart';
import '../data/money/demo_payment_reports.dart';

/// Seeds the intents of the Demo's online payments on [money], and tells its
/// gateway to stand in for the provider's page.
void seedDemoOnlinePayments(DemoMoney money, DateTime now) {
  money.paymentGateway.standIn = true;
  PaymentIntent intent(
    String invoiceId,
    String status, {
    required int daysAgo,
    int? cents,
    DateTime? reversedAt,
    String reason = '',
  }) {
    final invoice = money.invoices.firstWhere((i) => i.id == invoiceId);
    final n = money.paymentIntents.length + 1;
    final at = now.subtract(Duration(days: daysAgo));
    return PaymentIntent(
      id: 'demo-intent-$n',
      memberId: invoice.memberId,
      provider: 'paypal',
      orderId: 'demo-order-$n',
      period: invoice.period ?? '',
      amountCents: cents ?? invoice.totalCents,
      status: status,
      createdAt: at,
      captureId: status == 'captured' || status == 'reversed'
          ? 'demo-seed-capture-$n'
          : '',
      reference: demoDrawNumber(money, 'payment'), // #4880 the space's one series
      reversedAt: reversedAt,
      reversalReason: reason,
    );
  }

  final reversed = money.invoices.firstWhere((i) => i.id == 'demo-usage-ada-a');
  // The amount as the webhooks write it: plain decimals, two of them.
  final digits = reversed.totalCents.toString().padLeft(3, '0');
  final reversedAmount =
      '${digits.substring(0, digits.length - 2)}.${digits.substring(digits.length - 2)}';
  // The list grows one by one: each intent numbers itself from the list.
  void add(PaymentIntent p) => money.paymentIntents.add(p);
  // Ada's bill of the month, paid online.
  add(intent('demo-invoice-ada', 'captured', daysAgo: 14));
  // Bruno's card was declined; he has not paid yet.
  add(intent('demo-usage-bruno', 'failed', daysAgo: 6));
  // Ada paid a usage bill online, and the provider took it back.
  add(
    intent(
      'demo-usage-ada-a',
      'reversed',
      daysAgo: 40,
      reversedAt: addCalendarDays(now, -3),
      reason: 'Chargeback $reversedAmount ${reversed.currency}',
    ),
  );
  // Chiara's payment: the provider never answered.
  add(intent('demo-usage-chiara-c', 'created', daysAgo: 2, cents: 11327));
  // Three payments of 100 the provider reported on afterwards: two refunds of 20 and 30, a dispute the bank has not
  // decided, and one it decided for the business.
  void reported(String status, {required int daysAgo, required List<(AdjustmentKind, AdjustmentState, int, int)> records}) {
    final since = records.first.$4;
    add(intent('demo-usage-ada-a', status, daysAgo: daysAgo, cents: 10000,
        reversedAt: status == 'reversed' ? addCalendarDays(now, -since) : null,
        reason: status == 'reversed' ? records.first.$1.name : ''));
    final payment = money.paymentIntents.last;
    for (final (n, (kind, state, cents, ago)) in records.indexed) {
      money.paymentReports.add(DemoPaymentReport(
        id: '${payment.id}-record-${n + 1}',
        intentId: payment.id,
        kind: kind,
        state: state,
        amountCents: cents,
        currency: reversed.currency,
        day: addCalendarDays(now, -ago),
        reportedAt: addCalendarDays(now, -ago),
      ));
    }
  }

  reported('reversed', daysAgo: 30, records: [(AdjustmentKind.refund, AdjustmentState.done, 2000, 12), (AdjustmentKind.refund, AdjustmentState.done, 3000, 6)]);
  reported('reversed', daysAgo: 25, records: [(AdjustmentKind.dispute, AdjustmentState.open, 10000, 4)]);
  reported('captured', daysAgo: 50, records: [(AdjustmentKind.dispute, AdjustmentState.won, 10000, 20)]);
}
