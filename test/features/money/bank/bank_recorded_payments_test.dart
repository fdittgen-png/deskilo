// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Payments recorded by hand that a payment service paid out: the one choice that fits proposed, the missing part booked
// as the fee only when the person says so, or named in a bill that holds it, too much refused, somebody else faster, a
// lost answer, the taking back, and an older server; on a phone and at a desk.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../support/recorded_payments_bank.dart';
import '../support/supplier_refund_bank.dart';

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
  bool ticked(WidgetTester tester, String id) =>
      tester.widget<AppCheckbox>(find.byKey(ValueKey('bank-recorded-payment-$id'))).value ?? false;

  Map<String, Object?> row(Map<String, Object?> more) => {
    'id': 'l1', 'position': 1, 'booking_date': '2026-11-02', 'value_date': '2026-11-02', 'amount_cents': 13563,
    'currency': 'EUR', 'status': 'open', ...more,
  };
  final bill = FeeBill(purchaseId: 'b7', leftCents: 420, day: DateTime.utc(2026, 11), supplier: 'PayPal', reference: 'PP-11');

  test('the server says what a movement holds and what it could hold; an older one says nothing', () {
    final line = StoredBankLine.fromJson(row({
      'recorded_payments': [{'payment_id': 'p1', 'amount_cents': 7820, 'paid_on': '2026-10-29', 'method': 'paypal', 'payer': 'A', 'invoice_numbers': ['F4']}],
      'recorded_fee_bill': {'purchase_id': 'b7', 'supplier': 'PayPal', 'reference': 'PP', 'day': '2026-11-01', 'left_cents': 257},
      'recorded_payment_candidates': [{'payment_id': 'p3', 'amount_cents': 6000, 'paid_on': '2026-10-30', 'method': '', 'payer': '', 'invoice_numbers': <Object>[]}],
      'payout_fee_percent': 7,
    }))!;
    final recorded = line.tillMoney.recorded;
    expect(recorded.payments.single.invoiceNumbers, ['F4']);
    expect((recorded.takenCents, line.tillMoney.depositedCents), (7563, 7563));
    expect((recorded.candidates.single.isOfService, recorded.feePercent), (false, 7));
    final old = StoredBankLine.fromJson(row({}))!;
    expect(old.tillMoney.carries, isFalse);
    expect(old.tillMoney.recorded.candidates, isEmpty);
  });

  test('payments are proposed when one choice of one service fits within the largest fee', () {
    List<String> fit(int cents, {List<RecordedPayment>? of, int percent = 10}) => [
      for (final p in BankRecordedPayments(candidates: of ?? payoutPayments, feePercent: percent).proposedFor(cents)) p.id,
    ];
    RecordedPayment paid(String id, int cents, [String method = 'paypal']) =>
        RecordedPayment(id: id, cents: cents, paidOn: DateTime.utc(2026, 10, 29), method: method);
    expect(fit(13563), ['p1', 'p3'], reason: 'the cheque between them is of no service');
    expect(fit(13820), ['p1', 'p3'], reason: 'without a fee');
    expect(fit(7650), ['p1']);
    expect(fit(7820), isEmpty, reason: 'one payment of this very amount arrived as it was paid');
    expect(fit(13563, percent: 1), isEmpty, reason: 'the fee would be larger than the business says');
    expect(fit(5900, of: [paid('a', 6000), paid('b', 6000)]), isEmpty, reason: 'two choices');
    expect(fit(9800, of: [paid('a', 5000), paid('b', 5000, 'card')]), isEmpty, reason: 'two services');
  });

  test('the bank refuses what the server refuses', () async {
    final bank = await payoutBank([13563, 20000], fees: [bill]);
    final [paid, more] = [await refundLine(bank, 1), await refundLine(bank, 2)];
    Future<BankLineStatus?> match(StoredBankLine line, String id, {List<String> ids = const ['p1', 'p3'], int? fee, String? inBill}) =>
        bank.matchRecordedPayments(line.id, paymentIds: ids, feeCents: fee, feeBillId: inBill, requestId: id);
    await expectLater(match(paid, 'r1'), refused(DkCode.dkb02, 'difference'));
    await expectLater(match(paid, 'r2', fee: 200), refused(DkCode.dkb02, 'difference'));
    await expectLater(match(paid, 'r3', fee: 257, inBill: 'b7'), refused(DkCode.dkb02, 'difference'));
    await expectLater(match(paid, 'r4', ids: const []), refused(DkCode.dkb02, 'required'));
    await expectLater(match(paid, 'r5', inBill: 'b8'), refused(DkCode.dkb02, 'bill_changed'));
    await expectLater(match(more, 'r6'), refused(DkCode.dkb02, 'too_much'));
    expect(await match(paid, 'r7', fee: 257), BankLineStatus.matched);
    expect(await match(paid, 'r7', fee: 257), BankLineStatus.matched, reason: 'the same request changes nothing');
    await expectLater(match(more, 'r7'), refused(DkCode.dkg30, ''));
    await expectLater(match(more, 'r8'), refused(DkCode.dkb02, 'changed'));
    final line = await refundLine(bank, 1);
    expect((line.tillMoney.recorded.takenCents, line.booked.feeCents, line.leftBesideTillCents), (13820, 257, 0));
    expect([for (final p in (await refundLine(bank, 2)).tillMoney.recorded.candidates) p.id], ['p2']);
    bank.booksClosedThrough = DateTime(2026, 11, 30);
    await expectLater(
      bank.unmatchRecordedPayments(paid.id, reason: 'wrong', requestId: 'r9'), refused(DkCode.dkb06, 'recorded_payments'),
    );
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('at $width the payout that fits is proposed, its fee booked once the person says so, all taken back', (tester) async {
      final bank = await payoutBank([13563]);
      await pumpRefundPage(tester, bank, width: width);
      await tapRefundLine(tester, bank, 1);
      if (width > 1000) await press(tester, 'bank-recorded-suggested');
      expect(find.byKey(const ValueKey('bank-recorded-fits')), findsOneWidget);
      expect([for (final id in ['p1', 'p2', 'p3']) ticked(tester, id)], [true, false, true]);
      expect(enabled(tester, 'bank-recorded-match'), isFalse, reason: 'nobody said that the difference is the fee');
      await press(tester, 'bank-recorded-fee');
      await press(tester, 'bank-recorded-match');
      var line = await refundLine(bank, 1);
      expect((line.status, line.tillMoney.recorded.payments.length, line.booked.feeCents), (BankLineStatus.matched, 2, 257));

      await tapRefundLine(tester, bank, 1);
      expect(find.byKey(const ValueKey('bank-recorded-charge')), findsOneWidget);
      await press(tester, 'bank-recorded-take-back');
      expect((await refundLine(bank, 1)).status, BankLineStatus.matched, reason: 'a reason is needed');
      await tester.enterText(find.byKey(const ValueKey('bank-recorded-reason')), 'another payout');
      await press(tester, 'bank-recorded-take-back');
      line = await refundLine(bank, 1);
      expect((line.status, line.booked.entries.length, line.tillMoney.recorded.candidates.length), (BankLineStatus.open, 0, 3));
    });
  }

  testWidgets('a paid bill that may hold the fee is asked about, and named it books no second one', (tester) async {
    final bank = await payoutBank([13563], fees: [bill]);
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    expect(find.byKey(const ValueKey('bank-recorded-fee-twice')), findsOneWidget);
    expect(enabled(tester, 'bank-recorded-match'), isFalse, reason: 'an equal amount is no proof');
    await press(tester, 'bank-recorded-bill-b7');
    await press(tester, 'bank-recorded-match');
    final line = await refundLine(bank, 1);
    expect((line.status, line.booked.entries.length, line.tillMoney.recorded.feeBill?.leftCents), (BankLineStatus.matched, 0, 257));
  });

  testWidgets('another choice asks anew what the missing part is, and too little is not accepted', (tester) async {
    final bank = await payoutBank([13563]);
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-recorded-fee');
    await press(tester, 'bank-recorded-payment-p3');
    expect(find.byKey(const ValueKey('bank-recorded-over')), findsOneWidget);
    expect(enabled(tester, 'bank-recorded-match'), isFalse);
    await press(tester, 'bank-recorded-payment-p3');
    expect(enabled(tester, 'bank-recorded-match'), isFalse, reason: 'the fee was said of the choice before');
  });

  testWidgets('where nothing fits, the person finds the payments among the other ends', (tester) async {
    final bank = await payoutBank([10000]);
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-not-invoice');
    await press(tester, 'bank-match-as-recorded');
    expect(find.byKey(const ValueKey('bank-recorded-fits')), findsNothing);
    await press(tester, 'bank-recorded-payment-p2');
    await press(tester, 'bank-recorded-payment-p3');
    await press(tester, 'bank-recorded-fee');
    await press(tester, 'bank-recorded-match');
    expect((await refundLine(bank, 1)).booked.feeCents, 1000);
  });

  testWidgets('somebody else was faster: nothing is written, the payments are read again', (tester) async {
    final bank = await payoutBank([13563, 7820]);
    final other = await refundLine(bank, 2);
    bank.before = () => bank.matchRecordedPayments(other.id, paymentIds: const ['p1'], requestId: 'other');
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-recorded-fee');
    await press(tester, 'bank-recorded-match');
    expect((await refundLine(bank, 1)).status, BankLineStatus.open);
    expect(find.byKey(const ValueKey('bank-review-problem')), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-recorded-payment-p1')), findsNothing);
    expect(find.byKey(const ValueKey('bank-recorded-payment-p3')), findsOneWidget);
  });

  testWidgets('after a lost answer the same request goes again', (tester) async {
    final bank = await payoutBank([13820])..loseAnswer = true;
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-recorded-match');
    expect(find.byKey(const ValueKey('bank-review-problem')), findsOneWidget);
    await press(tester, 'bank-recorded-match');
    expect(bank.requests, hasLength(2));
    expect(bank.requests.toSet(), hasLength(1));
    expect(find.byKey(const ValueKey('bank-recorded')), findsNothing);
  });

  testWidgets('without such payments, or without the right, there is no such choice', (tester) async {
    final bank = await payoutBank([13563], payments: const []);
    await pumpRefundPage(tester, bank, width: 390);
    await tapRefundLine(tester, bank, 1);
    await press(tester, 'bank-not-invoice');
    expect(find.byKey(const ValueKey('bank-match-as-recorded')), findsNothing);
    final closed = await payoutBank([13820])..mayUnmatch = () => false;
    expect((await refundLine(closed, 1)).tillMoney.recorded.candidates, isEmpty);
    await expectLater(
      closed.matchRecordedPayments((await refundLine(closed, 1)).id, paymentIds: const ['p1', 'p3'], requestId: 'r'),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01)),
    );
  });
}
