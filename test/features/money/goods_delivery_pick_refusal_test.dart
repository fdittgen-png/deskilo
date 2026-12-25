// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a refused pick on a delivery: a piece named for an item that is not kept piece by piece says to name the
// lot, one past its day that it has expired, one in another place where it lies; every other reason has the common sentence.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(registerGoodsDeliveryRefusals);

  test('a refused pick is worded by its reason', () {
    final l10n = AppLocalizationsEn();
    String? words(String? details) => FeatureRefusals.wordsFor(l10n, DkCode.dkj10, details);

    expect(words('{"line_id": "l", "pick": 1, "reason": "no_pieces"}'), l10n.goodsDeliveryRefusalPickNoPieces);
    expect(words('{"line_id": "l", "pick": 1, "reason": "gone"}'), l10n.goodsDeliveryRefusalPickRefused);
    expect(words('{broken'), l10n.goodsDeliveryRefusalPickRefused);
    expect(words(null), l10n.goodsDeliveryRefusalPickRefused);
  });

  test('goods past their day are said to have expired, a lot as a piece', () {
    final l10n = AppLocalizationsEn();
    expect(
      FeatureRefusals.wordsFor(l10n, DkCode.dkj10, '{"line_id": "l", "pick": 1, "reason": "expired"}'),
      l10n.goodsDeliveryRefusalPickExpired,
    );
  });

  test('a piece in another place is said with that place; without its code, the common sentence', () {
    final l10n = AppLocalizationsEn();
    String? words(String details) => FeatureRefusals.wordsFor(l10n, DkCode.dkj10, details);
    expect(
      words('{"line_id": "l", "pick": 1, "reason": "elsewhere", "place": "NORTH"}'),
      l10n.goodsDeliveryRefusalPickElsewhere('NORTH'),
    );
    expect(words('{"line_id": "l", "pick": 1, "reason": "elsewhere"}'), l10n.goodsDeliveryRefusalPickRefused);
  });

  test('the count, the day and the place have their own sentences', () {
    final l10n = AppLocalizationsEn();
    expect(FeatureRefusals.wordsFor(l10n, DkCode.dkj11, null), l10n.goodsDeliveryRefusalPickCount);
    expect(FeatureRefusals.wordsFor(l10n, DkCode.dkj12, null), l10n.goodsDeliveryRefusalDay);
    expect(FeatureRefusals.wordsFor(l10n, DkCode.dkj13, null), l10n.goodsDeliveryRefusalPlace);
  });
}
