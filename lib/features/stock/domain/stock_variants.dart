// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (A2) -- dimensions, variants and the supplier's article, as an
// operator edits them. A variant is one value per dimension, unique per item;
// it shares its item's inventory unit and is separate stock. A mapping binds a
// supplier's article to an item (and a variant) and one of the item's package
// units by an explicit save, never by a name.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'stock_config.dart' show StockCodeDraft;

/// One allowed value of a dimension (Red, Blue).
class StockDimensionValue {
  const StockDimensionValue({
    required this.id,
    required this.label,
    required this.active,
  });

  final String? id;
  final String label;
  final bool active;

  Map<String, Object?> toJson() => {'id': id, 'label': label, 'active': active};

  factory StockDimensionValue.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'item_dimension_values');
    return StockDimensionValue(
      id: r.stringOrNull('id'),
      label: r.string('label'),
      active: r.boolOr('active', fallback: true),
    );
  }
}

/// A dimension of the business (Colour, Size) with its values and revision.
class StockDimension {
  const StockDimension({
    required this.id,
    required this.revision,
    required this.name,
    required this.active,
    required this.values,
  });

  final String id;
  final int revision;
  final String name;
  final bool active;
  final List<StockDimensionValue> values;

  /// The body of a save: the values sent are the complete list.
  Map<String, Object?> toSave() => {
    'name': name,
    'active': active,
    'values': [for (final v in values) v.toJson()],
  };
}

/// One variant of an item: a value of each dimension it varies by.
class StockVariant {
  const StockVariant({
    required this.id,
    required this.values,
    required this.priceCents,
    required this.active,
    required this.label,
    this.codes,
  });

  /// Null for a variant not saved yet.
  final String? id;

  /// Dimension id to value id.
  final Map<String, String> values;
  final int? priceCents;
  final bool active;

  /// `Colour: Red · Size: M`, as the server reads it.
  final String label;

  /// All codes that name the variant; null where they were not read, and then a save leaves them as they are.
  final List<StockCodeDraft>? codes;

  /// This variant with [codes].
  StockVariant withCodes(List<StockCodeDraft>? codes) =>
      StockVariant(id: id, values: values, priceCents: priceCents, active: active, label: label, codes: codes);

  /// The line of a save: the codes only where they are known.
  Map<String, Object?> toJson() => {
    'id': id,
    'values': values,
    'price_cents': priceCents,
    'active': active,
    if (codes case final codes?) 'codes': [for (final c in codes) {'code': c.code, 'kind': c.kind, 'unit': c.unit}],
  };
}

/// #4521 -- the purchasing terms of a supplier's article, all optional: a description, a net price per purchase unit in a currency of
/// the currency reference, a minimum order quantity that is a multiple of the order multiple, and the days an order takes.
class MappingTerms {
  const MappingTerms({
    this.description,
    this.netPriceCents,
    this.priceCurrency,
    this.minOrderQuantity,
    this.orderMultiple,
    this.leadDays,
  });

  final String? description;
  final int? netPriceCents;
  final String? priceCurrency;
  final double? minOrderQuantity;
  final double? orderMultiple;
  final int? leadDays;

  /// The six keys of the save command, each carried (null clears a field).
  Map<String, Object?> toJson() => {
    'purchase_description': description,
    'net_price_cents': netPriceCents,
    'price_currency': priceCurrency,
    'min_order_quantity': minOrderQuantity,
    'order_multiple': orderMultiple,
    'lead_days': leadDays,
  };
}

/// A supplier's article mapped to an item.
class SupplierItemMapping {
  const SupplierItemMapping({
    required this.id,
    required this.revision,
    required this.supplierId,
    required this.itemId,
    required this.variantId,
    required this.articleRef,
    required this.purchaseUnit,
    required this.active,
    this.terms = const MappingTerms(),
  });

  final String id;
  final int revision;
  final String supplierId;
  final String itemId;
  final String? variantId;
  final String articleRef;

  /// Null is the item's inventory unit.
  final String? purchaseUnit;
  final bool active;

  /// #4521 -- what a purchase from this article needs: its description, net price and currency, minimum, multiple and lead time.
  final MappingTerms terms;

  factory SupplierItemMapping.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'supplier_item_mappings');
    return SupplierItemMapping(
      id: r.string('id'),
      revision: r.integer('revision'),
      supplierId: r.string('supplier_id'),
      itemId: r.string('item_id'),
      variantId: r.stringOrNull('variant_id'),
      articleRef: r.string('article_ref'),
      purchaseUnit: r.stringOrNull('purchase_unit'),
      active: r.boolOr('active', fallback: true),
      terms: MappingTerms(
        description: r.stringOrNull('purchase_description'),
        netPriceCents: r.intOrNull('net_price_cents'),
        priceCurrency: r.stringOrNull('price_currency'),
        minOrderQuantity: r.doubleOrNull('min_order_quantity'),
        orderMultiple: r.doubleOrNull('order_multiple'),
        leadDays: r.intOrNull('lead_days'),
      ),
    );
  }
}

/// A supplier of the business, as the mapping editor offers it.
class StockSupplierRef {
  const StockSupplierRef({required this.id, required this.name});

  final String id;
  final String name;
}

// #4521 -- the ONE reader of what a supplier's article says for a purchase (`supplier_item_terms_v1`, 1007): the terms of the ACTIVE
// mapping of a supplier for an item and a variant, the variant's own mapping before the item's. An order line reads the terms only through it.
/// The article of a supplier that an order line starts from, with its terms.
class MappedTerms {
  const MappedTerms({required this.mappingId, required this.articleRef, required this.purchaseUnit, required this.terms});

  final String mappingId;
  final String articleRef;

  /// Null is the item's inventory unit.
  final String? purchaseUnit;
  final MappingTerms terms;
}

/// Reads [MappedTerms].
abstract interface class SupplierTermsReader {
  /// The terms of [supplierId]'s active mapping for [itemId] (and [variantId]); null where it has none or the stock is off.
  Future<MappedTerms?> termsFor(String workspaceId, {required String supplierId, required String itemId, String? variantId});
}
