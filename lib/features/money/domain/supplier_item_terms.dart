// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4521 -- what a supplier's article says for a purchase, as an order line reads it: the description the supplier names it by, its net
// price per purchase unit in a currency, the least and the multiple an order takes, and the days it takes. All optional. The composition
// root reads them from the stock (the money feature never imports it); an order stores what was entered, never a reference to these.

/// The terms of the active mapping of a supplier for an item.
class SupplierItemTerms {
  const SupplierItemTerms({
    this.articleRef = '',
    this.purchaseUnit,
    this.description,
    this.netPriceCents,
    this.priceCurrency,
    this.minOrderQuantity,
    this.orderMultiple,
    this.leadDays,
  });

  final String articleRef;

  /// Null is the item's own unit.
  final String? purchaseUnit;
  final String? description;
  final int? netPriceCents;
  final String? priceCurrency;
  final double? minOrderQuantity;
  final double? orderMultiple;
  final int? leadDays;
}
