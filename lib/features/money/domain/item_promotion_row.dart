// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4681 -- an item's promotion as its row holds it (`services.promo_price_cents`, `promo_from`, `promo_until`, 1096): the
// dates are business dates, written as days; a promotion without a price writes none.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, isoDay;

import '../../../core/failure/item_column.dart';
import 'item_promotion.dart';

/// The promotion [row] holds; [ItemPromotion.none] when it has no price.
ItemPromotion itemPromotionFromRow(Map<String, Object?> row) {
  final r = JsonReader.of(row, context: 'services');
  final price = r.intOrNull('promo_price_cents');
  if (price == null) return ItemPromotion.none;
  return ItemPromotion(
    priceCents: price,
    from: _day(r.stringOrNull(ItemColumn.promoFrom)),
    until: _day(r.stringOrNull(ItemColumn.promoUntil)),
  );
}

/// The columns [promotion] is written as.
Map<String, Object?> itemPromotionRow(ItemPromotion promotion) => {
  'promo_price_cents': promotion.priceCents,
  'promo_from': promotion.priceCents == null || promotion.from == null ? null : isoDay(promotion.from!),
  'promo_until': promotion.priceCents == null || promotion.until == null ? null : isoDay(promotion.until!),
};

DateTime? _day(Object? v) {
  final d = v is String ? DateTime.tryParse(v) : null;
  return d == null ? null : DateTime(d.year, d.month, d.day);
}
