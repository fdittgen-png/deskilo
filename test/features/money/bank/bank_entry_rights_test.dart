// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who may do what with the entries of a movement: a reader sees what was booked and nothing to press, and who bills
// customers but pays nobody has nothing to press on money out.
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bank_entries_page.dart';

void main() {
  late BankEntriesPage page;

  // 1 and 2: a charge booked in September, and the same of October; 3: interest, booked; 4: a payout of the cards with a
  // fee that paid two invoices; 5: another with a fee and an income.
  setUp(() async {
    page = await BankEntriesPage.of(const [
      (cents: -1890, month: 9, iban: '', text: 'Charge 09'),
      (cents: -1890, month: 10, iban: '', text: 'Charge 10'),
      (cents: 320, month: 10, iban: '', text: 'Interest'),
      (cents: 24500, month: 10, iban: '', text: 'Cards'),
      (cents: 1000, month: 10, iban: '', text: 'Refund'),
    ]);
    for (final (id, cents) in [('A1', 16000), ('B1', 9000)]) {
      page.addInvoice(id, cents);
    }
    await page.book(1);
    await page.book(3);
    await page.book(4, fee: 500);
    await page.bank.allocateLine(
      (await page.line(4)).id,
      parts: [(invoiceId: 'A1', amountCents: 16000, dueCents: 16000), (invoiceId: 'B1', amountCents: 9000, dueCents: 9000)],
      note: '',
      requestId: 'pay',
    );
    await page.book(5, fee: 100);
    await page.book(5);
  });

  /// The row of movement [position].
  Future<Finder> tile(int position) async => find.byKey(ValueKey('bank-line-tile-${(await page.line(position)).id}'));

  /// What stands on the row of movement [position].
  Future<Finder> said(int position, String words) async =>
      find.descendant(of: await tile(position), matching: find.textContaining(words));

  testWidgets('who may only read sees every entry and has nothing to press', (tester) async {
    await page.pump(tester, canMatch: false, canReconcile: false, canRecordBill: false);
    expect(await said(1, 'Booked as Bank charges'), findsOneWidget);
    expect(await said(3, 'Booked as Interest or other income'), findsOneWidget);
    expect(await said(4, 'Bank charges €5.00'), findsOneWidget, reason: 'the fee beside the invoices it paid');
    expect(await said(5, 'Booked as Bank charges, Interest or other income'), findsOneWidget);
    for (var position = 1; position <= 5; position++) {
      expect(tester.widget<ListTile>(await tile(position)).onTap, isNull, reason: 'movement $position');
    }
    expect(find.textContaining('As last time'), findsNothing);
    expect(find.descendant(of: find.byType(ListView), matching: find.byType(OutlinedButton)), findsNothing);
    await tester.tap(await tile(1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bank-entries')), findsNothing);
  });

  testWidgets('who may bill but not pay has nothing to press on money out, and undoes an income', (tester) async {
    await page.pump(tester, canReconcile: false);
    for (final position in [1, 2]) {
      expect(tester.widget<ListTile>(await tile(position)).onTap, isNull, reason: 'movement $position');
    }
    expect(find.textContaining('As last time'), findsNothing);
    await page.open(tester, 3);
    expect(find.byKey(ValueKey('bank-entry-undo-${(await page.line(3)).booked.entries.single.id}')), findsOneWidget);
  });

  testWidgets('who may pay but not bill undoes a cost, and has nothing to press on money in', (tester) async {
    await page.pump(tester, canMatch: false);
    for (final position in [3, 4, 5]) {
      expect(tester.widget<ListTile>(await tile(position)).onTap, isNull, reason: 'movement $position');
    }
    expect(find.byKey(ValueKey('bank-last-time-${(await page.line(2)).id}')), findsOneWidget);
    await page.open(tester, 1);
    expect(find.byKey(ValueKey('bank-entry-undo-${(await page.line(1)).booked.entries.single.id}')), findsOneWidget);
    expect((await page.line(1)).status, BankLineStatus.reconciled);
  });
}
