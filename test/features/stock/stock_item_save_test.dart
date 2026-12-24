// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Saving a change of an item: only what changed is sent, a refusal after a part went through leaves the rest to the
// next press, and an answer that got lost makes nothing twice.
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every port in one: it writes down what is sent, and fails the calls named in [fails] once.
class _Server implements StockServiceCreator, StockConfigCommands, StockRegistry {
  final log = <String>[];
  final fails = <String, Exception>{};
  final answered = <String>{};
  StockItemConfig? saved;

  void _call(String what, [String request = '']) {
    log.add('$what $request'.trim());
    if (fails.remove(what.split(' ').first) case final e?) throw e;
  }

  @override
  Future<void> change(String itemId, StockServiceChange c) async =>
      _call('service ${c.name} ${c.priceCents} ${c.vatRateId} ${c.description}');

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => _config;

  @override
  Future<StockSaved> saveItem(String workspaceId, StockItemConfig config, String requestId) async {
    _call('settings', requestId);
    saved = config;
    return (id: config.itemId, revision: 5, replayed: false);
  }

  @override
  Future<void> setHome(String workspaceId, {required String itemId, required String? variantId, required String? placeId, required String requestId}) async =>
      _call('home $placeId');

  @override
  Future<StockSaved> createItem(String workspaceId, NewStockItemDraft item, String requestId) async {
    answered.add(requestId);
    _call('create ${item.name}');
    return (id: 'i-new', revision: 1, replayed: false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _config = StockItemConfig(
  itemId: 'i-1', revision: 4, stockable: true, purchasable: false, sellable: true, inventoryUnit: 'piece', tracking: 'lot', shelfLifeDays: 9,
  units: [StockUnitDraft(unit: 'box', factorNum: 6, factorDen: 1)],
  codes: [StockCodeDraft(code: 'V-1', kind: 'own', variantId: 'v-1'), StockCodeDraft(code: 'A-1', kind: 'own'), StockCodeDraft(code: 'B-1', kind: 'own', unit: 'box')],
);

StockItemValues _values({String name = 'Beer', int price = 500, String? rate = '', String barcode = 'A-1', String? home}) =>
    StockItemValues(name: name, priceCents: price, vatRateId: rate, unit: 'piece', barcode: barcode, home: home);

StockItemSave _save(_Server s, {bool isNew = false}) => StockItemSave(
  services: s, commands: s, registry: s, workspaceId: 'ws-1',
  itemId: isNew ? null : 'i-1', stored: isNew ? null : _values(), config: isNew ? null : _config,
);

void main() {
  test('nothing changed sends nothing; price, rate and place in one save send those alone', () async {
    final s = _Server();
    await _save(s).save(_values());
    expect(s.log, isEmpty);
    await _save(s).save(_values(price: 600, rate: 'r-2', home: 'p-1'));
    expect(s.log, ['service null 600 r-2 null', 'home p-1']);
  });

  test('a new barcode replaces the item\'s own; every other setting, unit and code stays', () async {
    final s = _Server();
    await _save(s).save(_values(barcode: 'A-2'));
    expect(s.saved!.toSave(), {
      ..._config.toSave(),
      'codes': [
        {'code': 'V-1', 'kind': 'own', 'unit': null, 'variant_id': 'v-1'},
        {'code': 'A-2', 'kind': 'own', 'unit': null},
        {'code': 'B-1', 'kind': 'own', 'unit': 'box'},
      ],
    });
  });

  test('refused after the price went through: it says what is saved, and the next press sends only the rest', () async {
    final s = _Server()..fails['settings'] = const StockConfigRefused('codes[1].code', StockRefusal.codeDuplicate);
    final save = _save(s);
    final values = _values(price: 600, barcode: 'A-2', home: 'p-1');
    await expectLater(
      save.save(values),
      throwsA(isA<StockItemPartlySaved>()
          .having((e) => e.saved, 'saved', [StockItemPart.service])
          .having((e) => e.open, 'open', [StockItemPart.settings, StockItemPart.home])),
    );
    s.log.clear();
    await save.save(values);
    expect([for (final l in s.log) l.split(' ').first], ['settings', 'home']);
  });

  test('a lost answer: the same words go again under the same request', () async {
    final s = _Server()..fails['settings'] = Exception('the answer was lost');
    final save = _save(s);
    await expectLater(save.save(_values(barcode: 'A-2')), throwsException);
    await save.save(_values(barcode: 'A-2'));
    expect(s.log, hasLength(2));
    expect(s.log.toSet(), hasLength(1), reason: 'one request');
  });

  test('a new item whose answer was lost is made once', () async {
    final s = _Server()..fails['create'] = Exception('the answer was lost');
    final save = _save(s, isNew: true);
    await expectLater(save.save(_values()), throwsException);
    await save.save(_values());
    expect(s.answered, hasLength(1));
    expect(save.itemId, 'i-new');
  });
}
