// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Card sales of a till that the bank paid: the days that fit exactly proposed,
// a difference explained by the person, too much refused, a day below zero in
// the sum, somebody else faster, a lost answer, the taking back, and an older
// server; on a phone and at a desk.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../support/supplier_refund_bank.dart';
import '../support/till_cards_bank.dart';

void main() {
  Matcher refused(String code, String reason) => throwsA(isA<PostgrestException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.details.toString(), 'details', contains(reason)));

  Future<void> press(WidgetTester tester, String key) async {
    final control = find.byKey(ValueKey(key));
    await tester.ensureVisible(control);
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String key) => tester.widget<FilledButton>(find.byKey(ValueKey(key))).onPressed != null;

  /// The page of the card sales, opened among the ends of the first movement.
  Future<void> openCards(WidgetTester tester, CardsBank bank, double width) async {
    await pumpRefundPage(tester, bank, width: width);
    await tapRefundLine(tester, bank, 1);
    await press(tester, width > 1000 ? 'bank-other-end' : 'bank-not-invoice');
    await press(tester, 'bank-match-as-till-cards');
  }

  const saturday = 'bank-card-day-t1-2026-10-31';
  const sunday = 'bank-card-day-t1-2026-11-01';

  Map<String, Object?> row(Map<String, Object?> more) => {
    'id': 'l1', 'position': 1, 'booking_date': '2026-11-02', 'value_date': '2026-11-02', 'amount_cents': 72563,
    'currency': 'EUR', 'status': 'open', ...more,
  };

  test('the server says which days a movement paid and which it could be; an older one says nothing', () {
    final line = StoredBankLine.fromJson(row({
      'till_cards': [{'match_id': 'm1', 'till_id': null, 'till': '', 'day': '2026-10-30', 'amount_cents': 100}],
      'till_card_candidates': [{'till_id': 't1', 'till': 'Bar', 'day': '2026-11-01', 'left_cents': -500}],
    }))!;
    expect((line.tillMoney.cards.days.single.tillId, line.tillMoney.depositedCents), (null, 100));
    expect(line.tillMoney.cards.candidates.single.toJson(), {'till_id': 't1', 'day': '2026-11-01', 'kind': 'card', 'left_cents': -500});
    final old = StoredBankLine.fromJson(row({}))!;
    expect(old.tillMoney.carries, isFalse);
    expect(old.tillMoney.cards.candidates, isEmpty);
  });

  test('days are proposed only when one choice fits exactly', () {
    TillCardDay day(int d, int cents, [String till = 't1']) => TillCardDay(day: DateTime.utc(2026, 11, d), cents: cents, tillId: till);
    List<int> fit(List<TillCardDay> open, int cents) => [for (final d in BankTillCards(candidates: open).exactly(cents)) d.cents];
    expect(fit([day(1, 420), day(2, 310)], 730), [420, 310]);
    expect(fit([day(1, 420), day(2, 310)], 726), isEmpty);
    expect(fit([day(1, 420), day(2, 420)], 420), isEmpty, reason: 'two choices');
    expect(fit([day(1, 420), day(2, -20)], 400), [420, -20]);
    expect(fit([day(1, 420), day(1, 50, 't2'), day(2, 310)], 730), [420, 310], reason: 'one till alone');
  });

  test('the bank refuses what the server refuses', () async {
    final bank = await cardsBank([72563, 80000]);
    final [paid, more] = [await refundLine(bank, 1), await refundLine(bank, 2)];
    Future<BankLineStatus?> pay(StoredBankLine line, String id, {int? fee, bool rest = false}) =>
        bank.matchTillCards(line.id, days: cardWeekend, feeCents: fee, restOpen: rest, requestId: id);
    await expectLater(pay(paid, 'r1'), refused(DkCode.dkb02, 'difference'));
    await expectLater(pay(more, 'r2'), refused(DkCode.dkb02, 'too_much'));
    expect(await pay(paid, 'r3', fee: 437), BankLineStatus.matched);
    expect(await pay(paid, 'r3', fee: 437), BankLineStatus.matched, reason: 'the same request changes nothing');
    await expectLater(pay(more, 'r4'), refused(DkCode.dkb02, 'changed'));
    final line = await refundLine(bank, 1);
    expect((line.tillMoney.cards.paidCents, line.booked.feeCents, line.leftBesideTillCents), (73000, 437, 0));
    expect((await refundLine(bank, 2)).tillMoney.cards.candidates, isEmpty);
    bank.booksClosedThrough = DateTime(2026, 11, 30);
    await expectLater(bank.unmatchTillCards(paid.id, reason: 'wrong', requestId: 'r5'), refused(DkCode.dkb06, 'till_cards'));
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('at $width a difference is the charge of the bank only once the person says so, and all is taken back', (tester) async {
      final bank = await cardsBank([72563]);
      await openCards(tester, bank, width);
      expect(enabled(tester, 'bank-cards-match'), isFalse, reason: 'nothing is chosen beforehand');
      await press(tester, saturday);
      expect(find.byKey(const ValueKey('bank-cards-over')), findsOneWidget);
      expect(enabled(tester, 'bank-cards-match'), isFalse, reason: 'the movement brought more than Saturday');
      await press(tester, sunday);
      expect(find.byKey(const ValueKey('bank-cards-over')), findsNothing);
      expect(enabled(tester, 'bank-cards-match'), isFalse, reason: 'the difference is not explained');
      await press(tester, 'bank-cards-fee');
      await press(tester, 'bank-cards-match');
      var line = await refundLine(bank, 1);
      expect((line.status, line.tillMoney.cards.days.length, line.booked.feeCents), (BankLineStatus.matched, 2, 437));

      await tapRefundLine(tester, bank, 1);
      expect(find.byKey(const ValueKey('bank-cards-charge')), findsOneWidget);
      await press(tester, 'bank-cards-take-back');
      expect((await refundLine(bank, 1)).status, BankLineStatus.matched, reason: 'a reason is needed');
      await tester.enterText(find.byKey(const ValueKey('bank-cards-reason')), 'the other weekend');
      await press(tester, 'bank-cards-take-back');
      line = await refundLine(bank, 1);
      expect((line.status, line.booked.entries.length, line.tillMoney.cards.candidates.length), (BankLineStatus.open, 0, 2));
    });
  }

  testWidgets('the rest may still come, and stays open on the latest day', (tester) async {
    final bank = await cardsBank([60000]);
    await openCards(tester, bank, 390);
    await press(tester, saturday);
    await press(tester, sunday);
    await press(tester, 'bank-cards-rest');
    await press(tester, 'bank-cards-match');
    final line = await refundLine(bank, 1);
    expect([for (final d in line.tillMoney.cards.days) d.cents], [42000, 18000]);
    expect(line.booked.entries, isEmpty);
  });

  testWidgets('days that fit exactly are proposed at once, a day below zero with them', (tester) async {
    final bank = await cardsBank([72000], days: [
      ...cardWeekend,
      TillCardDay(day: DateTime.utc(2026, 11, 2), cents: -1000, tillId: 't1', till: 'Front counter'),
    ]);
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    expect(find.byKey(const ValueKey('bank-cards-fits')), findsOneWidget);
    expect(find.textContaining('10.00'), findsWidgets, reason: 'the refunds stand with their minus');
    await press(tester, 'bank-cards-match');
    expect([for (final d in (await refundLine(bank, 1)).tillMoney.cards.days) d.cents], [42000, 31000, -1000]);
  });

  testWidgets('at a desk the days that fit stand beside the movement', (tester) async {
    final bank = await cardsBank([73000]);
    await pumpRefundPage(tester, bank, width: 1440);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-cards-suggested');
    await press(tester, 'bank-cards-match');
    expect((await refundLine(bank, 1)).status, BankLineStatus.matched);
  });

  testWidgets('somebody else was faster: nothing is written, the days are read again', (tester) async {
    final bank = await cardsBank([73000, 42000]);
    final other = await refundLine(bank, 2);
    bank.before = () => bank.matchTillCards(other.id, days: [cardWeekend.first], restOpen: false, requestId: 'other');
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-cards-match');
    expect((await refundLine(bank, 1)).status, BankLineStatus.open);
    expect(find.byKey(const ValueKey('bank-review-problem')), findsOneWidget);
    expect(find.byKey(const ValueKey(saturday)), findsNothing);
    expect(find.byKey(const ValueKey(sunday)), findsOneWidget);
  });

  testWidgets('a day gone while the charge was chosen: what the difference is must be said again', (tester) async {
    final bank = await cardsBank([30000, 42000]);
    final other = await refundLine(bank, 2);
    bank.before = () => bank.matchTillCards(other.id, days: [cardWeekend.first], restOpen: false, requestId: 'other');
    await openCards(tester, bank, 390);
    await press(tester, saturday);
    await press(tester, sunday);
    await press(tester, 'bank-cards-fee');
    await press(tester, 'bank-cards-match');
    expect(find.byKey(const ValueKey('bank-review-problem')), findsOneWidget);
    expect(find.byKey(const ValueKey(saturday)), findsNothing);
    final said = tester.widget<AppRadioRows<Object?>>(find.byKey(const ValueKey('bank-cards-difference'))).selected;
    expect(said, isNull, reason: 'the charge was said of 430.00, not of 10.00');
    expect(enabled(tester, 'bank-cards-match'), isFalse, reason: 'the difference is another one now');
    await press(tester, 'bank-cards-fee');
    await press(tester, 'bank-cards-match');
    expect((await refundLine(bank, 1)).booked.feeCents, 1000);
  });

  testWidgets('after a lost answer the same request goes again', (tester) async {
    final bank = await cardsBank([73000])..loseAnswer = true;
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-cards-match');
    expect(find.byKey(const ValueKey('bank-review-problem')), findsOneWidget);
    await press(tester, 'bank-cards-match');
    expect(bank.requests, hasLength(2));
    expect(bank.requests.toSet(), hasLength(1));
    expect(find.byKey(const ValueKey('bank-cards')), findsNothing);
  });

  testWidgets('without card sales, or without the right, there is no such choice', (tester) async {
    final bank = await cardsBank([73000], days: const []);
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-not-invoice');
    expect(find.byKey(const ValueKey('bank-match-as-till-cards')), findsNothing);
    final closed = await cardsBank([73000])..mayUnmatch = () => false;
    expect((await refundLine(closed, 1)).tillMoney.cards.candidates, isEmpty);
    await expectLater(
      closed.matchTillCards((await refundLine(closed, 1)).id, days: cardWeekend, restOpen: false, requestId: 'r'),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01)),
    );
  });
}
