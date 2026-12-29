// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the wire vocabularies of item groups as enums: the parameters a group or an item sets, the values its codes take and
// why an item was skipped. The server keeps them as text (`item_groups_v1`, `item_effective_settings_v1`); a screen switches on
// these, so a value from a newer server reads as `unknown` instead of falling through a string comparison.

/// A parameter of an item group or an item, by its name on the wire. The unit proposals (`default_*_unit`, their factors and the
/// sale price) are named in `item_groups.dart` and read as [unknown] here.
enum ItemGroupParam {
  tracking('tracking'),
  shelfLifeDays('shelf_life_days'),
  tagMode('tag_mode'),
  inventoryUnit('inventory_unit'),
  countEveryDays('count_every_days'),
  minAge('min_age'),
  soldByWeight('sold_by_weight'),
  tillShowsStock('till_shows_stock'),
  tillCategory('till_category'),
  quickKeyColour('quick_key_colour'),
  depositItem('deposit_item_id'),
  depositMinor('deposit_minor'),
  labelTemplate('label_template'),
  reorderPointDefault('reorder_point_default'),
  reorderQuantityDefault('reorder_quantity_default'),
  homeZone('home_zone_id'),
  saleVat('vat_rate_id'),
  purchaseVat('default_purchase_vat_rate_id'),
  supplyClass('supply_class'),
  priceRounding('price_rounding'),
  targetMargin('target_margin_bps'),

  /// A parameter this enum does not name: a unit proposal, or one a newer server keeps.
  unknown('');

  const ItemGroupParam(this.wire);
  final String wire;

  static ItemGroupParam of(String? wire) =>
      values.firstWhere((p) => p != unknown && p.wire == wire, orElse: () => unknown);
}

/// How an item is tracked (`tracking`): not at all, by lot, by expiry or by serial number.
enum ItemTracking {
  none,
  lot,
  expiry,
  serial,

  /// A value a newer server sent: read as not tracked on screen, never written back on a guess.
  unknown;

  static ItemTracking of(Object? wire) =>
      values.firstWhere((t) => t != unknown && t.name == wire, orElse: () => unknown);

  /// Whether goods tracked so are received with a lot code (by lot, or by expiry: 0840).
  bool get asksLot => this == lot || this == expiry;

  /// Whether goods tracked so are received with an expiry date.
  bool get asksExpiry => this == expiry;
}

/// Whether an item's tags are printed per batch or per unit (`tag_mode`).
enum ItemTagMode {
  perBatch('per_batch'),
  perUnit('per_unit'),

  /// No tags, or a value a newer server sent.
  unknown('');

  const ItemTagMode(this.wire);
  final String wire;

  static ItemTagMode of(Object? wire) =>
      values.firstWhere((m) => m != unknown && m.wire == wire, orElse: () => unknown);
}

/// The supply class a group sets (`supply_class`): general goods, or the letting of a property.
enum ItemSupplyClass {
  property,

  /// General goods, and any value this app does not know.
  general;

  static ItemSupplyClass of(Object? wire) => wire == property.name ? property : general;
}

/// The price rounding a group sets when it rounds nothing (`price_rounding`); any other value is the step it rounds to.
const itemPriceRoundingNone = 'none';

/// Why an item was skipped by a group's move (`item_group_assign_v1`).
enum ItemGroupSkipReason {
  hasMovements('has_movements'),
  tagsNeedSerial('per_unit_needs_serial'),
  otherDimension('dimension_mismatch'),

  /// A reason a newer server sent.
  unknown('');

  const ItemGroupSkipReason(this.wire);
  final String wire;

  static ItemGroupSkipReason of(String? wire) =>
      values.firstWhere((r) => r != unknown && r.wire == wire, orElse: () => unknown);
}
