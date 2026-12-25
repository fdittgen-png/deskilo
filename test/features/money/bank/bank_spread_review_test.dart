// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One movement of the bank given to several customers on its page: proposed and confirmed once, put together invoice by
// invoice, left in the list with what is free, undone for one customer, and refused where it is one customer's payment.
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/spread_bank.dart';

void main() {
  final three = [spreadInvoice('A-1', 16000, 'Ada'), spreadInvoice('B-1', 7500, 'Ben'), spreadInvoice('C-1', 1000, 'Cem')];
  final earlier = [
    spreadInvoice('A-1', 16000, 'Ada', day: 2),
    spreadInvoice('B-1', 7500, 'Ben', day: 2),
    spreadInvoice('C-1', 1000, 'Cem', day: 2),
  ];
  const free = '€10.00 stays free on this movement. It can pay an invoice of any customer later.';

  /// The name of every customer on a part of the review.
  Finder part(String number, String name) =>
      find.descendant(of: spreadKey('bank-review-part-id-$number'), matching: find.text('$name · $number'));

  testWidgets('three invoices of three customers are proposed by name and confirmed once', (tester) async {
    final page = SpreadBank(tester);
    await page.open(three);
    await page.openLine();
    expect(find.descendant(of: spreadKey('bank-review-set'), matching: find.text('3 invoices, together exactly €245.00')), findsOneWidget);
    for (final (number, name) in [('A-1', 'Ada'), ('B-1', 'Ben'), ('C-1', 'Cem')]) {
      expect(part(number, name), findsOneWidget);
    }
    expect(spreadKey('bank-review-change-customer'), findsNothing, reason: 'three customers are meant');
    expect(await page.toDo(), 1, reason: 'a proposal writes nothing');
    await page.press('bank-match-confirm');
    expect([for (final a in (await page.line()).allocations) (a.customer, a.amountCents)], [('Ada', 16000), ('Ben', 7500), ('Cem', 1000)]);
    expect(await page.toDo(), 0);
  });

  testWidgets('at the desk the proposal names the three customers', (tester) async {
    final page = SpreadBank(tester);
    await page.open(three, panes: true, size: const Size(1440, 900));
    expect(find.descendant(of: spreadKey('bank-candidate-set'), matching: find.text('Ada · A-1, Ben · B-1, Cem · C-1')), findsOneWidget);
    await page.press('bank-candidate-set');
    expect(part('C-1', 'Cem'), findsOneWidget);
  });

  testWidgets('invoices of any customer are added one by one, found by amount and by name; the rest stays free', (tester) async {
    final page = SpreadBank(tester);
    await page.open(earlier);
    await page.openLine();
    expect(spreadKey('bank-review'), findsNothing, reason: 'nothing of the day adds up');
    await page.press('bank-match-invoice-id-A-1');
    expect(spreadKey('bank-review-change-customer'), findsOneWidget);
    expect(find.text('€85.00 stays as credit of the customer'), findsOneWidget, reason: 'one customer, as before');
    await page.press('bank-review-add');
    await tester.enterText(spreadKey('bank-invoice-search'), '75.00');
    await tester.pumpAndSettle();
    expect(spreadKey('bank-match-invoice-id-C-1'), findsNothing);
    await page.press('bank-match-invoice-id-B-1');
    expect(spreadKey('bank-review-set'), findsNothing, reason: 'not all of it is given');
    expect(find.text(free), findsOneWidget);
    expect(spreadKey('bank-review-rest'), findsNothing, reason: 'the rest is the credit of no customer');
    expect(spreadKey('bank-review-change-customer'), findsNothing);
    await page.press('bank-match-confirm');
    expect(find.text('Settles A-1, B-1, €10.00 still free'), findsOneWidget);
    expect(find.textContaining('2 invoices · €235.00 allocated · €10.00 free'), findsOneWidget, reason: 'the list says it');
    expect(((await page.line()).leftOnLineCents, await page.toDo()), (1000, 1));

    // the movement opens with what is paid, and takes the third customer
    await page.openLine();
    expect(find.text('Ada · A-1 · €160.00'), findsOneWidget);
    expect(find.text('Ben · B-1 · €75.00'), findsOneWidget);
    expect(find.text(free), findsOneWidget);
    expect(find.descendant(of: spreadKey('bank-allocations-match'), matching: find.text('Add another invoice')), findsOneWidget);
    await page.press('bank-allocations-match');
    await page.press('bank-match-invoice-id-C-1');
    expect(find.descendant(of: spreadKey('bank-review-paid'), matching: find.text('Ben · B-1 · €75.00')), findsOneWidget);
    await page.press('bank-match-confirm');
    expect((await page.line()).allocations.map((a) => a.customer), ['Ada', 'Ben', 'Cem']);
    expect(await page.toDo(), 0);
  });

  testWidgets('one part undone names its customer, and its money is free on the movement', (tester) async {
    final page = SpreadBank(tester);
    await page.open(three);
    await page.openLine();
    await page.press('bank-match-confirm');
    await page.openLine();
    await page.press('bank-allocation-undo-id-C-1');
    expect(find.text('Undo €10.00 on Cem · C-1?'), findsOneWidget);
    expect(find.textContaining('free for any customer'), findsOneWidget);
    await tester.enterText(spreadKey('bank-undo-reason'), 'not theirs');
    await tester.pumpAndSettle();
    await page.press('bank-undo-confirm');
    expect((await page.line()).allocations.map((a) => a.customer), ['Ada', 'Ben']);
    expect(find.textContaining('€10.00 free'), findsOneWidget);
    expect(await page.toDo(), 1);
  });

  testWidgets('a movement recorded for one customer refuses another, and leads to its undo', (tester) async {
    final page = SpreadBank(tester);
    await page.open(earlier);
    await page.openLine();
    await page.press('bank-match-invoice-id-A-1');
    await page.press('bank-match-confirm');
    await page.openLine();
    await page.press('bank-allocations-match');
    await page.press('bank-match-invoice-id-B-1');
    expect(find.text('This payment is recorded for Ada. Take it back first.'), findsOneWidget);
    expect(tester.widget<FilledButton>(spreadKey('bank-match-confirm')).onPressed, isNull);
    await page.press('bank-review-take-back');
    expect(spreadKey('bank-allocation-undo-id-A-1'), findsOneWidget, reason: 'the undo the page has for it');
    expect((await page.line()).allocations.single.customer, 'Ada', reason: 'nothing is taken back by itself');
  });

  testWidgets('a payment recorded with no invoice is taken back from the refusal', (tester) async {
    final page = SpreadBank(tester);
    await page.open(earlier, before: (bank, id) => bank.takeAsPayment(id, memberId: 'm-Ada', requestId: 'r1'));
    await page.openLine();
    await page.press('bank-recorded-match');
    await page.press('bank-match-invoice-id-B-1');
    expect(find.textContaining('Take it back first.'), findsOneWidget);
    await page.press('bank-review-take-back');
    expect(find.text('Take back this payment?'), findsOneWidget);
    await tester.enterText(spreadKey('bank-undo-reason'), 'three customers');
    await tester.pumpAndSettle();
    await page.press('bank-undo-confirm');
    expect((await page.line()).status, BankLineStatus.open);
    expect(await page.toDo(), 1);
  });
}
