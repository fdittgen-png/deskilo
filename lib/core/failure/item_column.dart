// SPDX-License-Identifier: AGPL-3.0-or-later

/// The columns of an item that a form or a sentence treats each in its own way, under the names the server gives them.
abstract final class ItemColumn {
  static const name = 'name';
  static const price = 'price_cents';
  static const active = 'active';
  static const vatRate = 'vat_rate_id';
  static const supplyClass = 'supply_class';
  static const description = 'description';
  static const duration = 'duration_minutes';
  static const category = 'category_id';
  static const isPublic = 'is_public';
  static const atTill = 'at_till';
  static const promoFrom = 'promo_from';
  static const promoUntil = 'promo_until';
}
