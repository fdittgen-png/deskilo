// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server of one item, for the tests of its form and of its save.
import 'package:deskilo/core/failure/item_column.dart';
import 'package:deskilo/core/failure/moved_value.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter_test/flutter_test.dart';

/// A server of one item: every write moves its revision, the same request answers once, and the group tracks lots.
class OneItemServer implements StockServiceCreator, StockConfigCommands, StockRegistry, ItemGroups {
  int made = 0;
  int writes = 0;
  int _ids = -1;
  StockItemConfig? held;
  List<StockVariant> kept = const [];
  final log = <String>[];

  /// The group the item is in; null for none.
  String? group;

  /// The new item as it was sent.
  NewStockItemDraft? asked;
  final _done = <String, String>{};

  /// The code that belongs to another item.
  String? takenCode;

  /// The write whose answer gets lost, once.
  String? loses;

  /// Does [write] once per request, at the revision it names, and loses the answer when told to.
  StockSaved _once(String name, String request, String body, int? revision, void Function() write) {
    if (_done[request] case final before?) {
      expect(before, body, reason: 'the same request says the same');
      log.add('$name again');
    } else {
      if (revision != null && revision != held!.revision) throw const StockConfigStale();
      write();
      writes++;
      _done[request] = body;
      log.add(name);
    }
    if (loses == name) {
      loses = null;
      throw Exception('connection closed');
    }
    return (id: 'i-1', revision: held!.revision, replayed: false);
  }

  /// Puts the settings of the item, one revision on.
  void _put({String? tracking, StockItemConfig? from, ItemUnitsChange units = const ItemUnitsChange()}) {
    final c = from ?? held!;
    held = StockItemConfig(
      itemId: 'i-1', revision: (held?.revision ?? 0) + 1, stockable: c.stockable, purchasable: c.purchasable, sellable: c.sellable,
      inventoryUnit: c.inventoryUnit, tracking: tracking ?? c.tracking, shelfLifeDays: c.shelfLifeDays, units: c.units, codes: c.codes,
      // the settings command says nothing of these two: they stay as they are
      ownSale: units.sale.changed ? units.sale.unit : held?.ownSale, ownPurchase: units.purchase.changed ? units.purchase.unit : held?.ownPurchase,
    );
  }

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => held;

  @override
  Future<StockSaved> createItem(String workspaceId, NewStockItemDraft item, String requestId) async =>
      _once('create sellable=${item.sellable} ${item.priceCents}', requestId, '${item.toJson()}', null, () {
        made++;
        asked = item;
        price = item.sellable ? item.priceCents! : 0;
        _put(from: StockItemConfig(itemId: 'i-1', revision: 0, stockable: true, purchasable: item.purchasable, sellable: item.sellable, inventoryUnit: item.inventoryUnit, tracking: 'none', shelfLifeDays: null, units: const [], codes: const []));
      });

  /// The price of the item as it is stored: 0 until it is sold or named.
  int price = 0;

  @override
  Future<void> change(String itemId, StockServiceChange change, {required StockServiceFacts seen}) async {
    // as the server compares: a price that is not the one seen is told, unless it is the one asked for
    if (seen.priceCents != price && change.priceCents != price) {
      throw StockServiceMoved([MovedValue(column: ItemColumn.price, seen: seen.priceCents, now: price)]);
    }
    price = change.priceCents ?? price;
    log.add('service $price');
    if (loses == 'service') {
      loses = null;
      throw Exception('connection closed');
    }
  }

  @override
  Future<StockSaved> saveItem(String workspaceId, StockItemConfig config, String requestId) async {
    if (config.codes.any((c) => c.code == takenCode)) throw const StockConfigRefused('codes[1].code', StockRefusal.codeDuplicate);
    return _once('settings sellable=${config.sellable}', requestId, '${config.toSave()}', config.revision, () {
      _put(from: config);
    });
  }

  @override
  Future<StockSaved> saveItemUnits(String workspaceId, {required String itemId, required int expectedRevision, required String requestId, required ItemUnitsChange change}) async =>
      _once('units ${change.toJson()}', requestId, '${change.toJson()}', expectedRevision, () => _put(units: change));

  @override
  Future<List<StockVariant>> variants(String workspaceId, String itemId) async => kept;

  @override
  Future<StockSaved> saveVariants(String workspaceId, String itemId, {required List<StockVariant> variants, required int expectedRevision, required String requestId}) async =>
      _once('variants', requestId, '${[for (final v in variants) v.toJson()]}', expectedRevision, () {
        kept = [for (final v in variants) StockVariant(id: v.id ?? 'v-${++_ids}', values: v.values, priceCents: v.priceCents, active: v.active, label: '', codes: v.codes)];
        _put();
      });

  /// What the preview of a move to a group answers; null changes nothing.
  GroupAssigned Function(String? groupId)? moveOf;

  @override
  Future<GroupAssigned> assign(String workspaceId, {required String requestId, required String itemId, required int expectedRevision, required String? groupId, bool apply = true}) async {
    if (!apply) return moveOf?.call(groupId) ?? const GroupAssigned(applied: false, affected: 0, skipped: [], unchanged: false);
    _once('group', requestId, '$groupId', expectedRevision, () {
      group = groupId;
      _put(tracking: groupId == null ? null : 'lot');
    });
    return const GroupAssigned(applied: true, affected: 1, skipped: [], unchanged: false);
  }

  @override
  Future<ItemEffective> effective(String workspaceId, String itemId) async => ItemEffective(itemId: itemId, groupId: group, params: const {}, problems: const []);

  /// Gives a setting back to the group, which tracks lots.
  @override
  Future<void> setOverride(String workspaceId, String requestId, ItemOverride change) async =>
      _once('${change.mode} ${change.parameter}', requestId, '$change', change.expectedRevision, () => _put(tracking: 'lot'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What items are made of: remembers what was asked.
class OneItemCompositions implements ItemCompositions {
  final asked = <(int, int)>[];

  /// What the item is made of as it is stored; null for nothing.
  ItemComposition? kept;

  @override
  Future<List<ItemComposition>> compositions(String workspaceId, String itemId) async => [?kept];

  @override
  Future<int> save(String workspaceId, {required String itemId, required String? variantId, required int expectedRevision, required String requestId, required List<CompositionPartDraft> parts}) async {
    if (kept case final now? when now.revision != expectedRevision) throw const StockConfigStale();
    asked.add((expectedRevision, parts.length));
    return expectedRevision + 1;
  }
}
