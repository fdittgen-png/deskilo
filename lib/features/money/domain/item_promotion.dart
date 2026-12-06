// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4681 -- an item's promotional price and its dates (the item's promotion columns, 1096; read and written in the data layer).
// While the feature is on and the business's own date is within the dates, the item sells at it: the server's
// `item_promo_price` holds the same rule for the till and the price tag; a quote or an invoice line takes it here. An
// open end is no limit on that side. The rules [problem] names are the ones `services_promo_check` refuses.
import 'package:meta/meta.dart';

/// What is wrong with a promotion as written, for the item's regular price.
enum ItemPromotionProblem { price, dates }

@immutable
class ItemPromotion {
  const ItemPromotion({this.priceCents, this.from, this.until});

  /// No promotion.
  static const none = ItemPromotion();

  /// The promotional price, VAT-inclusive, in minor units; null: no promotion.
  final int? priceCents;

  /// The first day it runs, a business date; null: from any day.
  final DateTime? from;

  /// The last day it runs, a business date; null: with no end.
  final DateTime? until;

  bool get isSet => priceCents != null;

  /// Whether it runs on [day], a date on the business's own calendar.
  bool runsOn(DateTime day) {
    if (priceCents == null) return false;
    final d = DateTime(day.year, day.month, day.day);
    if (from case final f? when d.isBefore(f)) return false;
    if (until case final u? when d.isAfter(u)) return false;
    return true;
  }

  /// What the server would refuse for an item at [regularCents]; null when it holds.
  ItemPromotionProblem? problem(int regularCents) {
    final p = priceCents;
    if (p == null) return null;
    if (p <= 0 || p >= regularCents) return ItemPromotionProblem.price;
    if (from case final f? when until != null && until!.isBefore(f)) return ItemPromotionProblem.dates;
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is ItemPromotion && other.priceCents == priceCents && other.from == from && other.until == until;

  @override
  int get hashCode => Object.hash(priceCents, from, until);
}
