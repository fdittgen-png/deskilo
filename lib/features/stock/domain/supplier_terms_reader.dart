// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4521 -- the ONE reader of what a supplier's article says for a purchase (`supplier_item_terms_v1`, 1007): the terms of the ACTIVE mapping
// of a supplier for an item and a variant, the variant's own mapping before the item's. An order line reads the terms only through it.
import 'stock_variants.dart';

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
