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
}
