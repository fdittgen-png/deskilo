// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Saving a change of an item: only what changed is sent, a refusal after a part went through leaves the rest to the
// next press, and an answer that got lost makes nothing twice.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/failure/moved_value.dart';
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every port in one: it writes down what is sent, and fails the calls named in [fails] once.
class _Server implements StockServiceCreator, StockConfigCommands, StockRegistry {
  final log = <String>[];
  final fails = <String, Exception>{};
  final answered = <String>{};
  StockItemConfig? saved;

  /// What the last change of the service named as seen.
  StockServiceFacts? seen;

  /// The settings as they are stored now.
  StockItemConfig held = _config;

  void _call(String what, [String request = '']) {
    log.add('$what $request'.trim());
    if (fails.remove(what.split(' ').first) case final e?) throw e;
  }

  @override
  Future<void> change(String itemId, StockServiceChange c, {required StockServiceFacts seen}) async {
    this.seen = seen;
    _call('service ${c.name} ${c.priceCents} ${c.vatRateId} ${c.description}');
  }

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => held;

  @override
  Future<StockSaved> saveItem(String workspaceId, StockItemConfig config, String requestId) async {
    if (config.revision != held.revision) throw const StockConfigStale();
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

StockItemValues _values({String name = 'Beer', int price = 500, String? rate = '', String barcode = 'A-1', String? home, bool sold = true}) =>
    StockItemValues(name: name, priceCents: price, vatRateId: rate, unit: 'piece', barcode: barcode, home: home, sellable: sold, purchasable: false);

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

  test('a new barcode replaces the item\'s own; every other setting, unit and code stays, and the codes of its variants are said to stay', () async {
    final s = _Server();
    await _save(s).save(_values(barcode: 'A-2'));
    expect(s.saved!.toSave(), {
      ..._config.toSave(),
      'codes': [
        {'code': 'A-2', 'kind': 'own', 'unit': null},
        {'code': 'B-1', 'kind': 'own', 'unit': 'box'},
      ],
    });
  });

  test('refused after the price went through: it says what is saved, and the next press sends only the rest', () async {
    final s = _Server()..fails['settings'] = const StockConfigRefused('codes[1].code', StockRefusal.codeDuplicate);
    final save = _save(s);
    final values = _values(price: 600, barcode: 'A-2', home: 'p-1');
    await expectLater(save.save(values), throwsA(isA<StockConfigRefused>()));
    expect(save.saved, [StockItemPart.service]);
    expect(save.open(values), [StockItemPart.settings, StockItemPart.home]);
    s.log.clear();
    await save.save(values);
    expect([for (final l in s.log) l.split(' ').first], ['settings', 'home']);
  });

  test('a price somebody else changed meanwhile: nothing of the settings and the place is sent either', () async {
    final s = _Server()..fails['service'] = const StockServiceMoved([MovedValue(column: 'price_cents', seen: 500, now: 550)]);
    final save = _save(s);
    await expectLater(save.save(_values(price: 600, barcode: 'A-2', home: 'p-1')), throwsA(isA<StockServiceMoved>()));
    expect([for (final l in s.log) l.split(' ').first], ['service']);
    expect(save.saved, isEmpty);
  });

  test('a value the person was told of counts as seen: taken it is not sent, kept it is sent as a change of it', () async {
    final s = _Server()..fails['service'] = const StockServiceMoved([MovedValue(column: 'price_cents', seen: 500, now: 550)]);
    final save = _save(s);
    await expectLater(save.save(_values(price: 600)), throwsA(isA<StockServiceMoved>()));
    s.log.clear();
    save.tell(const {'price_cents': 550});
    await save.save(_values(price: 550));
    expect(s.log, isEmpty);
    expect(save.storedPrice, 550);
    await save.save(_values(price: 600));
    expect((s.log.single, s.seen!.priceCents), ('service null 600 null null', 550));
  });

  test('off sale alone sends the settings and leaves the stored price', () async {
    final s = _Server();
    await _save(s).save(_values(sold: false));
    expect([for (final l in s.log) l.split(' ').first], ['settings']);
    expect(s.saved!.sellable, isFalse);
  });

  test('off sale with a new name: the settings go first, so a save that stops between has it off sale already', () async {
    final s = _Server()..fails['service'] = Exception('no answer');
    final save = _save(s);
    final values = _values(name: 'Ale', sold: false);
    await expectLater(save.save(values), throwsA(isA<Exception>()));
    expect([for (final l in s.log) l.split(' ').first], ['settings', 'service']);
    expect(s.saved!.sellable, isFalse);
    expect(save.open(values), [StockItemPart.service]);
  });

  test('on sale: the price goes first, and a refused price leaves the item off sale', () async {
    final s = _Server()..fails['service'] = Exception('no answer');
    final stored = _values(price: 0, sold: false);
    final save = StockItemSave(services: s, commands: s, registry: s, workspaceId: 'ws-1', itemId: 'i-1', stored: stored);
    await expectLater(save.save(_values(price: 450)), throwsA(isA<Exception>()));
    expect(s.saved, isNull, reason: 'nothing puts it on sale without its price');
    s.log.clear();
    await save.save(_values(price: 450));
    expect([for (final l in s.log) l.split(' ').first], ['service', 'settings']);
    expect(s.saved!.sellable, isTrue);
  });

  test('a new item that is not sold is sent without a price', () {
    final draft = _values(price: 0, sold: false).draft.toJson();
    expect(draft.containsKey('price_cents'), isFalse);
    expect((draft['sellable'], draft['purchasable']), (false, false));
    expect(_values(price: 0).draft.toJson()['price_cents'], 0, reason: 'free of charge is a price');
  });

  test('the Demo answers as the server: no price is refused, and a code in use names its item', () async {
    final commands = DemoStockConfigCommands('ws-1')
      ..newItems = (service: (name, price, vat, request) async => fail('nothing may be made'), home: (_, _, _) async {})
      ..goods = (nameOf: (id) => id == 'demo-item-mugs' ? 'Mug' : null, movedSince: (_) => null);
    await expectLater(
      commands.createItem('ws-1', const NewStockItemDraft(name: 'Bar', priceCents: null, inventoryUnit: 'piece'), 'r-1'),
      throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.priceMissing)),
    );
    await expectLater(
      commands.createItem('ws-1', const NewStockItemDraft(name: 'Bar', priceCents: 0, inventoryUnit: 'piece', barcode: 'MUG-001'), 'r-2'),
      throwsA(isA<StockConfigRefused>().having((e) => e.holder, 'holder', (id: 'demo-item-mugs', name: 'Mug'))),
    );
  });

  test('changed by somebody else meanwhile: nothing is written over unseen, and the next press goes through', () async {
    final s = _Server()
      ..held = StockItemConfig(
        itemId: 'i-1', revision: 5, stockable: true, purchasable: false, sellable: true, inventoryUnit: 'kg', tracking: 'lot', shelfLifeDays: 9,
        units: _config.units, codes: _config.codes,
      );
    final save = _save(s);
    await expectLater(save.save(_values(barcode: 'A-2')), throwsA(isA<StockConfigStale>()));
    expect((save.moved!.settings.before.unit, save.moved!.settings.now.unit), ('piece', 'kg'));
    expect(s.saved, isNull);
    await save.save(const StockItemValues(name: 'Beer', priceCents: 500, vatRateId: '', unit: 'kg', barcode: 'A-2'));
    expect((s.saved!.inventoryUnit, s.saved!.revision), ('kg', 5));
  });

  test('the Demo keeps the code of a variant when the barcode of its item changes', () async {
    final commands = DemoStockConfigCommands('ws-1');
    final mugs = (await commands.item('ws-1', 'demo-item-mugs'))!;
    final colour = (await commands.dimensions('ws-1')).firstWhere((d) => d.values.length > 1);
    await commands.saveVariants(
      'ws-1',
      mugs.itemId,
      variants: [
        StockVariant(id: 'v-red', values: {colour.id: colour.values.first.id!}, priceCents: null, active: true, label: '', codes: const [StockCodeDraft(code: 'MUG-RED', kind: 'own')]),
      ],
      expectedRevision: mugs.revision,
      requestId: 'r-1',
    );
    const stored = StockItemValues(name: 'Mugs', priceCents: 900, vatRateId: '', unit: 'piece', barcode: 'MUG-001');
    final save = StockItemSave(services: _Server(), commands: commands, registry: _Server(), workspaceId: 'ws-1', itemId: mugs.itemId, stored: stored);
    await save.save(const StockItemValues(name: 'Mugs', priceCents: 900, vatRateId: '', unit: 'piece', barcode: 'MUG-002'));
    final codes = (await commands.item('ws-1', mugs.itemId))!.codes;
    expect({for (final c in codes) (c.code, c.variantId)}, {('MUG-002', null), ('MUG-CARTON', null), ('MUG-RED', 'v-red')});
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
