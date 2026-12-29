// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is typed and chosen of the uses of an item in the form for goods: which of them are on, and the rows each one opens.
// The rows are those of the separate editors. A use switched off keeps its rows until the form is saved, so that switching
// it on again brings them back.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;

import '../../../core/i18n/app_format.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_item_save.dart';
import '../domain/group_unit_defaults.dart';
import '../domain/item_composition.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_check.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_page.dart';
import '../domain/stock_variants.dart';
import 'item_composition_draft.dart';
import 'stock_item_form_setup.dart';
import 'stock_item_settings_draft.dart';
import 'stock_variants_draft.dart';

/// What is done with an item, beside selling and buying it.
enum StockItemUse { keep, lots, packs, variants, components }

/// What the uses of an item need: the functions that are on, and the lists their fields choose from.
class StockItemUsesSetup {
  const StockItemUsesSetup({
    required this.container,
    required this.commands,
    required this.workspaceId,
    required this.dimensions,
    required this.items,
    this.lots = false,
    this.components = false,
    this.variants,
    this.compositions,
  });

  final ProviderContainer container;
  final StockConfigCommands commands;
  final String workspaceId;

  /// Whether batches and dates are followed in this business.
  final bool lots;

  /// Whether items are made of other items in this business.
  final bool components;

  /// The sizes and colours of the business, and the items a component is chosen from: read when their use is switched on.
  final StockFormRead<StockDimension> dimensions;
  final StockFormRead<StockItem> items;

  /// What is stored of the item, read before the form opens; null for a new item.
  final StockFormRead<StockVariant>? variants;
  final StockFormRead<ItemComposition>? compositions;
}

/// The uses of one open form.
class StockItemUsesDraft {
  StockItemUsesDraft(this.setup, this.save, this.format, {required this.itemId, required this.unit, required this.unitCodes, required String currency, required StockItemConfig? config, required StockItemMore? stored})
    : stored = stored ?? const StockItemMore() {
    final from = this.stored;
    settings = ItemSettingsDraft(
      StockItemConfig(
        itemId: itemId, revision: 0, stockable: from.stockable, purchasable: true, sellable: true, inventoryUnit: unit,
        tracking: from.tracking, shelfLifeDays: from.shelfLifeDays, units: from.units, codes: from.codes, movedSince: config?.movedSince,
      ),
      groupUnits: GroupUnitDefaults.none,
      workspaceId: setup.workspaceId,
      unitCodes: {...unitCodes, for (final u in from.units) u.unit},
      lotsOn: setup.lots,
      money: (currency: currency, locale: format.locale),
    );
    _switchAsStored();
  }

  final StockItemUsesSetup setup;
  final StockItemSave save;
  final AppFormat format;
  final String itemId;
  final String unit;
  final Set<String> unitCodes;

  /// The further parts as they are stored, as far as the form knows.
  StockItemMore stored;

  /// How the item is followed, its packs and its codes.
  late final ItemSettingsDraft settings;

  /// Its sizes and colours; null until their use is on and the dimensions were read.
  VariantsDraft? variants;

  /// What it is made of; null until that use is on and the items were read.
  CompositionDraft? components;

  final Set<StockItemUse> _on = {};

  /// A line under the field of a [parameter] of the item, as where its value comes from; none while nothing is given.
  Widget? Function(BuildContext context, String parameter)? lineUnder;

  /// The uses this business has.
  List<StockItemUse> get offered => [
    for (final use in StockItemUse.values)
      if (switch (use) { StockItemUse.lots => setup.lots, StockItemUse.components => setup.components, _ => true }) use,
  ];

  /// Whether [use] is on.
  bool isOn(StockItemUse use) => _on.contains(use);

  /// Why the stored rows of [use] are not known, with the way to read them again; null when they are.
  ({Object error, Future<void> Function() read})? unread(StockItemUse use) {
    final read = switch (use) {
      StockItemUse.variants => setup.variants,
      StockItemUse.components when setup.components => setup.compositions,
      _ => null,
    };
    final error = read?.error;
    return read == null || error == null ? null : (error: error, read: () => _readStored(use));
  }

  /// Why the list the fields of [use] choose from is not there, with the way to read it again; null when it is.
  ({Object error, Future<void> Function() read})? unlisted(StockItemUse use) {
    final list = switch (use) { StockItemUse.variants => setup.dimensions, StockItemUse.components => setup.items, _ => null };
    final error = list?.error;
    return list == null || error == null ? null : (error: error, read: () => _open(use));
  }

  /// Reads what is stored of [use] again; from then on the item is changed from that.
  Future<void> _readStored(StockItemUse use) async {
    if (use == StockItemUse.variants) {
      await setup.variants!.read();
      if (setup.variants!.error != null) return;
      stored = stored.copyWith(variants: setup.variants!.value);
      save.learn(variants: setup.variants!.value);
    } else {
      await setup.compositions!.read();
      if (setup.compositions!.error != null) return;
      final made = _whole;
      stored = stored.copyWith(components: componentDrafts(made));
      if (made != null) save.learn(made: made);
    }
    await openStored();
  }

  /// What the whole item is made of, as it was read.
  ItemComposition? get _whole => setup.compositions?.value?.where((c) => c.variantId == null).firstOrNull;

  /// Whether something of [use] is stored, which switching it off takes away.
  bool holds(StockItemUse use) => switch (use) {
    StockItemUse.keep => itemId.isNotEmpty && stored.stockable,
    StockItemUse.lots => stored.tracking != 'none',
    StockItemUse.packs => stored.units.isNotEmpty || stored.codes.any((c) => c.variantId == null),
    StockItemUse.variants => stored.variants.isNotEmpty,
    StockItemUse.components => stored.components.isNotEmpty,
  };

  /// Switches the uses as the item is stored.
  void _switchAsStored() {
    _on.clear();
    for (final use in StockItemUse.values) {
      if (use == StockItemUse.keep ? stored.stockable : holds(use)) _on.add(use);
    }
  }

  /// Opens the rows of the stored uses; before the form is shown.
  Future<void> openStored() async {
    _switchAsStored();
    await Future.wait([for (final use in _on) _open(use)]);
  }

  /// Switches [use]; what it needs is read, and [refresh] draws its fields when they are there.
  void turn(StockItemUse use, {required bool on, required VoidCallback refresh}) {
    on ? _on.add(use) : _on.remove(use);
    if (use == StockItemUse.keep) settings.stockable = on;
    if (use == StockItemUse.lots && on && settings.tracking == 'none') settings.tracking = 'lot';
    if (use == StockItemUse.packs && on && settings.units.isEmpty && settings.codes.every((c) => c.variantId != null)) {
      settings.units.add(ItemPackRow(const StockUnitDraft(unit: '', factorNum: 1, factorDen: 1), settings.money));
    }
    refresh();
    if (on) unawaited(_open(use).then((_) => refresh()));
  }

  /// Makes the rows of [use] when they are not there yet.
  Future<void> _open(StockItemUse use) async {
    if (use == StockItemUse.variants && variants == null) {
      await setup.dimensions.read();
      final dimensions = setup.dimensions.value;
      if (dimensions == null || variants != null) return;
      variants = VariantsDraft(setup.commands, setup.workspaceId, null, dimensions, stored.variants, format);
      if (stored.variants.isEmpty && dimensions.any((d) => d.active)) variants!.rows.add(VariantRow(format: format));
    }
    if (use == StockItemUse.components && components == null) {
      await setup.items.read();
      final items = setup.items.value;
      if (items == null || components != null) return;
      final draft = CompositionDraft(setup.container, setup.workspaceId, (itemId: itemId, unit: unit), (variant: null, read: _whole, fallsBack: false), items, format);
      components = draft;
      await draft.start(_whole);
    }
  }

  /// The further parts a save sends. What is unknown, and what a use not offered here holds, stays as it is stored.
  StockItemMore get more {
    final typed = settings.current;
    final followed = setup.lots && (isOn(StockItemUse.lots) || holds(StockItemUse.lots));
    final sizes = isOn(StockItemUse.variants) || unread(StockItemUse.variants) != null;
    return StockItemMore(
      groupId: stored.groupId,
      stockable: isOn(StockItemUse.keep),
      tracking: !followed ? stored.tracking : isOn(StockItemUse.lots) ? typed.tracking : 'none',
      shelfLifeDays: !followed ? stored.shelfLifeDays : isOn(StockItemUse.lots) ? typed.shelfLifeDays : null,
      units: isOn(StockItemUse.packs) ? typed.units : const [],
      codes: [for (final i in _sentCodes(sizes: sizes)) typed.codes[i]],
      variants: _rowsOf(StockItemUse.variants, variants?.variants, stored.variants),
      components: setup.components ? _rowsOf(StockItemUse.components, components?.parts, stored.components) : stored.components,
    );
  }

  /// [typed] while [use] is on, what is [held] while nobody could type, else nothing.
  List<T> _rowsOf<T>(StockItemUse use, List<T>? typed, List<T> held) =>
      unread(use) != null ? held : isOn(use) ? typed ?? held : const [];

  /// The numbers of the code rows a save sends: the codes of packs with the packs, those of sizes with the sizes.
  List<int> _sentCodes({required bool sizes}) => [
    for (final (i, c) in settings.codes.indexed)
      if (c.variantId == null ? isOn(StockItemUse.packs) : sizes) i,
  ];

  /// The mistakes the rows of the uses that are on have, each under its field.
  FieldErrors validate(AppLocalizations l10n) {
    final typed = settings.validate(l10n);
    return {
      for (final e in typed.entries)
        if (isOn(e.key == 'shelf_life_days' ? StockItemUse.lots : StockItemUse.packs)) e.key: e.value,
      if (isOn(StockItemUse.variants)) ...?variants?.validate(l10n),
      if (isOn(StockItemUse.components)) ...?components?.validate(l10n),
    };
  }

  /// The use the part [part] belongs to when [field] of it was refused; null when it is none of these.
  StockItemUse? _useOf(StockItemPart part, String field) => switch (part) {
    StockItemPart.variants => StockItemUse.variants,
    StockItemPart.components => StockItemUse.components,
    StockItemPart.settings when field.startsWith('units') || field.startsWith('codes') => StockItemUse.packs,
    StockItemPart.settings when field == 'tracking' || field == 'shelf_life_days' => StockItemUse.lots,
    StockItemPart.settings when field == 'stockable' => StockItemUse.keep,
    _ => null,
  };

  /// Where the form says that [field] of [part] was refused: at its row where one is open, else beside the switch. [barcode]:
  /// the first code sent was the barcode of the form.
  String? placeOf(StockItemPart part, String field, {required bool barcode}) {
    final use = _useOf(part, field);
    if (use == null) return null;
    final code = RegExp(r'^codes\[(\d+)\]').firstMatch(field);
    if (code != null) {
      final n = int.parse(code.group(1)!) - (barcode ? 1 : 0);
      final sent = _sentCodes(sizes: isOn(StockItemUse.variants));
      if (n < 0) return null;
      if (n < sent.length && settings.codes[sent[n]].variantId == null) return stockCodeField(sent[n], 'code');
    }
    return isOn(use) && field.contains('].') && code == null ? field : refusedKey(use);
  }

  /// The name under which a refusal stands beside the switch of [use].
  static String refusedKey(StockItemUse use) => 'use.${use.name}';

  /// Somebody else changed the parts from [before] to [now]: rows nobody touched here take what is stored now, touched ones
  /// stay. Answers what is stored now of each use they changed.
  Future<List<({StockItemUse use, String now})>> takeOver(StockItemMore before, StockItemMore now) async {
    final mine = more;
    final told = <({StockItemUse use, String now})>[];
    String packs(StockItemMore m) => StockItemMore(units: m.units, codes: m.codes).settingsWords;
    stored = now;
    if ((before.tracking, before.shelfLifeDays) != (now.tracking, now.shelfLifeDays)) {
      told.add((use: StockItemUse.lots, now: now.tracking));
      if ((mine.tracking, mine.shelfLifeDays) == (before.tracking, before.shelfLifeDays)) {
        settings.tracking = now.tracking;
        settings.shelfLife.text = now.shelfLifeDays?.toString() ?? '';
        _follow(StockItemUse.lots);
      }
    }
    if (packs(before) != packs(now)) {
      told.add((use: StockItemUse.packs, now: [for (final u in now.units) '${u.unit} (${u.factorDen == 1 ? u.factorNum : '${u.factorNum}/${u.factorDen}'})', for (final c in now.codes) c.code].join(', ')));
      if (packs(mine) == packs(before)) {
        settings.takeRows(now.units, now.codes);
        _follow(StockItemUse.packs);
      }
    }
    if (before.variantWords != now.variantWords) {
      told.add((use: StockItemUse.variants, now: now.variants.map((v) => v.label).join(', ')));
      if (mine.variantWords == before.variantWords) {
        variants?.takeRows(now.variants);
        _follow(StockItemUse.variants);
        if (isOn(StockItemUse.variants)) await _open(StockItemUse.variants);
      }
    }
    if (before.componentWords != now.componentWords) {
      final items = {for (final i in setup.items.value ?? const <StockItem>[]) i.id: i.name}; // empty-ok: the number then names it
      told.add((use: StockItemUse.components, now: [for (final (n, c) in now.components.indexed) items[c.itemId] ?? '${n + 1}'].join(', ')));
    }
    return told;
  }

  /// Switches [use] as it is stored now.
  void _follow(StockItemUse use) => holds(use) ? _on.add(use) : _on.remove(use);

  /// Lets every typed row go.
  void dispose() {
    settings.dispose();
    variants?.dispose();
    components?.dispose();
  }
}
