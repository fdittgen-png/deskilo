// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The items a business can sell at its till, each with whether it is on sale, and the one command that changes several of
// them together.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// One active item kept in stock, as the choice of what is on sale shows it.
class SaleItem {
  const SaleItem({
    required this.id,
    required this.name,
    required this.priceCents,
    required this.sellable,
    required this.revision,
    this.hasVariants = false,
  });

  final String id;
  final String name;

  /// What one unit costs, in minor units; 0 is free of charge for an item on sale, and no price for one off sale.
  final int priceCents;

  /// Whether it is on sale.
  final bool sellable;

  /// The revision of its settings, which a change names: a newer one refuses it.
  final int revision;

  /// Whether it is kept in sizes or colours that are in use: it is sold with an invoice, not at the till.
  final bool hasVariants;

  /// Whether the choice offers it: it is on sale, or it has a price to go on sale with.
  bool get offered => sellable || priceCents > 0;

  factory SaleItem.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'services');
    return SaleItem(
      id: r.string('id'),
      name: r.stringOr('name'),
      priceCents: r.integer('price_cents'),
      sellable: r.boolOr('sellable', fallback: true),
      revision: r.integer('stock_revision'),
      hasVariants: r
          .listOrAbsent('item_variants')
          .any((v) => JsonReader.orEmpty(v, context: 'item_variants').boolOr('active', fallback: true)),
    );
  }
}

/// An item put on sale or taken off it, at the revision the person saw.
typedef SaleChange = ({String itemId, int revision, bool sellable});

/// What stands in [items] otherwise than the person wants it ([wanted], by item), in the order of the list.
List<SaleChange> saleChanges(List<SaleItem> items, Map<String, bool> wanted) => [
  for (final i in items)
    if (wanted[i.id] case final sellable? when sellable != i.sellable) (itemId: i.id, revision: i.revision, sellable: sellable),
];

/// Reads what can be on sale and saves what is.
abstract interface class ItemsOnSale {
  /// The active items kept in stock of the business, by name.
  Future<List<SaleItem>> items(String workspaceId);

  /// Saves all of [changes] or none: one item that changed since it was read, is not the business's or has no price refuses
  /// them all. [requestId] makes a second send of the same changes answer once.
  Future<void> save(String workspaceId, List<SaleChange> changes, String requestId);
}
