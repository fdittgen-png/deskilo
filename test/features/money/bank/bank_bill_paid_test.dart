// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "The bill is right and paid": one press sends the bill for approval, approves it and matches the movement, and says
// where the bill stands when a step does not go through.
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../purchase_bill_form_kit.dart';
import '../support/paid_bill_bank.dart';

/// From the movement to the button at the end of the bill's form: one field typed, the date taken over.
Future<void> _fill(WidgetTester tester, PaidBillBusiness business) async {
  await business.openLine(tester);
  await tapBill(tester, 'bank-out-record-bill');
  await typeBill(tester, 'purchase-reference', 'AN-7');
  await tapBill(tester, 'purchase-bill-same-date');
}

void main() {
  testWidgets('a business of one: a number typed and four presses, and the bill is approved and matched', (tester) async {
    final business = PaidBillBusiness();
    await business.open(tester);
    await _fill(tester, business);
    expect(find.text('The bill is right and paid · €793.43'), findsOneWidget);
    await tapBill(tester, 'purchase-right-and-paid');
    expect(business.purchases.documents.single.summary.state, PurchaseState.approved);
    expect((await business.line()).status, BankLineStatus.reconciled);
    expect(find.byKey(const ValueKey('bank-out-review')), findsNothing);
    expect(find.textContaining('AN-7'), findsWidgets);
  });

  testWidgets('without its date the bill is not saved, and the field asks for it', (tester) async {
    final business = PaidBillBusiness();
    await business.open(tester);
    await business.openLine(tester);
    await tapBill(tester, 'bank-out-record-bill');
    await tapBill(tester, 'purchase-right-and-paid');
    expect(business.purchases.documents, isEmpty);
    expect(billField('purchase-invoice-date'), findsOneWidget);
  });

  testWidgets('the approval went through and the match did not: the page says so and offers the match alone', (tester) async {
    final business = PaidBillBusiness()..bank.refuseMatch = true;
    await business.open(tester);
    await _fill(tester, business);
    await tapBill(tester, 'purchase-right-and-paid');
    expect(find.textContaining('The bill is approved. The movement is not matched to it yet.'), findsOneWidget);
    expect((await business.line()).status, BankLineStatus.open);
    expect(find.text('Match the movement · €793.43'), findsOneWidget);
    await tapBill(tester, 'bank-bill-paid');
    expect((await business.line()).status, BankLineStatus.reconciled);
    expect(business.purchases.approvals, 1);
  });

  testWidgets('after a lost answer the same press goes on and approves nothing twice', (tester) async {
    final business = PaidBillBusiness()..purchases.loseApproval = true;
    await business.open(tester);
    await _fill(tester, business);
    await tapBill(tester, 'purchase-right-and-paid');
    expect((await business.line()).status, BankLineStatus.open);
    await tapBill(tester, 'bank-bill-paid');
    expect((await business.line()).status, BankLineStatus.reconciled);
    expect(business.purchases.approvals, 1);
  });

  testWidgets('where Marc approves, the bill is sent to him and the movement stays open', (tester) async {
    final business = PaidBillBusiness(others: ['Marc']);
    await business.open(tester);
    await _fill(tester, business);
    await tapBill(tester, 'purchase-right-and-paid');
    expect(find.text('Waiting for: Marc to approve the bill'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-bill-paid')), findsNothing);
    expect(business.purchases.documents.single.summary.state, PurchaseState.pending);
    // opened again, the movement still says it
    await tapBill(tester, 'bank-out-cancel');
    await business.openLine(tester);
    expect(find.text('Waiting for: Marc to approve the bill'), findsOneWidget);
    expect((await business.line()).status, BankLineStatus.open);
  });

  testWidgets('who may not approve is not offered the press', (tester) async {
    final business = PaidBillBusiness();
    await business.open(tester, approves: false);
    await _fill(tester, business);
    expect(find.byKey(const ValueKey('purchase-right-and-paid')), findsNothing);
    expect(billField('purchase-save'), findsOneWidget);
  });

  testWidgets('a bill over 10.00 more says so on the movement, without the press', (tester) async {
    final business = PaidBillBusiness();
    await business.open(tester);
    await _fill(tester, business);
    await typeBill(tester, 'purchase-gross', '803.43');
    expect(find.byKey(const ValueKey('purchase-right-and-paid')), findsNothing);
    await tapBill(tester, 'purchase-save');
    await business.openLine(tester);
    expect(find.text('The bill is €10.00 higher.'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-bill-paid')), findsNothing);
  });

  testWidgets('a bill somebody changed before the press is not sent; the page shows it as it is now and asks again', (tester) async {
    final business = PaidBillBusiness();
    await business.open(tester);
    await _fill(tester, business);
    await tapBill(tester, 'purchase-save');
    await business.openLine(tester);
    business.purchases.changeSupplier();
    await tapBill(tester, 'bank-bill-paid');
    expect(business.purchases.documents.single.summary.state, PurchaseState.draft);
    expect(find.text('The bill was changed meanwhile. Look at it again.'), findsOneWidget);
    expect(find.textContaining('Studio Nord'), findsOneWidget);
    expect((await business.line()).status, BankLineStatus.open);
    // the second press is a decision about the bill as it is now
    await tapBill(tester, 'bank-bill-paid');
    expect((await business.line()).status, BankLineStatus.reconciled);
    expect(business.purchases.approvals, 1);
  });

  testWidgets('from the form: another tax on the bill just saved, with the same total, and nothing is approved', (tester) async {
    final business = PaidBillBusiness()..purchases.changeOnceSaved = true;
    await business.open(tester);
    await _fill(tester, business);
    await tapBill(tester, 'purchase-right-and-paid');
    expect(find.text('The bill was changed meanwhile. Look at it again.'), findsOneWidget);
    expect(business.purchases.documents.single.summary.state, PurchaseState.draft);
    expect((await business.line()).status, BankLineStatus.open);
  });

  testWidgets('from the form: another tax between a first try that failed and the next, and nothing is approved', (tester) async {
    final business = PaidBillBusiness()..purchases.refuseSending = true;
    await business.open(tester);
    await _fill(tester, business);
    await tapBill(tester, 'purchase-right-and-paid');
    expect(find.byKey(const ValueKey('bank-review-problem')), findsOneWidget);
    await business.purchases.changeTax();
    await tapBill(tester, 'bank-bill-paid');
    expect(find.text('The bill was changed meanwhile. Look at it again.'), findsOneWidget);
    expect(business.purchases.documents.single.summary.state, PurchaseState.draft);
    // the next press is about the bill as it is now
    await tapBill(tester, 'bank-bill-paid');
    expect((await business.line()).status, BankLineStatus.reconciled);
    expect(business.purchases.approvals, 1);
  });

  testWidgets('a bill changed between its sending and its approval is not approved', (tester) async {
    final business = PaidBillBusiness()..purchases.changeOnceSent = true;
    await business.open(tester);
    await _fill(tester, business);
    await tapBill(tester, 'purchase-right-and-paid');
    expect(business.purchases.approvals, 0);
    expect(business.purchases.documents.single.summary.state, PurchaseState.pending);
    expect(find.text('The bill was changed meanwhile. Look at it again.'), findsOneWidget);
    expect((await business.line()).status, BankLineStatus.open);
  });

  testWidgets('a bill in the currency of the business does not offer the press for a movement in francs', (tester) async {
    final business = PaidBillBusiness(currency: 'CHF');
    await business.open(tester);
    await _fill(tester, business);
    expect(billField('purchase-save'), findsOneWidget);
    expect(billField('purchase-right-and-paid'), findsNothing);
  });

  for (final (width, scale) in const [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (768.0, 2.0), (1440.0, 1.0), (1440.0, 2.0)]) {
    testWidgets('the press fits $width px with text scale $scale, in the form and on the movement', (tester) async {
      final business = PaidBillBusiness()..bank.refuseMatch = true;
      await business.open(tester, size: Size(width, 1200 * scale), scale: scale);
      await _fill(tester, business);
      expect(tester.getSize(billField('purchase-right-and-paid')).height, greaterThanOrEqualTo(48));
      await tapBill(tester, 'purchase-right-and-paid');
      await tester.ensureVisible(billField('bank-bill-paid'));
      expect(tester.takeException(), isNull);
      final press = tester.getRect(billField('bank-bill-paid'));
      expect(press.height, greaterThanOrEqualTo(48));      expect((press.left >= 0, press.right <= width), (true, true));
    });
  }
}
