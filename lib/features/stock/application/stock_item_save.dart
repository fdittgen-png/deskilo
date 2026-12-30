// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Saving an item of the stock from its form. A new item is one command. A change goes through the commands the
// business already has (its service, its stock settings, its sale unit, its home place), each only when its part
// changed. When one is refused after another went through, what is saved is remembered and only the rest is sent next.
import '../../../core/backend/sent_requests.dart';
import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/failure/item_column.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/item_composition.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_registry.dart';
import '../domain/stock_service_creator.dart';
import '../domain/stock_variants.dart';
import 'stock_item_more.dart';
import 'stock_item_values.dart';

export 'stock_item_more.dart';
export 'stock_item_values.dart';

/// Somebody else changed the stock settings of the item since the form read them, so nothing of them was saved. The
/// next save starts from [config], what is stored now.
class StockItemMoved {
  const StockItemMoved(this.settings, this.config, {this.made, this.effective});

  /// The item as the form had read it, and with the settings stored now.
  final ({StockItemValues before, StockItemValues now}) settings;
  final StockItemConfig config;

  /// What the item is made of now, with the names of its components; null for nothing, and where it was not read.
  final ItemComposition? made;

  /// The group the item is in now, with where each of its settings comes from; null where the form carries no group.
  final ItemEffective? effective;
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
    this.reorder,
  });

  final StockServiceCreator services;
  final StockConfigCommands commands;
  final StockRegistry registry;
  final String workspaceId;

  /// The item groups; null where the business has none, and then no form carries a group.
  final ItemGroups? groups;

  /// What items are made of; null where that is not used.
  final ItemCompositions? compositions;

  /// When the item is ordered again; null where that is not used.
  final StockItemReorderSave? reorder;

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

  /// What the last change of the item's service said, by column, while it is not known whether it was stored.
  Map<String, Object?>? _unanswered;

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
  void tell(Map<String, Object?> told) => _stored = _stored?.told(told);

  /// Takes in what was read of the variants, the components or the group after the form was opened: they are changed from that.
  void learn({List<StockVariant>? variants, ItemComposition? made, ({String? id})? group}) {
    final stored = _stored, more = stored?.more;
    if (stored == null || more == null) return;
    if (made != null) _compositionRevision = made.revision;
    _stored = stored.withMore(more.copyWith(group: group, variants: variants, components: made == null ? null : componentDrafts(made)));
  }

  /// Whether the item is there, is meant to be sold by [values], and is not on sale yet.
  bool waitsForSale(StockItemValues values) => values.sellable && !(_stored?.sellable ?? true);

  /// Saves [values]. Ends when everything is stored; a refusal is thrown as it came, and [saved] and [open] then say
  /// what went through before it and what did not.
  Future<void> save(StockItemValues values) async {
    moved = null;
    if (itemId == null) await _make(values);
    // asked again after each part: a group writes some of the settings itself, and what it wrote is not sent once more
    for (var left = values.changedFrom(_stored!); left.isNotEmpty; left = values.changedFrom(_stored!)) {
      final part = left.first;
      // held back until its last part, whatever else is sent before
      final sending = part == StockItemPart.settings && values.saleLast(_stored!) ? values.heldBack : values;
      try {
        // after a part that went through, a part the server stopped is not "nothing was saved"
        await (saved.isEmpty ? _send(part, sending) : afterFirstWrite(() => _send(part, sending)));
      } on StockConfigStale {
        _requests.remove(part);
        part == StockItemPart.reorder ? await readReorder() : moved = await _readMoved(part);
        rethrow;
      } on StockConfigFailure {
        // a refusal is an answer: the next try is a new request
        _requests.remove(part);
        rethrow;
      }
      _stored = _stored!.withPart(part, sending);
      if (part == StockItemPart.group || part == StockItemPart.groupValues) await _afterGroup();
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

  /// Reads the reorder points of the item again; from then on they are changed from that. False when they cannot be read, and
  /// then the next save is refused as this one was.
  Future<bool> readReorder() => guardRead<bool>(
    domain: 'stock',
    message: 'the reorder points of an item could not be read again',
    read: () async {
      await reorder!.read(workspaceId, itemId!);
      final stored = _stored, more = stored?.more;
      if (stored != null && more != null) _stored = stored.withMore(more.copyWith(reorder: reorderValuesOf(reorder!.points)));
      return true;
    },
    fallback: (_) => false,
  );

  /// What somebody else made of the settings, read again and from now on what the item is changed from; null when they
  /// cannot be read, and then the next save is refused as this one was.
  Future<StockItemMoved?> _readMoved(StockItemPart part) async {
    final whole = await _wholeNow();
    if (whole == null && part == StockItemPart.components) return null;
    final read = await guardRead<({StockItemConfig? config, List<StockVariant>? variants, ItemEffective? effective})?>(
      domain: 'stock',
      message: 'the changed settings of an item could not be read again',
      read: () async => (
        config: await commands.item(workspaceId, itemId!),
        // a variant that somebody else changed moves the revision of the item too: it is never written over unseen
        variants: _stored?.more == null ? null : await commands.variants(workspaceId, itemId!),
        // moving the item to another group moves that revision as well: the item is not moved back unseen
        effective: _stored?.more == null ? null : await groups?.effective(workspaceId, itemId!),
      ),
      fallback: (_) => null,
    );
    final config = read?.config;
    if (read == null || config == null) return null;
    final before = _stored!;
    var now = _withSettings(before, config);
    if (whole != null) _compositionRevision = whole.made?.revision ?? 0;
    if (now.more case final more?) {
      now = now.withMore(more.copyWith(group: read.effective == null ? null : (id: read.effective!.groupId), variants: read.variants, components: whole == null ? null : componentDrafts(whole.made)));
    }
    _config = config;
    _stored = now;
    return StockItemMoved((before: before, now: now), config, made: whole?.made, effective: read.effective);
  }

  /// What the whole item is made of by now; null where the form carries no components or they could not be read.
  Future<({ItemComposition? made})?> _wholeNow() async {
    final port = compositions;
    if (port == null || _stored?.more == null) return null;
    return guardRead<({ItemComposition? made})?>(
      domain: 'stock',
      message: 'the components of an item could not be read again',
      read: () async => (made: (await port.compositions(workspaceId, itemId!)).where((c) => c.variantId == null).firstOrNull),
      fallback: (_) => null,
    );
  }

  /// [values] with the unit, the barcode, the units of selling and buying and whether it is sold and bought as [config] has them.
  static StockItemValues _withSettings(StockItemValues values, StockItemConfig config) => StockItemValues(
    name: values.name,
    priceCents: values.priceCents,
    vatRateId: values.vatRateId,
    unit: config.inventoryUnit,
    barcode: itemBarcode(config)?.code ?? '',
    home: values.home,
    description: values.description,
    saleUnit: config.ownSale?.unit ?? '',
    purchaseUnit: config.ownPurchase?.unit ?? '',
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
      // an item held back is made without its price: that follows as a part of its own, before it goes on sale
      priceCents: made.draft.sellable ? made.priceCents : 0,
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
        await _changeService(item, values, stored);
      case StockItemPart.settings || StockItemPart.onSale:
        final config = await _settings(item);
        await commands.saveItem(workspaceId, _changed(config, values), _request(part, (values.unit, values.barcode, values.sellable, values.purchasable, values.more?.settingsWords)));
        _config = null; // its revision has moved: read again before the next command that names it
      case StockItemPart.group:
        final to = values.more!.groupId;
        final config = await _settings(item);
        await _port(groups).assign(workspaceId, requestId: _request(part, to), itemId: item, expectedRevision: config.revision, groupId: to);
        _config = null;
      case StockItemPart.groupValues:
        final parameter = values.backToGroup(stored)!;
        final config = await _settings(item);
        await _port(groups).setOverride(workspaceId, _request(part, parameter), (itemId: item, expectedRevision: config.revision, parameter: parameter, mode: 'inherit', value: null));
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
      case StockItemPart.saleUnit || StockItemPart.purchaseUnit:
        final config = await _settings(item);
        final selling = part == StockItemPart.saleUnit;
        final unit = selling ? values.saleUnit : values.purchaseUnit;
        final change = UnitChange.to(unit.isEmpty ? null : OwnUnit(unit: unit));
        await commands.saveItemUnits(
          workspaceId,
          itemId: item,
          expectedRevision: config.revision,
          requestId: _request(part, unit),
          change: selling ? ItemUnitsChange(sale: change) : ItemUnitsChange(purchase: change),
        );
        _config = null;
      case StockItemPart.reorder:
        final site = values.reorderSite(stored)!, said = values.more!.reorder[site]!;
        await _port(reorder).send(workspaceId, item, site, said, _request(part, (site, said, reorder!.points[site]?.revision)));
      case StockItemPart.home:
        await registry.setHome(workspaceId, itemId: item, variantId: null, placeId: values.home, requestId: _request(part, values.home));
    }
  }

  /// Sends the name, the price, the rate and the description that differ from [stored]. The change carries no request, so
  /// after a lost answer what is stored may be this form's own word: then it counts as stored and only the rest is sent.
  Future<void> _changeService(String item, StockItemValues values, StockItemValues stored) async {
    final change = StockServiceChange(
      name: values.name == stored.name ? null : values.name,
      priceCents: values.priceCents == stored.priceCents ? null : values.priceCents,
      vatRateId: values.vatRateId == stored.vatRateId ? null : values.vatRateId,
      description: values.description == stored.description ? null : values.description,
    );
    final before = _unanswered;
    _unanswered = null;
    if (change.isEmpty) return;
    try {
      await services.change(
        item,
        change,
        seen: (name: stored.name, priceCents: stored.priceCents, vatRateId: stored.vatRateId ?? '', description: stored.description),
      );
    } on StockServiceMoved catch (e, st) {
      final own = {for (final v in e.values) v.column: v.now};
      if (before == null || own.isEmpty || own.entries.any((v) => !before.containsKey(v.key) || before[v.key] != v.value)) {
        Error.throwWithStackTrace(e, st);
      }
      await _changeService(item, values, stored.told(own));
    } catch (e, st) {
      if (writeMayBeSaved(e)) _unanswered = {...?before, ..._said(change)};
      Error.throwWithStackTrace(e, st);
    }
  }

  /// What [change] says, by column.
  static Map<String, Object?> _said(StockServiceChange change) => {
    ItemColumn.name: ?change.name,
    ItemColumn.price: ?change.priceCents,
    ItemColumn.vatRate: ?change.vatRateId,
    ItemColumn.description: ?change.description,
  };

  /// [port], which a form that carries its part was given.
  T _port<T>(T? port) => port ?? (throw StateError('the form carries a part whose port it was not given'));

  /// [variants] with the ids of those that are stored already, so that a later change does not make them a second time.
  Future<List<StockVariant>> _named(String item, List<StockVariant> variants) async {
    if (!variants.any((v) => v.id == null)) return variants;
    final ids = {for (final v in await commands.variants(workspaceId, item)) variantKey(v): v.id};
    return [
      for (final v in variants)
        if (v.id != null) v else StockVariant(id: ids[variantKey(v)], values: v.values, priceCents: v.priceCents, active: v.active, label: v.label, codes: v.codes),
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
      stockable: more?.stockable ?? config.stockable,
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
