// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A card payout of 245.00 for invoices of 250.00: the fee the bank kept is ticked beside the invoices, booked with them
// by one press, never twice, and taken back when the invoices are not paid.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_review_sending.dart' show bankAnswerWait;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../support/fee_bank.dart';
import '../support/spread_bank.dart';

void main() {
  /// Three invoices of 250.00 together, of another day than the payout: the person chooses them.
  final three = [
    spreadInvoice('A-1', 16000, 'Ada', day: 2),
    spreadInvoice('B-1', 7500, 'Ben', day: 2),
    spreadInvoice('C-1', 1500, 'Cem', day: 2),
  ];
  const all = ['A-1', 'B-1', 'C-1'];
  const payLabel = 'Pay 3 invoices · book €5.00 as Bank charges';
  final tick = spreadKey('bank-review-fee');

  /// The review with [chosen] of [invoices].
  Future<FeePage> review(
    WidgetTester tester, {
    List<Invoice>? invoices,
    List<String> chosen = all,
    List<ExpenseCategory> categories = const [feeCharges, feeOther],
  }) async {
    final page = FeePage(tester);
    await page.open(invoices ?? three, categories: categories);
    await page.choose(chosen);
    return page;
  }

  /// The words on the button that sends.
  String button(WidgetTester tester) =>
      tester.widget<Text>(find.descendant(of: spreadKey('bank-match-confirm'), matching: find.byType(Text))).data!;

  /// What the review says went wrong.
  String problem(WidgetTester tester) => tester.widget<Text>(spreadKey('bank-review-problem')).data!;

  testWidgets('the difference is offered as a fee, and one press books it and pays the three invoices', (tester) async {
    final page = await review(tester);
    expect(find.text('The bank kept a fee of €5.00'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(tick).value, isFalse, reason: 'the person says it, not the page');
    expect(button(tester), 'Confirm €245.00 for 3 invoices');
    await page.press('bank-review-fee');
    expect(button(tester), payLabel);
    expect(await page.booked(), isEmpty, reason: 'a tick writes nothing');
    await page.press('bank-match-confirm');
    final line = await page.line();
    expect([for (final a in line.allocations) (a.customer, a.amountCents)], [('Ada', 16000), ('Ben', 7500), ('Cem', 1500)]);
    expect((await page.booked(), line.status, await page.toDo()), ('500', BankLineStatus.matched, 0));
    expect(line.booked.entries.single.categoryCode, 'bank_charges');
    expect(find.text('Settles A-1, B-1, C-1, Bank charges €5.00'), findsOneWidget);
  });

  testWidgets('invoices that are not more than the movement offer no fee', (tester) async {
    final page = await review(tester, chosen: ['A-1', 'B-1']);
    expect(tick, findsNothing);
    await page.press('bank-review-add');
    await page.press('bank-match-invoice-id-C-1');
    await page.press('bank-review-fee');
    await page.press('bank-review-remove-id-C-1');
    expect(tick, findsNothing, reason: 'the difference is gone');
    expect(button(tester), 'Confirm €235.00 for 2 invoices');
  });

  testWidgets('a movement given in part counts what is left of it', (tester) async {
    final page = await review(tester, chosen: ['A-1', 'B-1']);
    await page.press('bank-match-confirm');
    await page.openLine();
    await page.press('bank-allocations-match');
    await page.press('bank-match-invoice-id-C-1');
    await page.press('bank-review-fee');
    expect(button(tester), 'Pay 1 invoice · book €5.00 as Bank charges');
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocations.length, await page.toDo()), ('500', 3, 0));
  });

  testWidgets('the payment of one customer with credit left takes the fee for a further invoice', (tester) async {
    final page = await review(
      tester,
      invoices: [spreadInvoice('A-1', 16000, 'Ada', day: 2), spreadInvoice('A-2', 9000, 'Ada', day: 2)],
      chosen: ['A-1'],
    );
    await page.press('bank-match-confirm');
    await page.openLine();
    await page.press('bank-allocations-match');
    await page.press('bank-match-invoice-id-A-2');
    await page.press('bank-review-fee');
    page.fees.refuseInvoices = Exception('no way');
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocations.length), ('500', 1));
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocatedCents, await page.toDo()), ('500', 25000, 0));
  });

  testWidgets('an amount typed lower makes the fee less, and without the tick the invoices share what arrived', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    await tester.enterText(spreadKey('bank-review-amount-id-C-1'), '12.00');
    await tester.pumpAndSettle();
    expect(find.text('The bank kept a fee of €2.00'), findsOneWidget);
    expect(button(tester), 'Pay 3 invoices · book €2.00 as Bank charges');
    await page.press('bank-review-fee');
    expect(button(tester), 'Confirm €245.00 for 3 invoices');
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocatedCents), ('', 24500));
  });

  testWidgets('the fee went through and the invoices did not: the page says so and pays them alone', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    page.fees.refuseInvoices = Exception('no way');
    await page.press('bank-match-confirm');
    expect(problem(tester), startsWith('The fee is booked. The invoices are not paid yet.'));
    expect(await page.booked(), '500');
    expect(find.text('Bank charges · €5.00'), findsOneWidget);
    expect(tick, findsNothing);
    expect(button(tester), 'Confirm €250.00 for 3 invoices');
    await page.press('bank-match-confirm');
    expect((await page.booked(), page.fees.feeRequests.length, (await page.line()).allocatedCents), ('500', 1, 25000));
    expect(page.fees.invoiceRequests.toSet(), hasLength(1), reason: 'the same payment is sent under its own id');
  });

  testWidgets('an answer that got lost books nothing twice, neither the fee nor the invoices', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    page.fees
      ..loseFee = true
      ..loseInvoices = true;
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocations.length), ('500', 0));
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocatedCents), ('500', 25000));
    if (spreadKey('bank-match-confirm').evaluate().isNotEmpty) await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocatedCents), ('500', 25000));
    expect(page.fees.feeRequests, hasLength(1));
    expect(spreadKey('bank-review'), findsNothing);
  });

  for (final late in [false, true]) {
    testWidgets(
      'no answer while the fee is booked: checked, it stands, and the invoices are paid by a press of their own'
      '${late ? ', also when the answer comes late' : ''}',
      (tester) async {
        final page = await review(tester);
        await page.press('bank-review-fee');
        final answer = Completer<void>();
        page.fees.holdFee = answer;
        await tester.tap(spreadKey('bank-match-confirm'));
        await tester.pump(bankAnswerWait - const Duration(seconds: 1));
        expect(spreadKey('bank-review-silent'), findsNothing);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('No answer yet.'), findsOneWidget);
        expect(button(tester), 'Check again');
        await page.press('bank-match-confirm');
        expect(problem(tester), startsWith('The fee is booked. The invoices are not paid yet.'));
        if (late) {
          answer.complete();
          await tester.pumpAndSettle();
          expect(problem(tester), startsWith('The fee is booked. The invoices are not paid yet.'));
        }
        expect((await page.booked(), page.fees.invoiceRequests.length), ('500', 0));
        expect(button(tester), 'Confirm €250.00 for 3 invoices');
        await page.press('bank-match-confirm');
        if (!late) answer.complete();
        await tester.pumpAndSettle();
        expect((await page.booked(), (await page.line()).allocatedCents), ('500', 25000));
        expect((page.fees.feeRequests.length, page.fees.invoiceRequests.length), (1, 1));
        expect(spreadKey('bank-review'), findsNothing);
      },
    );
  }

  testWidgets('the fee is booked and the movement cannot be read after it: nothing is paid before the fee was seen, then once', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    page.fees.failReadAfterFee = true;
    await tester.tap(spreadKey('bank-match-confirm'));
    // The page reads again by itself for a while before it says anything.
    await tester.pump(bankAnswerWait);
    await tester.pump();
    expect(find.text('No answer yet.'), findsOneWidget);
    expect(button(tester), 'Check again');
    expect(page.fees.invoiceRequests, isEmpty, reason: 'nothing is paid on a fee nobody saw');
    page.fees.failReadAfterFee = false;
    await page.press('bank-match-confirm');
    expect(spreadKey('bank-review'), findsNothing, reason: 'read at last, the press goes on to the invoices');
    expect((await page.booked(), (await page.line()).allocatedCents), ('500', 25000));
    expect((page.fees.feeRequests.length, page.fees.invoiceRequests.length), (1, 1));
  });

  testWidgets('the answer of taking the fee back gets lost: it is gone after a check, and booked once when wanted again', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    page.fees.refuseInvoices = Exception('no way');
    await page.press('bank-match-confirm');
    page.fees.loseTakingBack = true;
    await page.press('bank-review-fee-back');
    expect(await page.booked(), isEmpty);
    expect(spreadKey('bank-review-problem'), findsNothing, reason: 'it is done, only the answer was lost');
    expect(find.text('Bank charges · €5.00'), findsNothing);
    expect(tester.widget<CheckboxListTile>(tick).value, isFalse);
    expect(button(tester), 'Confirm €245.00 for 3 invoices');
    expect(page.fees.takingBackRequests, hasLength(1));
    await page.press('bank-review-fee');
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocatedCents), ('500', 25000));
    expect(page.fees.feeRequests.toSet(), hasLength(2), reason: 'one fee, and the one booked anew');
  });

  testWidgets('a lost fee is found before the invoices are paid without the tick', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    page.fees.loseFee = true;
    await page.press('bank-match-confirm');
    if (tick.evaluate().isNotEmpty) await page.press('bank-review-fee');
    await page.press('bank-match-confirm');
    expect(problem(tester), startsWith('The fee is booked. The invoices are not paid yet.'));
    expect((await page.booked(), (await page.line()).allocations.length), ('500', 0));
    await page.press('bank-review-fee-back');
    expect(await page.booked(), isEmpty);
  });

  testWidgets('a movement somebody changed meanwhile books no fee and is reviewed again', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    final id = (await page.line()).id;
    await page.bank.allocateLine(
      id, parts: [(invoiceId: 'id-C-1', amountCents: 1500, dueCents: 1500)], note: '', requestId: 'other');
    await page.press('bank-match-confirm');
    expect(problem(tester), 'The movement has changed meanwhile. Review it again as it is now.');
    expect((await page.booked(), page.fees.feeRequests.length), ('', 0));
    expect(button(tester), 'Review again');
    await page.press('bank-match-confirm');
    expect(spreadKey('bank-review-part-id-C-1'), findsNothing, reason: 'it is paid');
  });

  testWidgets('invoices refused for good: the fee is taken back from the same page, and can be booked anew', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    page.fees.refuseInvoices = const PostgrestException(message: 'no', code: DkCode.dkb02);
    await page.press('bank-match-confirm');
    await page.press('bank-review-fee-back');
    expect(await page.booked(), isEmpty);
    expect(spreadKey('bank-review-problem'), findsNothing);
    expect(tester.widget<CheckboxListTile>(tick).value, isFalse);
    expect(button(tester), 'Confirm €245.00 for 3 invoices');
    await page.press('bank-review-fee');
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocatedCents), ('500', 25000));
    expect(page.fees.feeRequests.toSet(), hasLength(2), reason: 'a fee booked anew is another request');
  });

  testWidgets('whoever left half way finds the fee and its way back when the movement opens again', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    page.fees.refuseInvoices = Exception('no way');
    await page.press('bank-match-confirm');
    await page.press('bank-match-cancel');
    // What the movement carries is seen first; what is left of it goes on to the invoices.
    await page.openLine();
    await page.press('bank-entries-go-on');
    for (final (i, number) in all.indexed) {
      if (i > 0) await page.press('bank-review-add');
      await page.press('bank-match-invoice-id-$number');
    }
    expect(find.text('Bank charges · €5.00'), findsOneWidget);
    expect(tick, findsNothing, reason: 'the invoices are exactly the movement and its fee');
    await page.press('bank-review-fee-back');
    expect((await page.booked(), await page.toDo()), ('', 1));
  });

  testWidgets('a fee a second person must approve is said before anything is paid, and the invoices still are in part', (tester) async {
    final page = await review(tester);
    await page.press('bank-review-fee');
    page.fees.refuseFee = const PostgrestException(message: 'second', code: DkCode.dkx11);
    await page.press('bank-match-confirm');
    expect(problem(tester), startsWith('A second person must approve a fee of this amount. Nothing was booked or paid.'));
    expect((page.fees.invoiceRequests.length, await page.booked()), (0, ''));
    expect(tester.widget<CheckboxListTile>(tick).value, isFalse);
    expect(button(tester), 'Confirm €245.00 for 3 invoices');
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocatedCents), ('', 24500));
  });

  testWidgets('without the category of bank charges the person chooses one', (tester) async {
    final page = await review(tester, categories: const [feeOther]);
    await page.press('bank-review-fee');
    expect(tester.widget<FilledButton>(spreadKey('bank-match-confirm')).onPressed, isNull);
    await page.press('bank-review-fee-category');
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    await page.press('bank-match-confirm');
    expect((await page.line()).booked.entries.single.categoryCode, 'other');
  });
}
