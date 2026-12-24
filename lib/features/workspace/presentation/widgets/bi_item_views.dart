// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3294 step 4 — how the item figures read: what the items cost and from
// whom, the margin each product leaves under the space's cost method, how
// each supplier's prices compare, what the period cannot know, and how each
// is computed.
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';
import '../../domain/kpi_items.dart';
import 'bi_module_section.dart';
import 'bi_notes.dart';

ItemMarginsKpi? _kpi(BiMeasure m) => m.detail as ItemMarginsKpi?;

/// What changes the meaning of an item figure, the weightiest first.
List<String> _meaning(BiMeasure m, AppLocalizations l10n, {bool margin = false}) => biMeaning(
  m,
  l10n,
  leftOut: [
    if (_kpi(m) case final k? when margin && k.uncosted > 0)
      l10n.biItemUncosted(k.uncosted),
    // Those up to the period's end include the months' own.
    if (_kpi(m) case final k? when k.unresolvedCostLines > 0)
      l10n.biItemUnresolved(k.unresolvedCostLines),
  ],
);

String _method(ItemMarginsKpi k, AppLocalizations l10n) =>
    k.costsAtLastPrice ? l10n.biItemMethodLast : l10n.biItemMethodAverage;

/// The item modules' views (#3294 step 4).
final itemModuleViews = <String, BiModuleView>{
  'items.unit_prices': BiModuleView(
    title: (l10n) => l10n.biItemPricesTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => switch (_kpi(m)) {
      final k? => l10n.biItemPricesBasis('${k.itemLines}', '${k.itemCount}'),
      null => '',
    },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => [l10n.biItemPricesDefinition],
  ),
  'items.product_margin': BiModuleView(
    title: (l10n) => l10n.biItemProductTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => m.unknown
        ? ''
        : switch (_kpi(m)) {
            final k? => l10n.biItemProductBasis(
              biMoneyCell(k.costedRevenueMinor, locale, k.currency),
              biMoneyCell(k.salesCostMinor, locale, k.currency),
              _method(k, l10n),
            ),
            null => '',
          },
    note: (m, l10n, locale) => _meaning(m, l10n, margin: true).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n, margin: true).skip(1).toList(),
    details: (m, l10n, format) => [l10n.biItemProductDefinition],
  ),
  'items.vendor_margin': BiModuleView(
    title: (l10n) => l10n.biItemVendorTitle,
    value: biMoneyCell,
    basis: (m, l10n, locale) => switch (_kpi(m)) {
      final k? => l10n.biItemVendorBasis(k.supplierCount),
      null => '',
    },
    note: (m, l10n, locale) => _meaning(m, l10n).firstOrNull,
    counted: (m, l10n, locale) => _meaning(m, l10n).skip(1).toList(),
    details: (m, l10n, format) => [l10n.biItemVendorDefinition],
  ),
};
