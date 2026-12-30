// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person sees of the refunds, disputes and fees a payment provider reported, and how they say what each was.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_reports.dart';
import 'package:deskilo/features/money/domain/reported_payment.dart';
import 'package:deskilo/features/money/presentation/online_payments/online_payment_page.dart';
import 'package:deskilo/features/money/presentation/online_payments/say_what_it_was_sheet.dart';
import 'package:deskilo/features/money/presentation/screens/recorded_payments_screen.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice, InvoiceLine;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A payment of 100.
PaymentIntent _payment() => PaymentIntent(
  id: 'pi-1',
  memberId: 'm-1',
  provider: 'stripe',
  orderId: 'cs_1',
  period: '2026-12',
  amountCents: 10000,
  currency: 'EUR',
  status: 'reversed',
  createdAt: DateTime.utc(2026, 12, 28),
  reference: 'PAY-2026-0001',
  reversedAt: DateTime.utc(2027, 1, 3),
  reversalReason: 'refund',
);

/// One record of that payment, of [cents] on the [day] of January.
DemoPaymentReport _record(String id, int? cents, int day, {AdjustmentKind kind = AdjustmentKind.refund, AdjustmentState state = AdjustmentState.done, String currency = 'EUR'}) =>
    DemoPaymentReport(
      id: id,
      intentId: 'pi-1',
      kind: kind,
      state: state,
      amountCents: cents,
      currency: currency,
      day: DateTime.utc(2027, 1, day, 12),
      reportedAt: DateTime.utc(2027, 1, day, 12),
    );

/// The Demo's money with the payment and [records].
DemoMoney _money(List<DemoPaymentReport> records) => DemoMoney()
  ..paymentIntents.add(_payment())
  ..paymentReports.addAll(records);

/// Shows [page] over [money].
Future<void> _show(WidgetTester tester, DemoMoney money, Widget page, {Size size = const Size(800, 1600), double textScale = 1, Locale? locale}) async {
  if (textScale != 1) {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  await pumpApp(
    tester,
    page,
    overrides: standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), money: money),
    size: size,
    locale: locale ?? const Locale('en'),
  );
  await tester.pumpAndSettle();
}

const _page = OnlinePaymentPage(intentId: 'pi-1');
final _left = find.byKey(const ValueKey('pay-record-left'));

/// The words under [finder] together.
String _textIn(WidgetTester tester, Finder finder) =>
    [for (final t in tester.widgetList<Text>(find.descendant(of: finder, matching: find.byType(Text)))) t.data ?? ''].join(' ');

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('20 and 30 of 100: 50 left', (tester) async {
    await _show(tester, _money([_record('r-1', 2000, 3), _record('r-2', 3000, 9)]), _page);
    final said = _textIn(tester, _left);
    expect(said, allOf(contains('20.00'), contains('30.00'), contains('50.00'), contains('left')));
    expect(find.byKey(const ValueKey('pay-record-r-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-record-r-2')), findsOneWidget);
  });

  testWidgets('an amount not reported shows no sum', (tester) async {
    await _show(tester, _money([_record('r-1', 2000, 3), _record('r-2', null, 9)]), _page);
    final said = _textIn(tester, _left);
    expect(said, contains('not reported'));
    expect(said, isNot(contains('80.00')));
    expect(said, isNot(contains('20.00')));
  });

  testWidgets('more than the payment is said in words, and another currency stands beside it', (tester) async {
    await _show(
      tester,
      _money([_record('r-1', 6000, 3), _record('r-2', 10000, 9, kind: AdjustmentKind.dispute, state: AdjustmentState.open), _record('r-3', 500, 10, currency: 'CHF')]),
      _page,
    );
    final said = _textIn(tester, _left);
    expect(said, allOf(contains('more than was paid'), contains('another currency'), isNot(contains(' left.'))));
  });

  testWidgets('a record that waits stands on the card once, said it is gone', (tester) async {
    final money = _money([_record('r-1', 2000, 3), _record('r-2', 3000, 9)]);
    await _show(tester, money, const RecordedPaymentsScreen());
    expect(find.byKey(const ValueKey('waiting-record-r-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('waiting-record-r-2')), findsOneWidget);

    await _tap(tester, 'waiting-record-say-r-1');
    await _tap(tester, 'pay-record-what-words');
    await tester.enterText(find.byKey(const ValueKey('pay-record-sentence')), 'agreed on the phone');
    await _tap(tester, 'pay-record-owes-no');
    await _tap(tester, 'pay-record-save');
    expect(find.byKey(const ValueKey('waiting-record-r-1')), findsNothing);
    expect(find.byKey(const ValueKey('waiting-record-r-2')), findsOneWidget);
    expect(money.paymentReports.first.answers.single.$2.sentence, 'agreed on the phone');
  });

  testWidgets('nothing is preselected and Save says what is missing', (tester) async {
    final money = _money([_record('r-1', 2000, 3)]);
    await _show(tester, money, _page);
    await _tap(tester, 'pay-record-say-r-1');
    await _tap(tester, 'pay-record-save');
    expect(find.byKey(const ValueKey('pay-record-missing-what')), findsOneWidget);
    await _tap(tester, 'pay-record-what-credit_note');
    expect(find.byKey(const ValueKey('pay-record-none')), findsOneWidget);
    await _tap(tester, 'pay-record-what-words');
    await _tap(tester, 'pay-record-save');
    expect(find.text('Write a sentence.'), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-record-missing-owes')), findsOneWidget);
    expect(money.paymentReports.single.answers, isEmpty);
  });

  testWidgets('a credit note of the customer is chosen from the list by its number', (tester) async {
    final money = _money([_record('r-1', 2000, 3)]);
    money.invoices.add(Invoice(
      id: 'cn-1', number: 'A-2', workspaceId: 'ws-1', memberId: 'm-1', issuedAt: DateTime.utc(2027, 1, 4),
      title: 'Credit', lines: const <InvoiceLine>[], totalCents: -2000, currency: 'EUR', creditOfInvoiceId: 'bill-1',
      memberName: 'Ada', memberAddress: '', workspaceName: 'Office', workspaceAddress: '', issuerName: 'Owner', signature: '',
    ));
    await _show(tester, money, _page);
    await _tap(tester, 'pay-record-say-r-1');
    await _tap(tester, 'pay-record-what-credit_note');
    expect(find.text('A-2'), findsOneWidget);
    await _tap(tester, 'pay-record-document-cn-1');
    await _tap(tester, 'pay-record-owes-no');
    await _tap(tester, 'pay-record-save');
    expect(money.paymentReports.single.answers.single.$2.creditNoteNumber, 'A-2');
    expect(find.text('Credit note A-2'), findsOneWidget);
  });

  testWidgets('a form that is closed again answers nothing and saves nothing', (tester) async {
    final money = _money([_record('r-1', 2000, 3)]);
    final payment = (await money.paymentGateway.fetchPaymentReport('ws-1', 'pi-1'))!;
    Object? answer = 'open';
    await _show(
      tester,
      money,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () async =>
              answer = await showSayWhatItWas(context, workspaceId: 'ws-1', payment: payment, record: payment.records.single),
          child: const Text('open'),
        ),
      ),
    );
    await _tap(tester, 'open');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answer, isNull);
    expect(money.paymentReports.single.answers, isEmpty);
  });

  testWidgets('a fee is proposed as a fee, asks nothing about the customer and is still confirmed', (tester) async {
    final money = _money([_record('r-1', 2000, 3, kind: AdjustmentKind.fee)]);
    await _show(tester, money, _page);
    await _tap(tester, 'pay-record-say-r-1');
    expect(find.byKey(const ValueKey('pay-record-owes-yes')), findsNothing);
    expect(money.paymentReports.single.answers, isEmpty);
    await _tap(tester, 'pay-record-save');
    expect(money.paymentReports.single.answers.single.$2.what, AdjustmentWhat.fee);
  });

  testWidgets('a record the provider changed meanwhile is shown as it is now, and what was typed stays', (tester) async {
    final money = _money([_record('r-1', 2000, 3, kind: AdjustmentKind.dispute, state: AdjustmentState.open)]);
    await _show(tester, money, _page);
    await _tap(tester, 'pay-record-say-r-1');
    await _tap(tester, 'pay-record-what-words');
    await tester.enterText(find.byKey(const ValueKey('pay-record-sentence')), 'the class took place');
    await _tap(tester, 'pay-record-owes-yes');
    money.paymentReports.single.turnTo(AdjustmentState.lost);
    await _tap(tester, 'pay-record-save');
    expect(money.paymentReports.single.answers, isEmpty);
    expect(find.text('the class took place'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const ValueKey('pay-record-now'))).data, contains('goes back to the customer'));
    await _tap(tester, 'pay-record-save');
    expect(money.paymentReports.single.answers.single.$2.owes, OwesAgain.yes);
    expect(find.byKey(const ValueKey('pay-record-invoice-r-1')), findsOneWidget);
    expect(tester.widget<SelectableText>(find.byKey(const ValueKey('pay-record-line-r-1'))).data, contains('PAY-2026-0001'));
  });

  testWidgets('a server without the records keeps the card of its reversed payments', (tester) async {
    final money = _money(const [])..paymentGateway.keepsReports = false;
    await _show(tester, money, const RecordedPaymentsScreen());
    expect(find.byKey(const ValueKey('payment-reversal-pi-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('reported-payments-all')), findsNothing);
    await _tap(tester, 'payment-reversal-reviewed-pi-1');
    expect(find.byKey(const ValueKey('payment-reversals')), findsNothing);
  });

  test('the Demo refuses what the server refuses, and a turned record waits again', () async {
    final money = _money([_record('r-1', 2000, 3, state: AdjustmentState.failed), _record('r-2', 900, 4)]);
    final gateway = money.paymentGateway;
    Future<PaymentAdjustment> record(int i) async => (await gateway.fetchPaymentReport('ws-1', 'pi-1'))!.records[i];
    Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));
    const words = AdjustmentStatement(what: AdjustmentWhat.words, sentence: 'a gift', owes: OwesAgain.no);
    await expectLater(gateway.sayWhatItWas(await record(0), words), refused(DkCode.dk409));
    await expectLater(
      gateway.sayWhatItWas(await record(1), const AdjustmentStatement(what: AdjustmentWhat.creditNote, creditNoteId: 'x', owes: OwesAgain.no)),
      refused(DkCode.dk409),
    );
    await gateway.sayWhatItWas(await record(1), words);
    expect((await gateway.fetchWaitingReports('ws-1')).count, 0);
    money.paymentReports[1]..turnTo(AdjustmentState.failed)..turnTo(AdjustmentState.done);
    expect((await gateway.fetchWaitingReports('ws-1')).count, 1);
    expect((await record(1)).answers.single.beforeTurn, isTrue);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('the page, the card and the form fit at $width in German with text at twice the size', (tester) async {
      final money = _money([_record('r-1', 6000, 3), _record('r-2', 10000, 9, kind: AdjustmentKind.dispute, state: AdjustmentState.open)]);
      final size = Size(width, 900);
      await _show(tester, money, const RecordedPaymentsScreen(), size: size, textScale: 2, locale: const Locale('de'));
      expect(tester.takeException(), isNull);
      await _tap(tester, 'waiting-record-say-r-1');
      await _tap(tester, 'pay-record-what-words');
      expect(tester.takeException(), isNull);
      await _show(tester, money, _page, size: size, textScale: 2, locale: const Locale('de'));
      expect(tester.takeException(), isNull);
    });
  }
}
