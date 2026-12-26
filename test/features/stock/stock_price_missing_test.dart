// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The server refuses an item that is sold without a price: the person reads the question under the price, not a code.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/stock/data/stock_refusals.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/presentation/stock_config_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('an item that is sold without a price is refused with the question, under the price', () {
    const answer = PostgrestException(message: 'refused', code: DkCode.dkg33, details: '{"field": "price_cents", "reason": "price_missing"}');
    try {
      throwStockFailure(answer, StackTrace.current);
    } on StockConfigRefused catch (refused) {
      expect(refused.field, 'price_cents');
      expect(refused.reason, StockRefusal.priceMissing);
      expect(stockProblemText(AppLocalizationsEn(), refused), contains('Enter 0 if it is free'));
      return;
    }
  });

  test('a code in use is refused with the name of the item that has it, and without one by its reason alone', () {
    StockConfigRefused refusal(String detail) {
      try {
        throwStockFailure(PostgrestException(message: 'refused', code: DkCode.dkg11, details: detail), StackTrace.current);
      } on StockConfigRefused catch (refused) {
        return refused;
      }
    }

    final l10n = AppLocalizationsEn();
    final named = refusal('{"field": "codes[0].code", "reason": "code_duplicate", "item_id": "i-2", "item_name": "Oat milk"}');
    expect(named.holder, (id: 'i-2', name: 'Oat milk'));
    expect(stockProblemText(l10n, named), l10n.stockItemCodeTakenBy('Oat milk'));
    final bare = refusal('{"field": "codes[0].code", "reason": "code_duplicate"}');
    expect(bare.holder, isNull);
    expect(stockProblemText(l10n, bare), l10n.stockReasonCodeDuplicate);
  });
}
