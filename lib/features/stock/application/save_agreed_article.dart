// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A price agreed on a purchase order, written to the supplier's article of the item: the article there is keeps its number,
// minimum, multiple and lead time; where there is none, one is made under the item's name.
import '../domain/stock_config_commands.dart';
import '../domain/stock_drafts.dart';
import '../domain/stock_variants.dart';

/// The most characters an article number has.
const int _articleRefMax = 80;

/// What was agreed with a supplier for an item; a null unit keeps the unit of the article.
typedef AgreedSupplierPrice = ({String supplierId, String itemId, String itemName, String? unit, int netPriceCents, String currency});

/// Writes [agreed] to the supplier's article of the item, under [requestId].
Future<void> saveAgreedArticle(StockConfigCommands commands, String workspaceId, AgreedSupplierPrice agreed, String requestId) async {
  final (:supplierId, :itemId, :itemName, :unit, :netPriceCents, :currency) = agreed;
  final ofSupplier = [for (final m in await commands.mappings(workspaceId)) if (m.supplierId == supplierId) m];
  // an order line names the item, not one of its variants: the article of a variant is left alone
  final article = ofSupplier.where((m) => m.active && m.itemId == itemId && m.variantId == null).firstOrNull;
  final terms = article?.terms ?? const MappingTerms();
  await commands.saveMapping(
    workspaceId,
    mapping: SupplierMappingDraft(
      supplierId: supplierId,
      itemId: itemId,
      articleRef: article?.articleRef ?? _freeRef(itemName, itemId, {for (final m in ofSupplier) m.articleRef}),
      purchaseUnit: unit ?? article?.purchaseUnit,
      active: true,
      terms: MappingTerms(
        description: terms.description,
        netPriceCents: netPriceCents,
        priceCurrency: currency,
        minOrderQuantity: terms.minOrderQuantity,
        orderMultiple: terms.orderMultiple,
        leadDays: terms.leadDays,
      ),
    ),
    requestId: requestId,
    mappingId: article?.id,
    expectedRevision: article?.revision,
  );
}

/// The number of a new article: the item's name, or its id where the supplier has an article of that name already.
String _freeRef(String itemName, String itemId, Set<String> taken) {
  final name = itemName.trim();
  final short = name.length > _articleRefMax ? name.substring(0, _articleRefMax).trim() : name;
  return short.isEmpty || taken.contains(short) ? itemId : short;
}
