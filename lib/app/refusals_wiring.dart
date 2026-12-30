// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4413 -- every feature's refusal words, registered with the core table
// (lib/core/trace/feature_refusals.dart). Composed here, where the features
// are; installed by main.dart before the first screen, and by the tests'
// own configuration (test/flutter_test_config.dart).
import '../features/mcp/presentation/national_channel_refusal_words.dart';
import '../features/members/presentation/employment_words.dart' show registerEmploymentRefusals;
import '../features/money/presentation/counter_sale_refusal_words.dart';
import '../features/money/presentation/goods_delivery_refusal_words.dart';
import '../features/money/presentation/money_refusal_words.dart';
import '../features/money/presentation/orders/linked_order_refusal_words.dart';
import '../features/money/presentation/till_commissioning_refusal_words.dart';
import '../features/money/presentation/till_journal_refusal_words.dart';
import '../features/profile/presentation/app_availability_refusal_words.dart';
import '../features/sessions/presentation/session_refusal_words.dart';
import '../features/stock/presentation/stock_refusal_words.dart';
import '../features/workspace/presentation/feature_off_refusal_words.dart';

/// Registers the refusal words of every feature that owns codes.
void registerFeatureRefusals() {
  // before the stock, which words the same code where no function is named
  FeatureOffRefusal.register();
  registerMoneyRefusals();
  registerGoodsDeliveryRefusals();
  registerTillJournalRefusals();
  registerTillCommissioningRefusals();
  registerCounterSaleRefusals();
  registerStockRefusals();
  registerAppAvailabilityRefusals();
  // before the sessions, whose words cover the whole code the two share
  registerEmploymentRefusals();
  registerSessionRefusals();
  registerLinkedOrderRefusals();
  registerNationalChannelRefusals();
}
