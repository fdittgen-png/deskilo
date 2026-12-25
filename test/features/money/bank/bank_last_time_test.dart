// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an equal movement ended as last time, offered on the movement and at the top of its ends: booked by one press that
// says the amount and the name, never by itself, and refused in the words of the form.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'bank_entries_page.dart';

void main() {
  late BankEntriesPage page;

  // 1 and 3: tax and a charge of September, decided; 2 and 4: the same of October; 5: another charge, of the same text.
  setUp(() async {
    registerMoneyRefusals();
    page = await BankEntriesPage.of(const [
      (cents: -7000, month: 9, iban: '', text: 'Tax office 09'),
      (cents: -7000, month: 10, iban: '', text: 'Tax office 10'),
      (cents: -1890, month: 9, iban: 'CH1', text: 'Charge 09/2026'),
      (cents: -1890, month: 10, iban: 'CH1', text: 'Account'),
      (cents: -500, month: 10, iban: '', text: 'CHARGE 10/2026'),
    ]);
    await page.bank.setAside((await page.line(1)).id, kind: BankSetAsideKind.tax, note: '', requestId: 'aside');
    await page.book(3);
  });

  /// The key of the offer on movement [position].
  Future<String> offer(int position) async => 'bank-last-time-${(await page.line(position)).id}';

  testWidgets('a charge like the last one is booked by one press on the movement, and never by itself', (tester) async {
    await page.pump(tester);
    expect((await page.line(4)).status, BankLineStatus.open);
    expect(page.money.bankEntries, hasLength(1));
    expect(find.textContaining('As last time (Sep 21, 2026): Bank charges'), findsNWidgets(2));
    await page.press(tester, await offer(4));
    final booked = (await page.line(4)).booked.entries.single;
    expect((booked.kind, booked.amountCents, booked.categoryId, booked.vatPercent), (BankEntryKind.cost, 1890, 'c1', null));
    expect((await page.line(5)).booked.entries, isEmpty);
    expect(find.byKey(const ValueKey('bank-ends')), findsNothing);
    expect(find.text('Booked as Bank charges'), findsOneWidget, reason: 'the page says it once');
  });

  testWidgets('what was just booked is offered at once on the next movement like it', (tester) async {
    // 2 is like the decided 1 by its words, 3 is like 2 by its account alone
    page = await BankEntriesPage.of(const [
      (cents: -1890, month: 8, iban: '', text: 'Charge 08/2026'),
      (cents: -1890, month: 9, iban: 'CH1', text: 'Charge 09/2026'),
      (cents: -1890, month: 10, iban: 'CH1', text: 'Account'),
    ]);
    await page.book(1);
    await page.pump(tester);
    expect(find.byKey(ValueKey(await offer(3))), findsNothing);
    await page.press(tester, await offer(2));
    expect(find.byKey(ValueKey(await offer(3))), findsOneWidget, reason: 'the offers are read again with the list');
  });

  testWidgets('the button names the amount and what it is', (tester) async {
    await page.pump(tester);
    expect(find.text('Book €18.90 as Bank charges'), findsOneWidget);
    expect(find.text('Book €5.00 as Bank charges'), findsOneWidget);
    expect(find.text('Set aside €70.00 as Tax'), findsOneWidget);
  });

  testWidgets('at the top of the ends the same press takes the note along', (tester) async {
    await page.pump(tester);
    await page.open(tester, 4);
    await page.press(tester, 'bank-not-invoice');
    await tester.enterText(find.byKey(const ValueKey('bank-ends-note')), 'October');
    await page.press(tester, 'bank-ends-last-time');
    final booked = (await page.line(4)).booked.entries.single;
    expect((booked.amountCents, booked.note), (1890, 'October'));
  });

  testWidgets('a movement set aside last time is set aside the same way', (tester) async {
    await page.pump(tester);
    await page.press(tester, await offer(2));
    expect((await page.line(2)).setAside?.kind, BankSetAsideKind.tax);
    expect(page.money.bankEntries, hasLength(1));
  });

  testWidgets('a cost a second person must approve goes on to a bill, as on the form', (tester) async {
    page.bank.requireCostAlone = (cents) async => throw const PostgrestException(message: 'second', code: DkCode.dkx11);
    await page.pump(tester);
    await page.press(tester, await offer(4));
    expect(find.byKey(const ValueKey('bank-ends-second-person')), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-ends-record-bill')), findsOneWidget);
    expect((await page.line(4)).booked.entries, isEmpty);
  });

  testWidgets('a closed period is said on the form, and the next try books once', (tester) async {
    page.bank.booksClosedThrough = DateTime.utc(2026, 10, 31);
    await page.pump(tester);
    await page.press(tester, await offer(4));
    expect(find.textContaining('closed period'), findsOneWidget);
    page.bank.booksClosedThrough = null;
    await page.press(tester, 'bank-ends-book');
    expect((await page.line(4)).booked.entries.single.categoryId, 'c1');
  });

  testWidgets('a category retired since is named and not offered', (tester) async {
    page.categories = [bankCharges.copyWith(retired: true), bankRent];
    await page.pump(tester);
    expect(find.byKey(ValueKey(await offer(4))), findsNothing);
    expect(find.textContaining('no longer in use'), findsNWidgets(2));
    await page.open(tester, 4);
    await page.press(tester, 'bank-not-invoice');
    expect(find.byKey(const ValueKey('bank-ends-last-time')), findsNothing);
    expect(find.textContaining('no longer in use'), findsWidgets);
  });

  testWidgets('the statement is asked once for all its movements', (tester) async {
    var reads = 0;
    page.bank.entryCategories = () async {
      reads++;
      return page.categories;
    };
    await page.pump(tester);
    expect(reads, 1);
  });

  testWidgets('the offer stands on a phone with text twice as large', (tester) async {
    await page.pump(tester, size: const Size(390, 844), scale: 2);
    final key = ValueKey(await offer(4));
    await tester.scrollUntilVisible(find.byKey(key), 60, scrollable: find.byType(Scrollable).last);
    expect(tester.getSize(find.byKey(key)).height, greaterThanOrEqualTo(48));
    await page.open(tester, 4);
    await page.press(tester, 'bank-not-invoice');
    expect(tester.getSize(find.byKey(const ValueKey('bank-ends-last-time'))).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });
}
