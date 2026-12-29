// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4402 -- what a stock screen reads before it can show a sheet, composed here instead of in the widgets: the item an
// editor edits with the settings it keeps against its group, the dimensions and variants of an item, its supplier
// articles, where it stands in its group, the variants a sheet offers, whether its pieces carry a tag each, and the
// stock side of a put-away. The screens ask for what they show; the ports (Supabase or the Demo) are called here.
import '../../../core/ids/request_id.dart';
import '../../../core/trace/guarded.dart';
import '../domain/group_unit_defaults.dart';
import '../domain/item_groups.dart';
import '../domain/put_away_homes.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_commands.dart';
import '../domain/stock_page.dart';
import '../domain/stock_queries.dart';
import '../domain/stock_variants.dart';

/// The item of a variants editor: its settings, the business's dimensions and the item's variants.
typedef StockVariantsRead = ({StockItemConfig? item, List<StockDimension> dimensions, List<StockVariant> variants});

/// The supplier articles of one item, with what their editor chooses from.
typedef StockMappingsRead = ({
  StockItemConfig item,
  List<SupplierItemMapping> mappings,
  List<StockSupplierRef> suppliers,
  List<StockVariant> variants,
  // #4479 -- the unit the item's group buys it in (null: no groups, or none named): what an article without a unit of its own follows.
  String? inheritedUnit,
});

/// Where an item stands in its group: the groups to choose from, what it takes from its group, and its revision.
typedef StockGroupRead = ({List<ItemGroup> groups, ItemEffective effective, int revision});

/// The stock side of a put-away: the places goods can be put at, where each line belongs, and per delivered line the item, its active variants and whether
/// its pieces carry a tag each.
typedef StockPutAwayRead = ({
  List<StockPlace> places,
  PutAwayHomes homes,
  Map<int, StockItemConfig> items,
  Map<int, List<StockVariant>> variants,
  Set<int> perUnit,
  // #4479 -- the unit the item's own settings or its group name for receiving goods, by line number.
  Map<int, String> receive,
});

class StockReads {
  const StockReads(this._config, {this._queries, this._groups});

  final StockConfigCommands _config;
  final StockQueries? _queries;

  /// Null when the business keeps no item groups.
  final ItemGroups? _groups;

  StockQueries get _readQueries => _queries ?? (throw StateError('the stock queries are not wired for this read'));

  /// The stock side of one item.
  Future<StockItemConfig?> item(String workspaceId, String itemId) => _config.item(workspaceId, itemId);

  /// The places of the business, the virtual ones marked.
  Future<List<StockPlaceConfig>> places(String workspaceId) => _config.places(workspaceId);

  /// The services that may start being kept in stock.
  Future<List<StockItem>> unstocked(String workspaceId) => _readQueries.unstocked(workspaceId);

  /// The item groups of the business; none where it has none.
  Future<List<ItemGroup>> itemGroups(String workspaceId) async => await _groups?.groups(workspaceId) ?? const [];

  /// The settings of an item with where each comes from, as a list of one; empty where the business has no groups.
  Future<List<ItemEffective>> settingsInForce(String workspaceId, String itemId) async => [?await _groups?.effective(workspaceId, itemId)];

  /// What moving the item to the group [to] (null: out of its group) would change; nothing is saved.
  Future<GroupAssigned> groupMove(String workspaceId, String itemId, String? to) async {
    final item = await _config.item(workspaceId, itemId) ?? (throw StateError('the item is not there any more'));
    final groups = _groups ?? (throw StateError('the item groups are not wired for this read'));
    return groups.assign(workspaceId, requestId: newRequestId(), itemId: itemId, expectedRevision: item.revision, groupId: to, apply: false);
  }

  /// #4546 -- what the item's group gives it as sale and purchase unit; nothing without groups.
  Future<GroupUnitDefaults> groupUnits(String workspaceId, String itemId) async {
    final groups = _groups;
    if (groups == null) return GroupUnitDefaults.none;
    return GroupUnitDefaults.of(await groups.effective(workspaceId, itemId));
  }

  /// Whether the item's effective tag mode (its own, its group's, the business's) is one tag per piece.
  Future<bool> tagsEachPiece(String workspaceId, String itemId) async {
    final groups = _groups;
    if (groups == null) return false;
    return (await groups.effective(workspaceId, itemId)).tagsEachPiece;
  }

  /// The business's dimensions (colour, size).
  Future<List<StockDimension>> dimensions(String workspaceId) => _config.dimensions(workspaceId);

  /// Every variant of an item as it is stored, those switched off among them.
  Future<List<StockVariant>> variants(String workspaceId, String itemId) => _config.variants(workspaceId, itemId);

  /// The variants of an item a sheet offers: the active ones the server has saved.
  Future<List<StockVariant>> activeVariants(String workspaceId, String itemId) async => [
    for (final v in await _config.variants(workspaceId, itemId))
      if (v.id != null && v.active) v,
  ];

  Future<StockVariantsRead> variantsOf(String workspaceId, String itemId) async => (
    item: await _config.item(workspaceId, itemId),
    dimensions: await _config.dimensions(workspaceId),
    variants: await _config.variants(workspaceId, itemId),
  );

  /// Throws a [StateError] when the item is gone.
  Future<StockMappingsRead> mappingsOf(String workspaceId, String itemId) async {
    final item = await _config.item(workspaceId, itemId);
    if (item == null) throw StateError('the item is gone');
    return (
      item: item,
      mappings: [for (final m in await _config.mappings(workspaceId)) if (m.itemId == itemId) m],
      suppliers: await _config.suppliers(workspaceId),
      variants: await _config.variants(workspaceId, itemId),
      inheritedUnit: await _groupPurchaseUnit(workspaceId, itemId),
    );
  }

  /// What the suppliers of the business sell the item as, each with its buying price.
  Future<List<SupplierItemMapping>> articlesOf(String workspaceId, String itemId) async => [
    for (final m in await _config.mappings(workspaceId))
      if (m.itemId == itemId) m,
  ];

  /// The unit goods of the item are received in, its own or its group's; none where there are no groups or none is named.
  Future<String?> _receiveUnit(String workspaceId, String itemId) async {
    final groups = _groups;
    return groups == null ? null : GroupUnitDefaults.of(await groups.effective(workspaceId, itemId)).receiveUnit;
  }

  /// The purchase unit the item's group gives it; none where there are no groups. A failed read fails the sheet's read, never an empty answer.
  Future<String?> _groupPurchaseUnit(String workspaceId, String itemId) async {
    final groups = _groups;
    return groups == null ? null : GroupUnitDefaults.of(await groups.effective(workspaceId, itemId)).purchaseUnit;
  }

  /// Needs the item groups.
  Future<StockGroupRead> groupOf(String workspaceId, String itemId) async {
    final groups = _groups ?? (throw StateError('the item groups are not wired for this read'));
    return (
      groups: await groups.groups(workspaceId),
      effective: await groups.effective(workspaceId, itemId),
      revision: (await _config.item(workspaceId, itemId))?.revision ?? 0,
    );
  }

  /// [lines]: the delivered lines by number, with the service each names (null: a line of no item).
  Future<StockPutAwayRead> putAway(String workspaceId, Map<int, String?> lines) async {
    // the server's own places and the road between two sites are no place to put goods at: it refuses them
    final places = [for (final p in await _config.places(workspaceId)) if (p.active && p.isAddressable) p]
      ..sort((a, b) => a.code.compareTo(b.code));
    final items = <int, StockItemConfig>{};
    final variants = <int, List<StockVariant>>{};
    final perUnit = <int>{};
    final receive = <int, String>{};
    for (final MapEntry(key: lineNo, value: id) in lines.entries) {
      if (id == null) continue;
      final item = await _config.item(workspaceId, id);
      if (item == null || !item.stockable) continue;
      items[lineNo] = item;
      variants[lineNo] = [for (final v in await _config.variants(workspaceId, id)) if (v.active) v];
      // a tag mode that could not be read leaves the line untagged: the server then refuses the put-away and says why
      final perPiece = await guardRead(
        domain: 'stock',
        message: 'the tag mode of an item could not be read',
        read: () => tagsEachPiece(workspaceId, id),
        fallback: (_) => false,
      );
      if (perPiece) perUnit.add(lineNo);
      final unit = await _receiveUnit(workspaceId, id);
      if (unit != null) receive[lineNo] = unit;
    }
    return (
      places: [for (final p in places) StockPlace(id: p.id, code: p.code, name: p.name)],
      homes: await _homesOf(workspaceId, places, items),
      items: items,
      variants: variants,
      perUnit: perUnit,
      receive: receive,
    );
  }

  /// Where the [items] belong, by line number: only one of [places], so a home that is no longer in use proposes nothing.
  Future<PutAwayHomes> _homesOf(String workspaceId, List<StockPlaceConfig> places, Map<int, StockItemConfig> items) async {
    final offered = {for (final p in places) p.id};
    final homes = await _config.homes(workspaceId, {for (final i in items.values) i.itemId}.toList());
    final receiving = [for (final p in places) if (p.receivesFromSuppliers) p.id];
    return PutAwayHomes(
      lines: {
        for (final MapEntry(key: lineNo, value: item) in items.entries)
          if (homes.items[item.itemId] case final home? when offered.contains(home)) lineNo: home,
      },
      variants: {
        for (final MapEntry(key: id, value: home) in homes.variants.entries)
          if (offered.contains(home)) id: home,
      },
      receiving: receiving.length == 1 ? receiving.single : null,
    );
  }
}
