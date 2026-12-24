// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a supplier's article: the one line a list says it in, who sells it, and why a save of it did not go
// through.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_reads.dart';
import '../domain/stock_config.dart';
import '../domain/stock_variants.dart';
import 'stock_config_text.dart';
import 'stock_place_text.dart' show stockUnitWord;

/// The name of the supplier [id] among those [data] was read with; none where it is not among them.
String? stockMappingSupplierName(StockMappingsRead data, String? id) {
  final name = data.suppliers.where((s) => s.id == id).firstOrNull?.name;
  return name == null || name.isEmpty ? null : name;
}

/// The unit an article is bought in: its [own], else its item's group's, else the item's.
String stockMappingBoughtIn(StockMappingsRead data, String? own) => own ?? data.inheritedUnit ?? data.item.inventoryUnit;

/// [mapping] in one line: supplier, reference, the price of one of the unit it is bought in and the days it takes. What
/// is not known is left out.
String stockMappingLine(AppLocalizations l10n, AppFormat format, StockMappingsRead data, SupplierItemMapping mapping) {
  final MappingTerms(netPriceCents: cents, priceCurrency: currency, leadDays: days) = mapping.terms;
  return [
    ?stockMappingSupplierName(data, mapping.supplierId),
    mapping.articleRef,
    if (cents != null && currency != null)
      l10n.stockMappingPriceOf(
        format.money(cents, currency: currency),
        stockUnitWord(l10n, stockMappingBoughtIn(data, mapping.purchaseUnit)),
      ),
    if (days != null) l10n.stockMappingDays(days),
  ].join(' · ');
}

/// Why an article was not saved: a change somebody else made in the meantime in its own words, else as any stock command
/// says it, with [notDone] for a cause that is not known.
String stockMappingProblemText(AppLocalizations l10n, Object error, {String? notDone}) => switch (error) {
  StockConfigStale() => l10n.stockMappingChangedMeanwhile,
  _ => stockProblemText(l10n, error, notDone: notDone),
};
