// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Saving an item of the stock from its form. A new item is one command. A change goes through the commands the
// business already has (its service, its stock settings, its sale unit, its home place), each only when its part
// changed. When one is refused after another went through, what is saved is remembered and only the rest is sent next.
import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/failure/item_column.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_drafts.dart';
import '../domain/stock_registry.dart';
import '../domain/stock_service_creator.dart';

/// The parts an item is saved in, in the order they are sent.
enum StockItemPart { item, service, settings, saleUnit, home }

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

  /// What one command makes of a new item: everything but the description and the sale unit.
  NewStockItemDraft get draft => NewStockItemDraft(
    name: name,
    priceCents: sellable ? priceCents : null,
    vatRateId: vatRateId,
    inventoryUnit: unit,
    barcode: barcode.isEmpty ? null : barcode,
    homeLocationId: home,
    sellable: sellable,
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
  );

  /// Whether the service of the item (its name, price, rate or description) differs from [stored].
  bool _otherService(StockItemValues stored) =>
      name != stored.name || priceCents != stored.priceCents || vatRateId != stored.vatRateId || description != stored.description;

  /// Whether the stock settings of the item differ from [stored].
  bool _otherSettings(StockItemValues stored) =>
      unit != stored.unit || barcode != stored.barcode || sellable != stored.sellable || purchasable != stored.purchasable;

  /// The parts in which this differs from [stored], in the order they are sent. The price goes before the settings, so
  /// that an item put on sale has its price first; one taken off sale is taken off first, whatever else changed with it.
  /// A save that stops half way so never leaves an item on sale at a price nobody meant.
  List<StockItemPart> changedFrom(StockItemValues stored) => [
    if (stored.sellable && !sellable) StockItemPart.settings,
    if (_otherService(stored)) StockItemPart.service,
    if (_otherSettings(stored) && (sellable || !stored.sellable)) StockItemPart.settings,
    if (saleUnit != stored.saleUnit) StockItemPart.saleUnit,
    if (home != stored.home) StockItemPart.home,
  ];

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
      sellable: settings.sellable,
      purchasable: settings.purchasable,
      saleUnit: part == StockItemPart.saleUnit ? other.saleUnit : saleUnit,
      home: part == StockItemPart.home ? other.home : home,
    );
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
  });

  final StockServiceCreator services;
  final StockConfigCommands commands;
  final StockRegistry registry;
  final String workspaceId;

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
    for (final part in values.changedFrom(_stored!)) {
      try {
        await _send(part, values);
      } on StockConfigStale {
        _requests.remove(part);
        moved = await _readMoved();
        rethrow;
      } on StockConfigFailure {
        // a refusal is an answer: the next try is a new request
        _requests.remove(part);
        rethrow;
      }
      _stored = _stored!._with(part, values);
      if (!saved.contains(part)) saved.add(part);
    }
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
      sellable: made.sellable,
      purchasable: made.purchasable,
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
      case StockItemPart.settings:
        final config = await _settings(item);
        await commands.saveItem(workspaceId, _changed(config, values), _request(part, (values.unit, values.barcode, values.sellable, values.purchasable)));
        _config = null; // its revision has moved: read again before the next command that names it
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

  /// The item's stock settings, read once per revision.
  Future<StockItemConfig> _settings(String item) async =>
      _config ??= await commands.item(workspaceId, item) ?? (throw StateError('the settings of the item are not there'));

  /// [config] with the unit, the barcode and the two switches of [values]; every other setting, unit and code as it is stored.
  StockItemConfig _changed(StockItemConfig config, StockItemValues values) {
    final held = itemBarcode(config);
    return StockItemConfig(
      itemId: config.itemId,
      revision: config.revision,
      stockable: config.stockable,
      purchasable: values.purchasable,
      sellable: values.sellable,
      inventoryUnit: values.unit,
      tracking: config.tracking,
      shelfLifeDays: config.shelfLifeDays,
      units: config.units,
      codes: [
        for (final c in config.codes)
          if (!identical(c, held)) c else if (values.barcode.isNotEmpty) _code(values.barcode, held!),
        if (held == null && values.barcode.isNotEmpty) StockCodeDraft(code: values.barcode, kind: 'own'),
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
