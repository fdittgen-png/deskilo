// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which items are offered where something is sold and where something is bought. Every choice of an invoice, a quote,
// an order, a project sale, a purchase order and a supplier's bill asks here. What stands on a line already is not
// touched by it: the line keeps its item and only says that it is no longer offered.
import 'invoice_goods.dart';
import 'invoice_services.dart';
import 'service_item.dart';

/// The one rule of what is offered for sale and for purchase. The switches "I sell this" and "I buy this" belong to goods
/// kept in stock: a service is offered to both as long as it is active.
abstract final class ItemOffer {
  /// Whether [item] is one the business sells: a service always, goods while "I sell this" is on.
  static bool isSold(ServiceItem item) => !item.stockable || item.sellable;

  /// Whether [item] of the catalogue may be put on a new line of a sale.
  static bool sells(ServiceItem item) => item.active && isSold(item);

  /// Those of [goods] (the active items kept in stock) that the business sells.
  static List<InvoiceGoodsItem> toSell(Iterable<InvoiceGoodsItem> goods) => [
    for (final g in goods)
      if (g.sellable) g,
  ];

  /// Whether the item [id] of a line is not sold any more, by the [goods] that were read; false while none were read.
  static bool leftSale(Iterable<InvoiceGoodsItem> goods, String? id) =>
      id != null && goods.isNotEmpty && !goods.any((g) => g.id == id && g.sellable);

  /// Whether the service [id] of a line is not offered any more, by the active [services] that were read; false while none
  /// were read.
  static bool leftServices(Iterable<InvoiceService> services, String? id) =>
      id != null && services.isNotEmpty && !services.any((s) => s.id == id);

  /// Those of [items] that may be put on an order to a supplier or on a supplier's bill.
  static List<ServiceItem> toBuy(Iterable<ServiceItem> items) => [
    for (final i in items)
      if (i.active && !_notBought(i)) i,
  ];

  /// Whether the item [id] of a line is not bought any more, by the [items] that were read; false while none were read.
  static bool leftPurchase(Iterable<ServiceItem> items, String? id) =>
      id != null && items.isNotEmpty && !toBuy(items).any((i) => i.id == id);

  /// How many active goods of [items] a purchase does not offer, because "I buy this" is off for them.
  static int notBought(Iterable<ServiceItem> items) => items.where((i) => i.active && _notBought(i)).length;

  /// Whether [item] is kept in stock and not bought.
  static bool _notBought(ServiceItem item) => item.stockable && !item.purchasable;
}
