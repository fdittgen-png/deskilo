// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the item of the form for goods costs, and the price the form proposes from it: with the margin of its group, the VAT and
// the rounding. It fills the price field only while nobody typed a price there. The example of the form asks here for the cost
// too, also where the business has no groups.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/widgets.dart';

import '../../../core/format/amount_input.dart';
import '../../../core/i18n/app_format.dart';
import '../domain/item_groups.dart';
import '../domain/price_proposal.dart';
import '../domain/stock_config.dart';
import '../domain/stock_variants.dart' show SupplierItemMapping;
import '../domain/unit_conversions.dart';
import '../domain/workspace_units.dart';
import 'stock_item_form_setup.dart' show StockFormRead;
import 'stock_item_group_draft.dart';

/// What the proposal reads of the form around it: the unit the stock is counted in, the VAT rate it is sold at, 0 where none is
/// charged and null while it is not known, and what a rate of the business is in percent, null for one it does not know.
typedef StockItemPriceInput = ({String Function() unit, num? Function() vatPercent, num? Function(String rate) percentOf});

/// What the item of one open form costs, and its proposed price.
class StockItemPriceDraft {
  StockItemPriceDraft(this.group, this.price, this.input, {required this.currency, required this.format, required this.units, required this.chargesVat, this.config, this.costs, this.settings})
    : _typed = price.text.isNotEmpty;

  /// The group of the item; null where the business has none, and then no price is proposed.
  final StockItemGroupDraft? group;

  /// What suppliers sell the stored item for; null for a new item and for whoever may not see it.
  final StockFormRead<SupplierItemMapping>? costs;

  /// The settings in force of the stored item; null for a new one.
  final StockFormRead<ItemEffective>? settings;

  /// The price field of the form.
  final TextEditingController price;
  final StockItemPriceInput input;
  final String currency;
  final AppFormat format;

  /// The units of the business, whose sizes turn a buying price into the price of one.
  final List<WorkspaceUnit> units;

  /// Whether the business charges VAT today, and so gets back what it pays; else that VAT is a part of the cost.
  final bool chargesVat;

  /// The stock settings of the stored item; null for a new one.
  final StockItemConfig? config;

  /// What the person types as the cost; it is never saved.
  final cost = TextEditingController();

  /// Whether the price in the field is the person's or the item's own: then no proposal goes over it.
  bool _typed;

  /// The margin of the group in hundredths of a percent; null without one, and for whoever may not see it.
  int? get marginBps => group?.setup.mayPrices ?? false ? (group!.given(ItemGroupParam.targetMargin.wire)?.value as num?)?.toInt() : null;

  /// The rounding of the group; null where it names none.
  String? get rounding => group?.given(ItemGroupParam.priceRounding.wire)?.value as String?;

  /// The active buying prices the app knows of the stored item.
  List<SupplierItemMapping> get _known => [
    for (final m in costs?.value ?? const <SupplierItemMapping>[]) // empty-ok: the form says itself that they were not read
      if (m.active && m.terms.netPriceCents != null) m,
  ];

  /// Whether the item has more than one buying price, so that the person has to say which one counts.
  bool get several => _known.length > 1;

  /// The one buying price of the stored item, for the unit it is counted in; null without exactly one, for the price of a size,
  /// in another currency, for a pack nobody said the content of, where the unit it is bought in could not be read, and where a
  /// business that gets no VAT back does not know the rate of the article.
  ItemCost? get known {
    final m = _known.length == 1 ? _known.single : null;
    final stored = config?.inventoryUnit;
    if (m == null || stored == null || settings?.error != null || m.variantId != null || m.terms.priceCurrency?.toUpperCase() != currency.toUpperCase()) return null;
    final unit = input.unit();
    final followed = _followedUnit;
    final factor = unitFactor(
      // an article without a unit is bought in the one the item itself is bought in
      from: m.purchaseUnit ?? followed?.unit ?? stored,
      to: unit,
      inventoryUnit: unit,
      // the content of a pack is said in the unit that is stored
      itemUnits: unit == stored ? [...config!.units, ?followed] : const [],
      general: linkedConversions(units),
    );
    if (factor == null) return null;
    final net = (minor: m.terms.netPriceCents!, num: factor.num, den: factor.den);
    return chargesVat ? net : costWithVat(net, _boughtPercent);
  }

  /// The VAT the stored item is bought with, in percent: its own rate, else that of the group chosen, else the one it follows
  /// without a group. Null where none is named, and for a rate the business does not know.
  num? get _boughtPercent {
    final stored = settings?.value?.firstOrNull?.params[groupParamPurchaseVat], group = this.group;
    final ownOrBusiness = stored == null || const {'group', 'subgroup'}.contains(stored.source) ? null : stored.value;
    // without groups nothing in the form can change what the stored item follows
    final rate = group == null ? stored?.value : stored?.own ?? false ? ownOrBusiness : group.given(groupParamPurchaseVat)?.value ?? ownOrBusiness;
    return rate is String ? input.percentOf(rate) : null;
  }

  /// The unit the stored item is bought in, its own or its group's, with its content; null where neither names one.
  StockUnitDraft? get _followedUnit {
    Object? of(String parameter) => settings?.value?.firstOrNull?.params[parameter]?.value;
    final (unit, num, den) = (of(groupParamPurchaseUnit), of(groupParamPurchaseFactorNum), of(groupParamPurchaseFactorDen));
    return unit is String && num is int && den is int ? StockUnitDraft(unit: unit, factorNum: num, factorDen: den) : null;
  }

  /// What the item costs: the buying price the app knows, else what was typed; null for neither. The cost is asked for only
  /// where a margin needs it, so what was typed before the group was changed counts no more.
  ItemCost? get basis {
    if (known case final known?) return known;
    final typed = marginBps == null || cost.text.trim().isEmpty ? null : format.readAmount(cost.text, currency: currency, allowNegative: false).minor;
    return typed == null ? null : (minor: typed, num: 1, den: 1);
  }

  /// The price proposed; null while something it needs is not known.
  int? get proposal {
    final (margin, basis, vat) = (marginBps, this.basis, input.vatPercent());
    if (margin == null || basis == null || vat == null) return null;
    return proposedPriceMinor(cost: basis, marginBps: margin, vatPercent: vat, rounding: rounding, minorPerMajor: Currencies.minorPerMajor(currency));
  }

  /// The person typed in the price field: from now on it is theirs, also when they emptied it.
  void typed() => _typed = true;

  /// Whether the proposal can be taken in the place of what stands in the field.
  bool get differs => proposal != null && format.readAmount(price.text, currency: currency, allowNegative: false).minor != proposal;

  /// Puts the proposal into the field while the price there is nobody's own; it leaves with what it was worked out from.
  void sync() {
    if (_typed) return;
    final proposal = this.proposal;
    final text = proposal == null ? '' : amountInputText(proposal, currency: currency, locale: format.locale);
    if (price.text != text) price.text = text;
  }

  /// Takes the proposal in the place of the price that stands there; it follows the cost and the group again.
  void take() {
    _typed = false;
    sync();
  }

  /// Lets the field of the cost go.
  void dispose() => cost.dispose();
}
