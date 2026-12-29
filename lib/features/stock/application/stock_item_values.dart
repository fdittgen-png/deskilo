// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of an item holds, and in which parts it is sent: what differs from what is stored, in the order that never
// leaves an unfinished item on sale.
import '../../../core/failure/item_column.dart';
import '../domain/stock_drafts.dart';
import 'stock_item_more.dart';

/// The parts an item is saved in, in the order they are sent.
///
/// An item with further parts goes on sale with [onSale], after everything else: nothing unfinished is ever sold. When it is
/// [reorder]ed comes after that, because it takes nothing from the sale.
enum StockItemPart { item, group, groupValues, service, variants, settings, saleUnit, purchaseUnit, home, components, onSale, reorder }

/// What the form of an item holds, as it is saved.
class StockItemValues {
  const StockItemValues({
    required this.name,
    required this.priceCents,
    required this.vatRateId,
    required this.unit,
    this.barcode = '',
    this.home,
    this.description = '',
    this.saleUnit = '',
    this.purchaseUnit = '',
    this.sellable = true,
    this.purchasable = true,
    this.more,
  });

  final String name;

  /// With its VAT, in minor units. An item that is not sold keeps the one it had, unseen; 0 for one that never had any.
  final int priceCents;

  /// Null while no rate is asked for: the item then takes the business's standard rate.
  final String? vatRateId;

  /// The unit the stock is counted in.
  final String unit;
  final String barcode;

  /// The home place; null for none.
  final String? home;
  final String description;

  /// The unit it is sold in by its own choice; empty while it follows its group's or the unit it is counted in.
  final String saleUnit;

  /// The unit it is bought in by its own choice; empty while it follows its group's or the unit it is counted in.
  final String purchaseUnit;

  /// Whether it is offered where something is sold.
  final bool sellable;

  /// Whether it is offered where something is bought.
  final bool purchasable;

  /// The further parts of the item; null where the form does not show them, and then none of them is sent.
  final StockItemMore? more;

  /// Whether a new item is made in more than one command.
  bool get _inParts => !(more?.isEmpty ?? true);

  /// What one command makes of a new item: everything but the description and the units it is sold and bought in.
  NewStockItemDraft get draft => NewStockItemDraft(
    name: name,
    priceCents: sellable ? priceCents : null, // the server keeps it only for an item that is sold at once
    vatRateId: vatRateId,
    inventoryUnit: unit,
    barcode: barcode.isEmpty ? null : barcode,
    homeLocationId: home,
    sellable: sellable && !_inParts,
    purchasable: purchasable,
  );

  /// These values with what is stored of the item's service by now, as far as [stored] says it, by column.
  StockItemValues told(Map<String, Object?> stored) => StockItemValues(
    name: stored[ItemColumn.name] as String? ?? name,
    priceCents: stored[ItemColumn.price] as int? ?? priceCents,
    vatRateId: stored.containsKey(ItemColumn.vatRate) ? stored[ItemColumn.vatRate] as String? ?? '' : vatRateId,
    description: stored.containsKey(ItemColumn.description) ? stored[ItemColumn.description] as String? ?? '' : description,
    unit: unit,
    barcode: barcode,
    sellable: sellable,
    purchasable: purchasable,
    saleUnit: saleUnit,
    purchaseUnit: purchaseUnit,
    home: home,
    more: more,
  );

  /// Whether the service of the item (its name, price, rate or description) differs from [stored].
  bool _otherService(StockItemValues stored) =>
      name != stored.name || priceCents != stored.priceCents || vatRateId != stored.vatRateId || description != stored.description;

  /// Whether the stock settings of the item differ from [stored].
  bool _otherSettings(StockItemValues stored) => sellable != stored.sellable || _otherSettingsButSale(stored);

  /// The same, whatever they say about the sale.
  bool _otherSettingsButSale(StockItemValues stored) =>
      unit != stored.unit ||
      barcode != stored.barcode ||
      purchasable != stored.purchasable ||
      more != null && more!.settingsWords != (stored.more ?? const StockItemMore()).settingsWords;

  /// The parts in which this differs from [stored], in the order they are sent. The price goes before the settings, so
  /// that an item put on sale has its price first; one taken off sale is taken off first, whatever else changed with it.
  /// A save that stops half way so never leaves an item on sale at a price nobody meant. One with further parts to send
  /// goes on sale after all of them.
  List<StockItemPart> changedFrom(StockItemValues stored) => [
    if (stored.sellable && !sellable) StockItemPart.settings,
    if (_otherGroup(stored)) StockItemPart.group,
    if (backToGroup(stored) != null) StockItemPart.groupValues,
    if (_otherService(stored)) StockItemPart.service,
    if (_otherVariants(stored)) StockItemPart.variants,
    if (saleLast(stored) ? _otherSettingsButSale(stored) : _otherSettings(stored) && (sellable || !stored.sellable)) StockItemPart.settings,
    if (saleUnit != stored.saleUnit) StockItemPart.saleUnit,
    if (purchaseUnit != stored.purchaseUnit) StockItemPart.purchaseUnit,
    if (home != stored.home) StockItemPart.home,
    if (_otherComponents(stored)) StockItemPart.components,
    if (saleLast(stored)) StockItemPart.onSale,
    if (reorderSite(stored) != null) StockItemPart.reorder,
  ];

  /// The next site whose reorder point differs from [stored]; null when there is none.
  String? reorderSite(StockItemValues stored) => more?.reorder.entries.where((e) => stored.more?.reorder[e.key] != e.value).firstOrNull?.key;

  /// Whether the item goes on sale by a part of its own, the last one: whenever its form carries further parts.
  bool saleLast(StockItemValues stored) => more != null && sellable && !stored.sellable;

  /// Whether the item goes into another group, or out of its group.
  bool _otherGroup(StockItemValues stored) => more != null && more!.groupId != stored.more?.groupId;

  /// The next setting that goes back to the group and was not told yet; null when there is none.
  String? backToGroup(StockItemValues stored) => more?.inherited.where((p) => !(stored.more?.inherited.contains(p) ?? false)).firstOrNull;

  /// Whether a variant was added, changed or left out.
  bool _otherVariants(StockItemValues stored) => more != null && more!.variantWords != (stored.more ?? const StockItemMore()).variantWords;

  /// Whether what the item is made of differs.
  bool _otherComponents(StockItemValues stored) => more != null && more!.componentWords != (stored.more ?? const StockItemMore()).componentWords;

  /// These values, not on sale yet.
  StockItemValues get heldBack => _copy(sellable: false, more: more);

  /// These values with [more] as their further parts.
  StockItemValues withMore(StockItemMore more) => _copy(sellable: sellable, more: more);

  /// These values with another word about the sale and other further parts.
  StockItemValues _copy({required bool sellable, required StockItemMore? more}) => StockItemValues(
    name: name, priceCents: priceCents, vatRateId: vatRateId, unit: unit, barcode: barcode, home: home,
    description: description, saleUnit: saleUnit, purchaseUnit: purchaseUnit, sellable: sellable, purchasable: purchasable, more: more,
  );

  /// These values with [part] as [other] has it.
  StockItemValues withPart(StockItemPart part, StockItemValues other) {
    final service = part == StockItemPart.service ? other : this;
    final settings = part == StockItemPart.settings ? other : this;
    return StockItemValues(
      name: service.name,
      priceCents: service.priceCents,
      vatRateId: service.vatRateId,
      description: service.description,
      unit: settings.unit,
      barcode: settings.barcode,
      sellable: part == StockItemPart.onSale ? other.sellable : settings.sellable,
      purchasable: settings.purchasable,
      more: _moreWith(part, other.more),
      saleUnit: part == StockItemPart.saleUnit ? other.saleUnit : saleUnit,
      purchaseUnit: part == StockItemPart.purchaseUnit ? other.purchaseUnit : purchaseUnit,
      home: part == StockItemPart.home ? other.home : home,
    );
  }

  /// The further parts with the one [part] stored as [sent] has it.
  StockItemMore? _moreWith(StockItemPart part, StockItemMore? sent) {
    if (sent == null) return more;
    final held = more ?? const StockItemMore();
    return switch (part) {
      StockItemPart.group => held.copyWith(group: (id: sent.groupId)),
      StockItemPart.groupValues => held.copyWith(inherited: {...held.inherited, ?sent.inherited.where((p) => !held.inherited.contains(p)).firstOrNull}),
      StockItemPart.settings => held.copyWith(settings: sent),
      StockItemPart.variants => held.copyWith(variants: sent.variants),
      StockItemPart.components => held.copyWith(components: sent.components),
      StockItemPart.reorder => held.copyWith(reorder: {...held.reorder, for (final e in [?sent.reorder.entries.where((e) => held.reorder[e.key] != e.value).firstOrNull]) e.key: e.value}),
      _ => more,
    };
  }
}
