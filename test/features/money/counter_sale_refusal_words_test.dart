// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every reason a sale is refused for at the check before the card, at the sale and at its two ways out has a sentence of
// its own, never the till's "could not do that".
import 'package:deskilo/app/refusals_wiring.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/presentation/till_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  final en = AppLocalizationsEn();
  setUpAll(registerFeatureRefusals);

  String said(String code, [String? details]) => tillProblemText(en, PostgrestException(message: 'no', code: code, details: details));

  test('each reason is said in its own words', () {
    final expected = {
      (DkCode.dkl01, '{"reason": "tse_unsigned"}'): en.refusalSaleTseUnsigned,
      (DkCode.dkl02, 'total_not_positive'): en.refusalSaleZero,
      (DkCode.dkl02, 'tax_beyond_total'): en.refusalSaleTaxBeyond,
      (DkCode.dkl02, 'line_2_item,line_3_supply'): en.refusalSaleLine('2'),
      (DkCode.dkl02, '{"reason": "give_back_reference"}'): en.refusalSaleReference,
      (DkCode.dkl03, '{"reason": "tse_closing"}'): en.refusalSaleTseClosing,
      (DkCode.dkl03, '{"reason": "tse_final"}'): en.refusalSaleTseFinal,
      (DkCode.dkl03, '{"reason": "tse_final", "waits_for": "DKL12"}'): '${en.refusalSaleTseFinal} ${en.tillDrawerRefusalOpenFirst}',
      (DkCode.dkl04, '{"receipt_id": "r", "number": "R-7"}'): en.refusalSaleReceiptIssued('R-7'),
      (DkCode.dkl04, '{"reason": "ended"}'): en.refusalSaleEnded,
      (DkCode.dkl04, '{"reason": "not_hanging"}'): en.refusalSaleNotHanging,
      (DkCode.dkl06, 'tender_open'): en.refusalSaleTenderOpen,
      (DkCode.dkl06, 'meal_vouchers_off'): en.refusalSaleNoVouchers,
      (DkCode.dkl08, '{"reason": "refund_voucher", "left": "300"}'): en.refusalSaleVoucherBeyond,
      (DkCode.dkl08, '{"reason": "refund_voucher_first", "left": "0"}'): en.refusalSaleVoucherFirst,
      (DkCode.dkl11, '{"reason": "nothing_to_give_back"}'): en.refusalSaleNothingBack,
      (DkCode.dkl12, '{"reason": "till_open_first", "till_id": null}'): en.tillDrawerRefusalOpenFirst,
      (DkCode.dkl12, '{"reason": "closed", "till_id": "t"}'): en.tillDrawerRefusalSessionGone,
      (DkCode.dko07, '{"reason": "holder_required"}'): en.refusalSessionSaleHolder,
      (DkCode.dko07, '{"reason": "holder_left"}'): en.refusalSessionSaleHolderLeft,
      (DkCode.dko07, '{"reason": "whole_units"}'): en.refusalSessionSaleWhole,
      (DkCode.dkl05, null): en.refusalCounterCustomerNeeded,
      (DkCode.dkl07, 'goods_off'): en.refusalCounterGoods,
      (DkCode.dkl07, 'from_place'): en.refusalCounterGoods,
      (DkCode.dkl10, null): en.refusalCounterChanged,
      (DkCode.dkg03, null): en.refusalStockNotEnough,
    };
    for (final MapEntry(key: (code, details), value: words) in expected.entries) {
      expect(said(code, details), words, reason: '$code $details');
    }
  });

  test('no code the sale refuses with ends in the general sentence, whatever its detail', () {
    const codes = [
      DkCode.dkl01, DkCode.dkl02, DkCode.dkl03, DkCode.dkl04, DkCode.dkl05, DkCode.dkl06, DkCode.dkl07, DkCode.dkl10, DkCode.dkl11, DkCode.dkl12,
      DkCode.dko07, DkCode.dkn01, DkCode.dkg02, DkCode.dkg03, DkCode.dkg04, DkCode.dkg05, DkCode.dkg06, DkCode.dkg07, DkCode.dkg08,
    ];
    for (final code in codes) {
      for (final details in [null, 'lines', '{"reason": "of a later server"}']) {
        expect(said(code, details), isNot(en.tillFailed), reason: '$code $details');
      }
    }
  });
}
