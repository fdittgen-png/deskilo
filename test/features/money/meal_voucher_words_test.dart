// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a meal voucher is called after the sale: a day of vouchers at the bank is its own line beside the card sales of the
// same day and till, and the check of the month names what the voucher company has not paid.
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/bank/bank_till_cards.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookRole;
import 'package:deskilo/features/money/domain/period_check.dart';
import 'package:deskilo/features/money/presentation/bank_labels.dart';
import 'package:deskilo/features/money/presentation/books/book_chart_words.dart';
import 'package:deskilo/features/money/presentation/widgets/period_check_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

void main() {
  test('vouchers and card sales of one day at one till are two days to the bank, each sent back as what it is', () {
    TillCardDay day(Map<String, Object?> more) => TillCardDay.fromJson(
      {'day': '2026-06-18', 'till_id': 't1', 'till': 'Front', 'left_cents': 500, ...more}, paid: false,
    );
    final (card, old, voucher) = (day(const {'kind': 'card'}), day(const {}), day(const {'kind': 'meal_voucher'}));
    expect(voucher.key, isNot(card.key));
    expect(old.key, card.key, reason: 'a server that names no kind means cards');
    expect((voucher.toJson()['kind'], old.toJson()['kind']), ('meal_voucher', 'card'));
    String name(TillCardDay d) => bankCardDayName(_en, d, (date) => '18 June');
    expect(name(voucher), _en.bankTillVoucherDay('Front', '18 June'));
    expect(name(card), _en.bankTillCardsDay('Front', '18 June'));
    expect(name(day(const {'kind': 'meal_voucher', 'till': ''})), _en.bankTillVoucherDayOnly('18 June'));
    expect(tillQualifierLabel(_en, BookRole.cardReceipts, 'meal_voucher'), _en.bookQualifierMealVoucher);
  });

  testWidgets('the check of the month names vouchers the company has not paid, with the way to the movements', (tester) async {
    late PeriodCheckLine line;
    await pumpApp(tester, Builder(builder: (context) {
      line = periodCheckLine(_en, appFormatOf(context), PeriodCheckFinding.read(const {
        'reason': 'till_vouchers_unpaid', 'currency': 'EUR', 'days': 45, 'total_cents': 1850,
        'day': '2026-06-18', 'last_day': '2026-06-19', 'count': 2,
      }));
      return const SizedBox();
    }));
    expect(line.text, allOf(contains('Meal vouchers of 2 days'), contains('18.50')));
    expect((line.why, line.path), (_en.periodCheckTillVouchersHelp(45), Routes.moneyBankToMatch));
  });
}
