// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of a project and its work calls its fields, and what a sale in it is of.

/// The keys of the editor's fields, under which each one's problem is said.
abstract final class ProjectField {
  static const label = 'label', category = 'category', customer = 'customer';
  static const start = 'start', end = 'end';
  static const budget = 'budget', duration = 'duration', hours = 'hours', project = 'project';
  static const minutes = 'minutes', at = 'at', sell = 'sell';
  static const supplier = 'supplier', cost = 'cost', worker = 'worker';
  static const quantity = 'quantity', saleUnit = 'sale-unit', item = 'item', variant = 'variant';
  static const lead = 'lead', costBudget = 'cost-budget', supply = 'supply', vatRate = 'vat-rate';
  static const placeCountry = 'place-country', place = 'place';
}

/// What a sale is of: the chosen item of the stock with its variant, the unit it is counted in, and what the form filled
/// in for it, which another choice may replace.
class ProjectGoods {
  String? item, variant, unit;

  /// The name and the price the form itself put into their fields; empty for none.
  String filledLabel = '', filledPrice = '';

  /// Whether the configured price could not be read.
  bool priceUnread = false;

  /// The number of the last question for the price: only its answer counts.
  int asked = 0;
}
