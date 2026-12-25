// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was booked from a movement without a bill, undone from the movement's breakdown (showBankLineEntries) on a page of
// its own (showBankEntryUndo): with a reason, each entry its own, and with the words of what stands against it.
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bank_entries_page.dart';

void main() {
  late BankEntriesPage page;

  // 1: a charge of the bank, 2: interest received, 3: a payout of the cards.
  setUp(() async {
    registerMoneyRefusals();
    page = await BankEntriesPage.of(const [
      (cents: -1890, month: 10, iban: '', text: 'Account charge'),
      (cents: 320, month: 10, iban: '', text: 'Interest'),
      (cents: 24500, month: 10, iban: '', text: 'Cards'),
    ]);
  });

  /// The key of the undo of entry [index] of movement [position].
  Future<String> undoKey(int position, [int index = 0]) async =>
      'bank-entry-undo-${(await page.line(position)).booked.entries[index].id}';

  /// Opens the undo of entry [index] of movement [position] and says [reason].
  Future<void> undo(WidgetTester tester, int position, {int index = 0, String reason = 'wrong'}) async {
    await page.open(tester, position);
    await page.press(tester, await undoKey(position, index));
    await tester.enterText(find.byKey(const ValueKey('bank-entry-undo-reason')), reason);
    await page.press(tester, 'bank-entry-undo-confirm');
  }

  testWidgets('a booked charge opens its breakdown, and is to do again once it was undone with a reason', (tester) async {
    await page.book(1, note: 'October');
    await page.pump(tester);
    await page.open(tester, 1);
    expect(find.byKey(const ValueKey('bank-entries')), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-undo-reason')), findsNothing);
    expect(find.textContaining('October'), findsOneWidget);
    await page.press(tester, await undoKey(1));
    expect(find.text('Undo €18.90 as Bank charges?'), findsOneWidget);
    await page.press(tester, 'bank-entry-undo-confirm');
    expect((await page.line(1)).booked.entries, hasLength(1), reason: 'no reason was given');
    await tester.enterText(find.byKey(const ValueKey('bank-entry-undo-reason')), 'it was the rent');
    await page.press(tester, 'bank-entry-undo-confirm');
    expect((await page.line(1)).status, BankLineStatus.open);
    expect((await page.line(1)).booked.entries, isEmpty);
    expect(page.money.bankEntries, hasLength(2));
    expect(find.byKey(const ValueKey('bank-entries')), findsNothing);
    expect(find.textContaining('Money out, to reconcile'), findsOneWidget);
  });

  testWidgets('the breakdown says the rate a charge was booked with, and its tax', (tester) async {
    page.bank.entryRates = () async => [(id: 'v81', percent: 8.1, deductiblePct: 100.0)];
    await page.bank.bookLine((await page.line(1)).id, note: '', requestId: 'rate', categoryId: 'c1', vatRateId: 'v81');
    await page.pump(tester);
    await page.open(tester, 1);
    expect(find.textContaining('VAT 8.1%: €1.42'), findsOneWidget);
  });

  testWidgets('interest is undone from its breakdown too', (tester) async {
    await page.book(2);
    await page.pump(tester);
    await undo(tester, 2);
    expect((await page.line(2)).status, BankLineStatus.open);
  });

  testWidgets('of a fee and an income each is undone alone, the fee only once nothing needs it', (tester) async {
    await page.book(3, fee: 500);
    await page.book(3);
    await page.pump(tester);
    await undo(tester, 3);
    expect(find.textContaining('need this fee'), findsOneWidget);
    expect(find.text('wrong'), findsOneWidget, reason: 'what was typed stays');
    expect((await page.line(3)).booked.entries, hasLength(2));
    await page.press(tester, 'bank-entry-undo-cancel');
    await undo(tester, 3, index: 1);
    expect((await page.line(3)).booked.entries.single.kind, BankEntryKind.fee);
    await undo(tester, 3);
    expect((await page.line(3)).booked.entries, isEmpty);
    expect((await page.line(3)).status, BankLineStatus.open);
  });

  testWidgets('beside the invoices a movement paid stands its fee, which they need', (tester) async {
    page
      ..addInvoice('A1', 16000)
      ..addInvoice('B1', 9000);
    await page.book(3, fee: 500);
    final line = await page.line(3);
    await page.bank.allocateLine(
      line.id,
      parts: [(invoiceId: 'A1', amountCents: 16000, dueCents: 16000), (invoiceId: 'B1', amountCents: 9000, dueCents: 9000)],
      note: '',
      requestId: 'pay',
    );
    await page.pump(tester);
    await page.open(tester, 3);
    expect(find.byKey(const ValueKey('bank-allocations')), findsOneWidget);
    expect(find.textContaining('Bank charges · €5.00'), findsOneWidget);
    await page.press(tester, await undoKey(3));
    await tester.enterText(find.byKey(const ValueKey('bank-entry-undo-reason')), 'wrong');
    await page.press(tester, 'bank-entry-undo-confirm');
    expect(find.textContaining('need this fee'), findsOneWidget);
    expect((await page.line(3)).booked.entries, hasLength(1));
  });

  testWidgets('a fee no invoice needs is undone by its own press, and the invoice beside it stays paid', (tester) async {
    page.addInvoice('A1', 16000);
    await page.book(3, fee: 500, note: 'As the provider says');
    await page.bank.allocateLine(
      (await page.line(3)).id,
      parts: [(invoiceId: 'A1', amountCents: 16000, dueCents: 16000)],
      note: '',
      requestId: 'pay',
    );
    await page.pump(tester);
    await page.open(tester, 3);
    expect(find.byKey(const ValueKey('bank-allocation-undo-A1')), findsOneWidget);
    expect(find.text('Bank charges · €5.00'), findsOneWidget);
    expect(find.textContaining('As the provider says'), findsOneWidget);
    await page.press(tester, await undoKey(3));
    await tester.enterText(find.byKey(const ValueKey('bank-entry-undo-reason')), 'wrong');
    await page.press(tester, 'bank-entry-undo-confirm');
    final line = await page.line(3);
    expect((line.booked.entries.length, line.allocatedCents), (0, 16000));
  });

  testWidgets('a charge of a closed month says so, and is undone once the month is open again', (tester) async {
    await page.book(1);
    page.bank.booksClosedThrough = DateTime.utc(2026, 10, 31);
    await page.pump(tester);
    await undo(tester, 1);
    expect(find.textContaining('closed period'), findsOneWidget);
    page.bank.booksClosedThrough = null;
    await page.press(tester, 'bank-entry-undo-confirm');
    expect((await page.line(1)).booked.entries, isEmpty);
  });

  testWidgets('what the fee adds to the movement goes on to an invoice from the breakdown', (tester) async {
    page.addInvoice('A1', 25000);
    await page.book(3, fee: 500);
    await page.pump(tester);
    await page.open(tester, 3);
    expect(find.byKey(const ValueKey('bank-entries')), findsOneWidget);
    await page.press(tester, 'bank-entries-go-on');
    expect(find.byKey(const ValueKey('bank-entries')), findsNothing);
    expect(find.byKey(const ValueKey('bank-match-cancel')), findsOneWidget);
  });

  testWidgets('the breakdown and the undo stand on a phone with text twice as large', (tester) async {
    await page.book(3, fee: 500, note: 'The cards of the week of the fair, as the provider says');
    await page.book(3);
    await page.pump(tester, size: const Size(390, 844), scale: 2);
    await page.open(tester, 3);
    final key = await undoKey(3);
    expect(tester.getSize(find.byKey(ValueKey(key))).height, greaterThanOrEqualTo(48));
    await page.press(tester, key);
    await tester.ensureVisible(find.byKey(const ValueKey('bank-entry-undo-reason')));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byKey(const ValueKey('bank-entry-undo-confirm'))).height, greaterThanOrEqualTo(48));
  });
}
