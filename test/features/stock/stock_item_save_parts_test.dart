// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An item with further parts, saved in one go: made not on sale, put on sale last, and taken up again where it stopped.
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_refusal.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter_test/flutter_test.dart';

/// A server of one item: every write moves its revision, the same request answers once, and the group tracks lots.
class _Server implements StockServiceCreator, StockConfigCommands, StockRegistry, ItemGroups {
  int made = 0;
  int writes = 0;
  int _ids = -1;
  StockItemConfig? held;
  List<StockVariant> kept = const [];
  final log = <String>[];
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
  void _put({String? tracking, StockItemConfig? from}) {
    final c = from ?? held!;
    held = StockItemConfig(
      itemId: 'i-1', revision: (held?.revision ?? 0) + 1, stockable: true, purchasable: c.purchasable, sellable: c.sellable,
      inventoryUnit: c.inventoryUnit, tracking: tracking ?? c.tracking, shelfLifeDays: c.shelfLifeDays, units: c.units, codes: c.codes,
    );
  }

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => held;

  @override
  Future<StockSaved> createItem(String workspaceId, NewStockItemDraft item, String requestId) async =>
      _once('create sellable=${item.sellable} ${item.priceCents}', requestId, '${item.toJson()}', null, () {
        made++;
        _put(from: StockItemConfig(itemId: 'i-1', revision: 0, stockable: true, purchasable: item.purchasable, sellable: item.sellable, inventoryUnit: item.inventoryUnit, tracking: 'none', shelfLifeDays: null, units: const [], codes: const []));
      });

  @override
  Future<StockSaved> saveItem(String workspaceId, StockItemConfig config, String requestId) async {
    if (config.codes.any((c) => c.code == takenCode)) throw const StockConfigRefused('codes[1].code', StockRefusal.codeDuplicate);
    return _once('settings sellable=${config.sellable}', requestId, '${config.toSave()}', config.revision, () {
      _put(from: config);
    });
  }

  @override
  Future<List<StockVariant>> variants(String workspaceId, String itemId) async => kept;

  @override
  Future<StockSaved> saveVariants(String workspaceId, String itemId, {required List<StockVariant> variants, required int expectedRevision, required String requestId}) async =>
      _once('variants', requestId, '${[for (final v in variants) v.toJson()]}', expectedRevision, () {
        kept = [for (final (i, v) in variants.indexed) StockVariant(id: v.id ?? 'v-${++_ids}', values: v.values, priceCents: v.priceCents, active: v.active, label: '')];
        _put();
      });

  @override
  Future<GroupAssigned> assign(String workspaceId, {required String requestId, required String itemId, required int expectedRevision, required String? groupId, bool apply = true}) async {
    _once('group', requestId, '$groupId', expectedRevision, () => _put(tracking: 'lot'));
    return const GroupAssigned(applied: true, affected: 1, skipped: [], unchanged: false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What items are made of: remembers what was asked.
class _Compositions implements ItemCompositions {
  final asked = <(int, int)>[];

  @override
  Future<List<ItemComposition>> compositions(String workspaceId, String itemId) async => const [];

  @override
  Future<int> save(String workspaceId, {required String itemId, required String? variantId, required int expectedRevision, required String requestId, required List<CompositionPartDraft> parts}) async {
    asked.add((expectedRevision, parts.length));
    return expectedRevision + 1;
  }
}

const _red = StockVariant(id: null, values: {'colour': 'red'}, priceCents: null, active: true, label: '');
const _blue = StockVariant(id: null, values: {'colour': 'blue'}, priceCents: 900, active: true, label: '');

/// A shirt as its form holds it.
StockItemValues _shirt({String code = 'S-1', String? group = 'g-1', List<StockVariant> variants = const [_red, _blue], bool parts = true}) => StockItemValues(
  name: 'Shirt', priceCents: 1000, vatRateId: 'r-1', unit: 'piece', barcode: 'B-1',
  more: !parts ? const StockItemMore() : StockItemMore(groupId: group, tracking: 'lot', codes: [StockCodeDraft(code: code, kind: 'own')], variants: variants),
);

StockItemSave _save(_Server s, {_Compositions? compositions, StockItemValues? stored}) => StockItemSave(
  services: s, commands: s, registry: s, workspaceId: 'ws-1', groups: s, compositions: compositions,
  itemId: stored == null ? null : 'i-1', stored: stored, config: stored == null ? null : s.held,
);

void main() {
  test('a simple item is one command, on sale at once', () async {
    final s = _Server();
    await _save(s).save(_shirt(parts: false));
    expect(s.log, ['create sellable=true 1000']);
  });

  test('an item with further parts is made not on sale, with its price, and goes on sale last', () async {
    final s = _Server();
    await _save(s).save(_shirt());
    expect(s.log, ['create sellable=false 1000', 'group', 'variants', 'settings sellable=false', 'settings sellable=true']);
    expect(s.held!.tracking, 'lot');
    expect(s.held!.codes.map((c) => c.code), ['B-1', 'S-1']);
  });

  test('the refused last code, then fixed, then a lost answer: one item, its variants once, on sale only at the end', () async {
    final s = _Server()..takenCode = 'S-1';
    final save = _save(s);
    await expectLater(save.save(_shirt()), throwsA(isA<StockConfigRefused>()));
    expect(save.saved, [StockItemPart.item, StockItemPart.group, StockItemPart.variants]);
    expect(save.open(_shirt()), [StockItemPart.settings, StockItemPart.onSale]);
    expect(s.held!.sellable, isFalse);
    s
      ..log.clear()
      ..loses = 'settings sellable=true';
    await expectLater(save.save(_shirt(code: 'S-2')), throwsException);
    await save.save(_shirt(code: 'S-2'));
    expect(s.log, ['settings sellable=false', 'settings sellable=true', 'settings sellable=true again']);
    expect((s.made, s.kept.length, s.held!.sellable), (1, 2, true));
    expect(s.held!.codes.map((c) => c.code), ['B-1', 'S-2']);
  });

  test('every part whose answer got lost is asked again under its own request and written once', () async {
    for (final part in ['create sellable=false 1000', 'group', 'variants', 'settings sellable=false']) {
      final s = _Server()..loses = part;
      final save = _save(s);
      await expectLater(save.save(_shirt()), throwsException, reason: part);
      await save.save(_shirt());
      expect((s.made, s.writes, s.held!.sellable), (1, 5, true), reason: part);
      expect(s.log, contains('$part again'));
    }
  });

  test('a variant added later leaves the stored ones the ones they are', () async {
    final s = _Server();
    final save = _save(s);
    await save.save(_shirt(variants: const [_red]));
    await save.save(_shirt(variants: const [_blue, _red]));
    expect(s.kept.last.id, 'v-0', reason: 'red keeps its id');
  });

  test('a stored item keeps the variant of a code when its settings are saved', () async {
    const onVariant = StockCodeDraft(code: 'V-1', kind: 'own', variantId: 'v-1');
    final s = _Server()
      ..held = const StockItemConfig(itemId: 'i-1', revision: 3, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [], codes: [StockCodeDraft(code: 'B-1', kind: 'own'), onVariant]);
    StockItemValues mug(StockItemMore more) => StockItemValues(name: 'Mug', priceCents: 500, vatRateId: null, unit: 'piece', barcode: 'B-1', more: more);
    final read = StockItemMore.of(s.held!, barcode: itemBarcode(s.held!));
    expect(read.codes, [onVariant]);
    final compositions = _Compositions();
    await _save(s, stored: mug(read), compositions: compositions).save(
      mug(read.copyWith(settings: StockItemMore(shelfLifeDays: 9, codes: read.codes), components: const [CompositionPartDraft(itemId: 'i-2', unit: 'piece')])),
    );
    expect(s.held!.codes.map((c) => (c.code, c.variantId)), [('B-1', null), ('V-1', 'v-1')]);
    expect(s.held!.shelfLifeDays, 9);
    expect(compositions.asked, [(0, 1)]);
  });
}
