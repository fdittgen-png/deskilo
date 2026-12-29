// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Saving an item of the stock from its form. A new item is one command. A change goes through the commands the
// business already has (its service, its stock settings, its sale unit, its home place), each only when its part
// changed. When one is refused after another went through, what is saved is remembered and only the rest is sent next.
import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/failure/item_column.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/item_composition.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_drafts.dart';
import '../domain/stock_registry.dart';
import '../domain/stock_service_creator.dart';
import '../domain/stock_variants.dart';
import 'stock_item_more.dart';

export 'stock_item_more.dart';

/// The parts an item is saved in, in the order they are sent.
///
/// An item with further parts goes on sale with [onSale], after everything else: nothing unfinished is ever sold.
enum StockItemPart { item, group, service, variants, settings, saleUnit, home, components, onSale }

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

  /// Whether it is offered where something is sold.
  final bool sellable;

  /// Whether it is offered where something is bought.
  final bool purchasable;

  /// The further parts of the item; null where the form does not show them, and then none of them is sent.
  final StockItemMore? more;

  /// Whether a new item is made in more than one command.
  bool get _inParts => !(more?.isEmpty ?? true);

  /// What one command makes of a new item: everything but the description and the sale unit.
  NewStockItemDraft get draft => NewStockItemDraft(
    name: name,
    priceCents: sellable ? priceCents : null, // named although the item is held back: it goes on sale at this price
    vatRateId: vatRateId,
    inventoryUnit: unit,
    barcode: barcode.isEmpty ? null : barcode,
    homeLocationId: home,
    sellable: sellable && !_inParts,
    purchasable: purchasable,
  );

  /// These values with what is stored of the item's service by now, as far as [told] says it, by column.
  StockItemValues _told(Map<String, Object?> told) => StockItemValues(
    name: told[ItemColumn.name] as String? ?? name,
    priceCents: told[ItemColumn.price] as int? ?? priceCents,
    vatRateId: told.containsKey(ItemColumn.vatRate) ? told[ItemColumn.vatRate] as String? ?? '' : vatRateId,
    description: told.containsKey(ItemColumn.description) ? told[ItemColumn.description] as String? ?? '' : description,
    unit: unit,
    barcode: barcode,
    sellable: sellable,
    purchasable: purchasable,
    saleUnit: saleUnit,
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
    if (_otherService(stored)) StockItemPart.service,
    if (_otherVariants(stored)) StockItemPart.variants,
    if (_saleLast(stored) ? _otherSettingsButSale(stored) : _otherSettings(stored) && (sellable || !stored.sellable)) StockItemPart.settings,
    if (saleUnit != stored.saleUnit) StockItemPart.saleUnit,
    if (home != stored.home) StockItemPart.home,
    if (_otherComponents(stored)) StockItemPart.components,
    if (_saleLast(stored)) StockItemPart.onSale,
  ];

  /// Whether the item goes on sale by a part of its own, the last one: whenever its form carries further parts.
  bool _saleLast(StockItemValues stored) => more != null && sellable && !stored.sellable;

  /// Whether the item goes into another group, or out of its group.
  bool _otherGroup(StockItemValues stored) => more != null && more!.groupId != stored.more?.groupId;

  /// Whether a variant was added, changed or left out.
  bool _otherVariants(StockItemValues stored) => more != null && more!.variantWords != (stored.more ?? const StockItemMore()).variantWords;

  /// Whether what the item is made of differs.
  bool _otherComponents(StockItemValues stored) => more != null && more!.componentWords != (stored.more ?? const StockItemMore()).componentWords;

  /// These values, not on sale yet.
  StockItemValues get _heldBack => StockItemValues(
    name: name, priceCents: priceCents, vatRateId: vatRateId, unit: unit, barcode: barcode, home: home,
    description: description, saleUnit: saleUnit, sellable: false, purchasable: purchasable, more: more,
  );

  /// These values with [part] as [other] has it.
  StockItemValues _with(StockItemPart part, StockItemValues other) {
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
      home: part == StockItemPart.home ? other.home : home,
    );
  }

  /// The further parts with the one [part] stored as [sent] has it.
  StockItemMore? _moreWith(StockItemPart part, StockItemMore? sent) {
    if (sent == null) return more;
    final held = more ?? const StockItemMore();
    return switch (part) {
      StockItemPart.group => held.copyWith(group: (id: sent.groupId)),
      StockItemPart.settings => held.copyWith(settings: sent),
      StockItemPart.variants => held.copyWith(variants: sent.variants),
      StockItemPart.components => held.copyWith(components: sent.components),
      _ => more,
    };
  }
}

/// Somebody else changed the stock settings of the item since the form read them, so nothing of them was saved. The
/// next save starts from [config], what is stored now.
class StockItemMoved {
  const StockItemMoved(this.settings, this.config);

  /// The item as the form had read it, and with the settings stored now.
  final ({StockItemValues before, StockItemValues now}) settings;
  final StockItemConfig config;
}

/// The code the form shows as the item's barcode: the first one of the item itself in the unit it is counted in.
StockCodeDraft? itemBarcode(StockItemConfig config) =>
    config.codes.where((c) => c.unit == null && c.variantId == null).firstOrNull;

/// One form's saves: it keeps what is stored, so that a second press sends only what is not.
///
/// The service of the item (name, price, rate, description) goes before its stock settings: where somebody else changed
/// one of these meanwhile, the press ends there and nothing of the settings is stored either. One change goes the other
/// way round: an item taken off sale is taken off first. Its settings are then stored although the name may be refused
/// after them, because an item that stays on sale by a refusal is sold, while a name that is asked about again costs
/// nothing.
class StockItemSave {
  /// For a new item leave [itemId] and [stored] out.
  StockItemSave({
    required this.services,
    required this.commands,
    required this.registry,
    required this.workspaceId,
    this.itemId,
    this._stored,
    this._config,
    this.groups,
    this.compositions,
    this._compositionRevision = 0,
  });

  final StockServiceCreator services;
  final StockConfigCommands commands;
  final StockRegistry registry;
  final String workspaceId;

  /// The item groups; null where the business has none, and then no form carries a group.
  final ItemGroups? groups;

  /// What items are made of; null where that is not used.
  final ItemCompositions? compositions;

  /// The revision of the components as they were read; 0 for none.
  int _compositionRevision;

  /// The variants as they were last sent, with the ids they had then: the same request has to say the same again.
  ({String request, List<StockVariant> variants})? _sentVariants;

  /// The item; null until a new one is made.
  String? itemId;
  StockItemValues? _stored;
  StockItemConfig? _config;

  /// The parts that went through since the form was opened.
  final List<StockItemPart> saved = [];

  /// What somebody else had changed when the last save was refused for it; null when it was not, or could not be read.
  StockItemMoved? moved;

  /// The new item as it was sent, while it is not known to be made.
  ({StockItemValues values, String request, bool mayBeMade})? _sent;

  /// The request each part was last sent under, with what it said: the same words again are the same request.
  final Map<StockItemPart, ({Object? said, String request})> _requests = {};

  /// The parts of [values] that are not stored yet, the one a save stopped at first.
  List<StockItemPart> open(StockItemValues values) => switch (_stored) {
    final stored? => values.changedFrom(stored),
    null => const [StockItemPart.item],
  };

  /// The price stored, as far as the form knows; 0 for an item that has none.
  int get storedPrice => _stored?.priceCents ?? 0;

  /// The person was told what somebody else had stored of the item's service, [told] by column: from now on the item is
  /// changed from that, so that it counts as what they saw. Before the values of the form are read: some of them are what
  /// is stored, as the price of an item that is not sold.
  void tell(Map<String, Object?> told) => _stored = _stored?._told(told);

  /// Saves [values]. Ends when everything is stored; a refusal is thrown as it came, and [saved] and [open] then say
  /// what went through before it and what did not.
  Future<void> save(StockItemValues values) async {
    moved = null;
    if (itemId == null) await _make(values);
    // asked again after each part: a group writes some of the settings itself, and what it wrote is not sent once more
    for (var left = values.changedFrom(_stored!); left.isNotEmpty; left = values.changedFrom(_stored!)) {
      final part = left.first;
      // held back until its last part, whatever else is sent before
      final sending = part == StockItemPart.settings && values._saleLast(_stored!) ? values._heldBack : values;
      try {
        await _send(part, sending);
      } on StockConfigStale {
        _requests.remove(part);
        moved = await _readMoved();
        rethrow;
      } on StockConfigFailure {
        // a refusal is an answer: the next try is a new request
        _requests.remove(part);
        rethrow;
      }
      _stored = _stored!._with(part, sending);
      if (part == StockItemPart.group) await _afterGroup();
      if (!saved.contains(part)) saved.add(part);
    }
  }

  /// Reads what the group wrote into the item. Without an answer the settings of the form are simply sent.
  Future<void> _afterGroup() async {
    final config = await guardRead<StockItemConfig?>(
      domain: 'stock',
      message: 'the settings of an item were not read after its group changed',
      read: () => commands.item(workspaceId, itemId!),
      fallback: (_) => null,
    );
    if (config == null) return;
    _config = config;
    _stored = _withSettings(_stored!, config);
  }

  /// What somebody else made of the settings, read again and from now on what the item is changed from; null when they
  /// cannot be read, and then the next save is refused as this one was.
  Future<StockItemMoved?> _readMoved() async {
    final config = await guardRead<StockItemConfig?>(
      domain: 'stock',
      message: 'the changed settings of an item could not be read again',
      read: () => commands.item(workspaceId, itemId!),
      fallback: (_) => null,
    );
    if (config == null) return null;
    final before = _stored!;
    final now = _withSettings(before, config);
    _config = config;
    _stored = now;
    return StockItemMoved((before: before, now: now), config);
  }

  /// [values] with the unit, the barcode, the sale unit and whether it is sold and bought as [config] has them.
  static StockItemValues _withSettings(StockItemValues values, StockItemConfig config) => StockItemValues(
    name: values.name,
    priceCents: values.priceCents,
    vatRateId: values.vatRateId,
    unit: config.inventoryUnit,
    barcode: itemBarcode(config)?.code ?? '',
    home: values.home,
    description: values.description,
    saleUnit: config.ownSale?.unit ?? '',
    sellable: config.sellable,
    purchasable: config.purchasable,
    more: values.more?.copyWith(settings: StockItemMore.of(config, barcode: itemBarcode(config))),
  );

  /// Makes the item. After an answer that got lost the first words are sent again under their own request, so nothing
  /// is made twice; what was typed since then is a change of the item, sent after it.
  Future<void> _make(StockItemValues values) async {
    final before = _sent;
    final again = before != null && (before.mayBeMade || _same(before.values, values));
    final sent = again ? before : (values: values, request: newRequestId(), mayBeMade: false);
    _sent = sent;
    try {
      itemId = (await commands.createItem(workspaceId, sent.values.draft, sent.request)).id;
    } on StockConfigFailure {
      _sent = null;
      rethrow;
    } catch (e, st) {
      _sent = (values: sent.values, request: sent.request, mayBeMade: writeMayBeSaved(e));
      Error.throwWithStackTrace(e, st);
    }
    final made = sent.values;
    _stored = StockItemValues(
      name: made.name,
      priceCents: made.priceCents,
      vatRateId: made.vatRateId,
      unit: made.unit,
      barcode: made.barcode,
      home: made.home,
      sellable: made.draft.sellable,
      purchasable: made.purchasable,
      more: made.more == null ? null : const StockItemMore(),
    );
    saved.add(StockItemPart.item);
  }

  /// Whether [a] and [b] make the same new item.
  bool _same(StockItemValues a, StockItemValues b) => '${a.draft.toJson()}' == '${b.draft.toJson()}';

  /// The request [part] is sent under: the one of before while it says the same.
  String _request(StockItemPart part, Object? said) {
    final before = _requests[part];
    if (before != null && before.said == said) return before.request;
    final request = newRequestId();
    _requests[part] = (said: said, request: request);
    return request;
  }

  /// Sends one changed part of [values].
  Future<void> _send(StockItemPart part, StockItemValues values) async {
    final item = itemId!;
    final stored = _stored!;
    switch (part) {
      case StockItemPart.item:
        break;
      case StockItemPart.service:
        await services.change(
          item,
          StockServiceChange(
            name: values.name == stored.name ? null : values.name,
            priceCents: values.priceCents == stored.priceCents ? null : values.priceCents,
            vatRateId: values.vatRateId == stored.vatRateId ? null : values.vatRateId,
            description: values.description == stored.description ? null : values.description,
          ),
          seen: (name: stored.name, priceCents: stored.priceCents, vatRateId: stored.vatRateId ?? '', description: stored.description),
        );
      case StockItemPart.settings || StockItemPart.onSale:
        final config = await _settings(item);
        await commands.saveItem(workspaceId, _changed(config, values), _request(part, (values.unit, values.barcode, values.sellable, values.purchasable, values.more?.settingsWords)));
        _config = null; // its revision has moved: read again before the next command that names it
      case StockItemPart.group:
        final to = values.more!.groupId;
        final config = await _settings(item);
        await _port(groups).assign(workspaceId, requestId: _request(part, to), itemId: item, expectedRevision: config.revision, groupId: to);
        _config = null;
      case StockItemPart.variants:
        final config = await _settings(item);
        final request = _request(part, values.more!.variantWords);
        final sent = _sentVariants;
        final variants = sent != null && sent.request == request ? sent.variants : await _named(item, values.more!.variants);
        _sentVariants = (request: request, variants: variants);
        await commands.saveVariants(workspaceId, item, variants: variants, expectedRevision: config.revision, requestId: request);
        _config = null;
      case StockItemPart.components:
        final parts = values.more!.components;
        _compositionRevision = await _port(compositions).save(
          workspaceId,
          itemId: item,
          variantId: null,
          expectedRevision: _compositionRevision,
          requestId: _request(part, values.more!.componentWords),
          parts: parts,
        );
      case StockItemPart.saleUnit:
        final config = await _settings(item);
        final unit = values.saleUnit;
        await commands.saveItemUnits(
          workspaceId,
          itemId: item,
          expectedRevision: config.revision,
          requestId: _request(part, unit),
          change: ItemUnitsChange(sale: UnitChange.to(unit.isEmpty ? null : OwnUnit(unit: unit))),
        );
        _config = null;
      case StockItemPart.home:
        await registry.setHome(workspaceId, itemId: item, variantId: null, placeId: values.home, requestId: _request(part, values.home));
    }
  }

  /// [port], which a form that carries its part was given.
  T _port<T>(T? port) => port ?? (throw StateError('the form carries a part whose port it was not given'));

  /// [variants] with the ids of those that are stored already, so that a later change does not make them a second time.
  Future<List<StockVariant>> _named(String item, List<StockVariant> variants) async {
    if (!variants.any((v) => v.id == null)) return variants;
    final ids = {for (final v in await commands.variants(workspaceId, item)) variantKey(v): v.id};
    return [
      for (final v in variants)
        if (v.id != null) v else StockVariant(id: ids[variantKey(v)], values: v.values, priceCents: v.priceCents, active: v.active, label: v.label),
    ];
  }

  /// The item's stock settings, read once per revision.
  Future<StockItemConfig> _settings(String item) async =>
      _config ??= await commands.item(workspaceId, item) ?? (throw StateError('the settings of the item are not there'));

  /// [config] with the unit, the barcode and the two switches of [values]; every other setting, unit and code as it is stored.
  StockItemConfig _changed(StockItemConfig config, StockItemValues values) {
    final held = itemBarcode(config), more = values.more;
    return StockItemConfig(
      itemId: config.itemId,
      revision: config.revision,
      stockable: config.stockable,
      purchasable: values.purchasable,
      sellable: values.sellable,
      inventoryUnit: values.unit,
      tracking: more?.tracking ?? config.tracking,
      shelfLifeDays: more == null ? config.shelfLifeDays : more.shelfLifeDays,
      units: more?.units ?? config.units,
      codes: [
        if (more != null) ...[
          if (values.barcode.isNotEmpty)
            if (held == null) StockCodeDraft(code: values.barcode, kind: 'own') else _code(values.barcode, held),
          ...more.codes,
        ] else for (final c in config.codes)
          if (!identical(c, held)) c else if (values.barcode.isNotEmpty) _code(values.barcode, held!),
        if (more == null && held == null && values.barcode.isNotEmpty) StockCodeDraft(code: values.barcode, kind: 'own'),
      ],
    );
  }

  /// [code] in the place of [held]: a code changed by hand is the business's own, one left alone keeps its kind.
  StockCodeDraft _code(String code, StockCodeDraft held) => code == held.code ? held : StockCodeDraft(code: code, kind: 'own');
}

/// Reads the stock settings and the home place of an item for its form; null when the item cannot be seen.
Future<({StockItemConfig config, String? home})?> readItemStock(StockConfigCommands commands, String workspaceId, String itemId) async {
  final config = await commands.item(workspaceId, itemId);
  if (config == null) return null;
  return (config: config, home: (await commands.homes(workspaceId, [itemId])).items[itemId]);
}
