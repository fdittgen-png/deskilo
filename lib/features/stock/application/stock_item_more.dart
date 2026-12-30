// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an item holds beyond its name, price, unit, barcode and place: its group, how its goods are told apart, its packs,
// its further codes, its variants and what it is made of. The form of an item carries it as one value, so that its save
// can tell which of these parts changed.
import 'dart:convert';

import '../domain/item_composition.dart';
import '../domain/stock_config.dart';
import '../domain/stock_variants.dart';
import 'stock_item_reorder.dart';

export 'stock_item_reorder.dart';

/// The further parts of an item as its form holds them.
class StockItemMore {
  const StockItemMore({
    this.groupId,
    this.inherited = const {},
    this.stockable = true,
    this.tracking = 'none',
    this.shelfLifeDays,
    this.units = const [],
    this.codes = const [],
    this.variants = const [],
    this.components = const [],
    this.reorder = const {},
  });

  /// The parts of a stored item: its settings as [config] has them, without the code the form shows as its barcode.
  StockItemMore.of(StockItemConfig config, {this.groupId, this.inherited = const {}, this.variants = const [], this.components = const [], this.reorder = const {}, StockCodeDraft? barcode})
    : stockable = config.stockable,
      tracking = config.tracking,
      shelfLifeDays = config.shelfLifeDays,
      units = config.units,
      codes = [for (final c in config.codes) if (c.variantId == null && !identical(c, barcode)) c];

  final String? groupId;

  /// The settings given back to the group since the form was opened, by their name: each is told to the server.
  final Set<String> inherited;

  /// Whether stock is kept of it.
  final bool stockable;
  final String tracking;
  final int? shelfLifeDays;
  final List<StockUnitDraft> units;

  /// The codes of the item beside the barcode, each with the unit it names; those of its variants stand at [variants].
  final List<StockCodeDraft> codes;
  final List<StockVariant> variants;
  final List<CompositionPartDraft> components;

  /// When it is ordered again, by site. A new item is made without: it goes on sale also while this is not stored.
  final Map<String, StockReorderValues> reorder;

  /// What the settings command says of these parts, as one text to compare.
  String get settingsWords => jsonEncode([
    if (!stockable) 'no stock',
    tracking,
    shelfLifeDays,
    for (final u in units) [u.unit, u.factorNum, u.factorDen, u.defaultPurchase, u.defaultSale, u.priceCents],
    for (final c in codes) [c.code, c.kind, c.unit, c.variantId],
  ]);

  /// The variants as one text to compare. A new one is known by its values: the id it got meanwhile makes no difference.
  String get variantWords => jsonEncode([
    for (final v in variants) [variantKey(v), v.priceCents, v.active, for (final c in v.codes ?? const <StockCodeDraft>[]) [c.code, c.kind, c.unit]], // empty-ok: codes that were not read are not sent either
  ]);

  /// The components as one text to compare.
  String get componentWords => jsonEncode([for (final c in components) c.toJson()]);

  /// Whether there is any further part: an item without one is made in one command.
  bool get isEmpty => groupId == null && settingsWords == const StockItemMore().settingsWords && variants.isEmpty && components.isEmpty;

  /// These parts with some of them as given.
  StockItemMore copyWith({({String? id})? group, Set<String>? inherited, StockItemMore? settings, List<StockVariant>? variants, List<CompositionPartDraft>? components, Map<String, StockReorderValues>? reorder}) => StockItemMore(
    groupId: group == null ? groupId : group.id,
    inherited: inherited ?? this.inherited,
    stockable: (settings ?? this).stockable,
    tracking: (settings ?? this).tracking,
    shelfLifeDays: (settings ?? this).shelfLifeDays,
    units: (settings ?? this).units,
    codes: (settings ?? this).codes,
    variants: variants ?? this.variants,
    components: components ?? this.components,
    reorder: reorder ?? this.reorder,
  );
}

/// What names the variant [v] among those of its item: its value of each dimension, in one order.
String variantKey(StockVariant v) => ([for (final e in v.values.entries) '${e.key}=${e.value}']..sort()).join('&');

/// The components of [read] as a form sends them; none where nothing is stored.
List<CompositionPartDraft> componentDrafts(ItemComposition? read) => [
  for (final p in read?.parts ?? const <CompositionPart>[])
    CompositionPartDraft(itemId: p.itemId, variantId: p.variantId, quantity: p.quantity, unit: p.unit, wastePercent: p.wastePercent),
];
