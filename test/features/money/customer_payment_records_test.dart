// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer reads on the page of the own online payment what was paid back and what is left, reached from the bill, and nothing
// of what the business said about it, nor anything of another customer.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_feature_gate.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_reports.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/realtime/realtime_providers.dart';
import 'package:deskilo/features/money/domain/reported_payment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/fake_realtime_sync.dart';
import '../../helpers/mock_providers.dart';

/// A payment of 100 of [memberId]; a refund of a part turned it as a whole, as the server does.
PaymentIntent _payment(String id, String memberId, {String status = 'reversed'}) => PaymentIntent(
  id: id,
  memberId: memberId,
  provider: 'stripe',
  orderId: 'cs_$id',
  period: kTestPeriod,
  amountCents: 10000,
  currency: 'EUR',
  status: status,
  createdAt: kTestNow,
  reference: 'PAY-$id',
  reversedAt: status == 'reversed' ? kTestNow : null,
  reversalReason: status == 'reversed' ? 'refund 20.00 EUR' : '',
);

/// A refund of 20 of the payment [intentId], which the business has explained in a sentence of its own.
DemoPaymentReport _refund(String id, String intentId) => DemoPaymentReport(
  id: id,
  intentId: intentId,
  kind: AdjustmentKind.refund,
  state: AdjustmentState.done,
  amountCents: 2000,
  currency: 'EUR',
  day: kTestNow,
  reportedAt: kTestNow,
)..answers.addAll([
    (0, AdjustmentAnswer(what: AdjustmentWhat.words, saidAt: kTestNow, owes: OwesAgain.no, sentence: 'goodwill, never again', saidByMemberId: 'owner-1')),
    (0, AdjustmentAnswer(what: AdjustmentWhat.earlierApp, saidAt: kTestNow)),
  ]);

/// Opens the app as a plain customer of the business, on the bill.
Future<void> _openBill(WidgetTester tester, DemoMoney money, {FakeRealtimeSync? realtime}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.myMember = workspace.myMember.copyWith(isOwner: false, isAdmin: false);
  money.functions = DemoMoneyFunctions(workspace);
  await tester.pumpWidget(ProviderScope(
    overrides: standardTestOverrides(money: money, workspace: workspace, realtime: realtime),
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('My finances'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the customer opens the page of the own payment from the bill, of which only a part was paid back', (tester) async {
    final money = DemoMoney()
      ..paymentIntents.addAll([_payment('own', 'member-1'), _payment('other', 'member-2')])
      ..paymentReports.addAll([_refund('r-own', 'own'), _refund('r-other', 'other')]);
    await _openBill(tester, money);
    expect(find.textContaining('PAY-other'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('online-payment-reversed-own')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pay-record-r-own')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('pay-record-left')), matching: find.textContaining('80.00')), findsOneWidget);
    for (final kept in ['goodwill', 'Looked at', 'owe', 'Nobody has said']) {
      expect(find.textContaining(kept), findsNothing, reason: kept);
    }
    for (final key in ['pay-record-say-r-own', 'pay-record-earlier-r-own', 'pay-record-invoice-r-own', 'pay-record-r-other']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
  });

  testWidgets('the address of the payment of another customer shows nothing of it', (tester) async {
    final money = DemoMoney()
      ..paymentIntents.add(_payment('other', 'member-2'))
      ..paymentReports.add(_refund('r-other', 'other'));
    await _openBill(tester, money);
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(Routes.moneyOnlinePayment('other'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pay-record-not-shown')), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-record-r-other')), findsNothing);
    expect(find.textContaining('PAY-other'), findsNothing);
  });

  testWidgets('a refund that is reported while the bill is open brings the way to the page', (tester) async {
    final money = DemoMoney()..paymentIntents.add(_payment('own', 'member-1', status: 'captured'));
    final realtime = FakeRealtimeSync();
    await _openBill(tester, money, realtime: realtime);
    expect(find.byKey(const ValueKey('online-payment-reversed-own')), findsNothing);
    money.paymentIntents[0] = _payment('own', 'member-1');
    money.paymentReports.add(_refund('r-own', 'own'));
    realtime.emit('payment_intents');
    await tester.pump(kRealtimeDebounce * 2);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('online-payment-reversed-own')), findsOneWidget);
  });
}
