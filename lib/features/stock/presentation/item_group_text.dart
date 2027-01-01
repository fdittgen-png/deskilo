// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4361 (G12) -- the words of item groups: a parameter's name, a value as a person reads it, a group in one line,
// and why an item was skipped. What a refused command says is the stock's one wording (stock_config_text.dart).
// A line names the setting and says its value: a unit by its word, an amount as money, a factor as one number.
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/rate_format.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/standalone/line_unit_text.dart' show lineUnitName;
import '../domain/item_groups.dart';
import '../domain/price_proposal.dart' show priceRoundingMinor;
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

/// The settings of a group that are a unit, and those that are an amount.
final _units = {ItemGroupParam.inventoryUnit.wire, groupParamPurchaseUnit, groupParamSaleUnit, groupParamReceiveUnit};
const _amounts = {groupParamSalePrice, groupParamDepositMinor};

/// A value of [param] as a person reads it; null is "not set".
String itemGroupValueText(AppLocalizations l10n, AppFormat format, String param, Object? value) {
  if (value == null) return l10n.itemGroupNotSet;
  if (_units.contains(param)) return lineUnitName(l10n, code: '$value');
  if (_amounts.contains(param)) return format.money((value as num).toInt());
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
    ItemGroupParam.priceRounding => itemGroupRoundingText(l10n, format, '$value'),
    ItemGroupParam.targetMargin => ratePercentText((value as num) / 100, locale: l10n.localeName),
    ItemGroupParam.saleVat || ItemGroupParam.purchaseVat || ItemGroupParam.homeZone || ItemGroupParam.depositItem =>
      l10n.itemGroupSet,
    ItemGroupParam.labelTemplate => labelFormatText(l10n, value),
    _ => '$value',
  };
}

/// A price rounding by its name: none, or the step as the member writes a number with two decimals; one this app does not
/// know is shown as it is.
String itemGroupRoundingText(AppLocalizations l10n, AppFormat format, String rounding) {
  if (rounding == itemPriceRoundingNone) return l10n.itemGroupRoundingNone;
  final hundredths = priceRoundingMinor(rounding, 100);
  return hundredths == null ? rounding : format.number(hundredths / 100, decimals: 2);
}

const _factorNum = '_factor_num', _factorDen = '_factor_den';

/// The setting [param] with its value, both in words, or null for the second half of a factor: a factor is one number,
/// told with its first half. [valueOf] gives the value of a setting of the same group.
String? itemGroupSettingText(AppLocalizations l10n, AppFormat format, String param, Object? Function(String param) valueOf) {
  if (param.endsWith(_factorDen)) return null;
  final value = switch (valueOf(param)) {
    final num first when param.endsWith(_factorNum) =>
      purchaseFactorText(first.toInt(), (valueOf(param.replaceFirst(_factorNum, _factorDen)) as num? ?? 1).toInt()),
    final value => itemGroupValueText(l10n, format, param, value),
  };
  return l10n.labelWithValue(itemGroupParamLabel(l10n, param), value);
}

/// A group's own settings in one line.
String itemGroupSummary(AppLocalizations l10n, AppFormat format, ItemGroup g) => [
  for (final p in [...itemGroupEditable, ...itemGroupUnits, ...itemGroupProposals])
    if (g.params[p] != null) ?itemGroupSettingText(l10n, format, p, (p) => g.params[p]),
].join(' · ');

/// What a skipped item's reason says.
String itemGroupReasonText(AppLocalizations l10n, String reason) => switch (ItemGroupSkipReason.of(reason)) {
  ItemGroupSkipReason.hasMovements => l10n.itemGroupReasonHasMovements,
  ItemGroupSkipReason.tagsNeedSerial => l10n.itemGroupReasonTagPerPiece,
  ItemGroupSkipReason.otherDimension => l10n.itemGroupReasonDimension,
  ItemGroupSkipReason.unknown => l10n.itemGroupReasonOther,
};
