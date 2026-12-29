// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4361 (G12) -- the words of item groups: a parameter's name, a value as a person reads it, a group in one line,
// and why an item was skipped. What a refused command says is the stock's one wording (stock_config_text.dart).
import '../../../core/i18n/rate_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/item_groups.dart';
import '../domain/purchase_factor.dart';
import 'item_group_units.dart';
import 'label_format_field.dart';

/// The names of the till's parameters of an item group, as the server keeps them.
const groupParamCategory = 'till_category';
const groupParamColour = 'quick_key_colour';
const groupParamDepositItem = 'deposit_item_id';
const groupParamDepositMinor = 'deposit_minor';

String itemGroupParamLabel(AppLocalizations l10n, String param) => switch (ItemGroupParam.of(param)) {
  ItemGroupParam.tracking => l10n.stockEditTracking,
  ItemGroupParam.shelfLifeDays => l10n.stockEditShelfLife,
  ItemGroupParam.tagMode => l10n.itemGroupTagMode,
  ItemGroupParam.inventoryUnit => l10n.stockEditInventoryUnit,
  ItemGroupParam.countEveryDays => l10n.itemGroupCountEvery,
  ItemGroupParam.minAge => l10n.itemGroupMinAge,
  ItemGroupParam.soldByWeight => l10n.itemGroupSoldByWeight,
  ItemGroupParam.tillShowsStock => l10n.itemGroupTillShowsStock,
  ItemGroupParam.tillCategory => l10n.itemGroupTillCategory,
  ItemGroupParam.quickKeyColour => l10n.itemGroupKeyColour,
  ItemGroupParam.depositItem => l10n.itemGroupDepositItem,
  ItemGroupParam.depositMinor => l10n.itemGroupDepositAmount,
  ItemGroupParam.labelTemplate => l10n.itemGroupLabelTemplate,
  ItemGroupParam.reorderPointDefault => l10n.itemGroupReorderPoint,
  ItemGroupParam.reorderQuantityDefault => l10n.itemGroupReorderQty,
  ItemGroupParam.homeZone => l10n.itemGroupHomeZone,
  ItemGroupParam.saleVat => l10n.itemGroupSaleVat,
  ItemGroupParam.purchaseVat => l10n.itemGroupPurchaseVat,
  ItemGroupParam.supplyClass => l10n.itemGroupSupply,
  ItemGroupParam.priceRounding => l10n.itemGroupRounding,
  ItemGroupParam.targetMargin => l10n.itemGroupMargin,
  ItemGroupParam.unknown => groupUnitParamLabel(l10n, param) ?? param,
};

/// A value of [param] as a person reads it; null is "not set".
String itemGroupValueText(AppLocalizations l10n, String param, Object? value) {
  if (value == null) return l10n.itemGroupNotSet;
  return switch (ItemGroupParam.of(param)) {
    ItemGroupParam.tracking => switch (ItemTracking.of(value)) {
      ItemTracking.lot => l10n.stockEditTrackingLot,
      ItemTracking.expiry => l10n.stockEditTrackingExpiry,
      ItemTracking.serial => l10n.itemGroupTrackingSerial,
      ItemTracking.none || ItemTracking.unknown => l10n.stockEditTrackingNone,
    },
    ItemGroupParam.tagMode => switch (ItemTagMode.of(value)) {
      ItemTagMode.perBatch => l10n.itemGroupTagBatch,
      ItemTagMode.perUnit => l10n.itemGroupTagUnit,
      ItemTagMode.unknown => l10n.itemGroupTagNone,
    },
    ItemGroupParam.soldByWeight || ItemGroupParam.tillShowsStock => value == true ? l10n.itemGroupYes : l10n.itemGroupNo,
    ItemGroupParam.supplyClass => switch (ItemSupplyClass.of(value)) {
      ItemSupplyClass.property => l10n.itemGroupSupplyProperty,
      ItemSupplyClass.general => l10n.itemGroupSupplyGeneral,
    },
    ItemGroupParam.priceRounding => value == itemPriceRoundingNone ? l10n.itemGroupRoundingNone : '$value',
    ItemGroupParam.targetMargin => ratePercentText((value as num) / 100, locale: l10n.localeName),
    ItemGroupParam.saleVat || ItemGroupParam.purchaseVat || ItemGroupParam.homeZone || ItemGroupParam.depositItem =>
      l10n.itemGroupSet,
    ItemGroupParam.labelTemplate => labelFormatText(l10n, value),
    _ => '$value',
  };
}

/// A group's own settings in one line.
String itemGroupSummary(AppLocalizations l10n, ItemGroup g) => [
  for (final p in itemGroupEditable)
    if (g.params[p] != null) l10n.labelWithValue(itemGroupParamLabel(l10n, p), itemGroupValueText(l10n, p, g.params[p])),
  for (final p in [...itemGroupUnits, ...itemGroupProposals])
    // the factor is one number: its numerator speaks for the pair
    if (g.params[p] != null && p != groupParamPurchaseFactorDen && p != groupParamSaleFactorDen) l10n.labelWithValue(itemGroupParamLabel(l10n, p), _proposalText(l10n, g, p)),
].join(' · ');

/// A proposal of [g] as a person reads it: the factor as one number or a fraction, the home zone as set.
String _proposalText(AppLocalizations l10n, ItemGroup g, String p) => switch (p) {
  groupParamPurchaseFactorNum => purchaseFactorText((g.params[p]! as num).toInt(), ((g.params[groupParamPurchaseFactorDen] ?? 1) as num).toInt()),
  groupParamSaleFactorNum => purchaseFactorText((g.params[p]! as num).toInt(), ((g.params[groupParamSaleFactorDen] ?? 1) as num).toInt()),
  _ => switch (ItemGroupParam.of(p)) {
    ItemGroupParam.homeZone || ItemGroupParam.targetMargin || ItemGroupParam.priceRounding => itemGroupValueText(l10n, p, g.params[p]),
    _ => '${g.params[p]}',
  },
};

/// What a skipped item's reason says.
String itemGroupReasonText(AppLocalizations l10n, String reason) => switch (ItemGroupSkipReason.of(reason)) {
  ItemGroupSkipReason.hasMovements => l10n.itemGroupReasonHasMovements,
  ItemGroupSkipReason.tagsNeedSerial => l10n.itemGroupReasonTagPerPiece,
  ItemGroupSkipReason.otherDimension => l10n.itemGroupReasonDimension,
  ItemGroupSkipReason.unknown => l10n.itemGroupReasonOther,
};
