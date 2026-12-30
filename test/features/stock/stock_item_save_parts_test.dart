// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An item with further parts, saved in one go: made not on sale, put on sale last, and taken up again where it stopped.
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter_test/flutter_test.dart';

import 'one_item_server.dart';

const _red = StockVariant(id: null, values: {'colour': 'red'}, priceCents: null, active: true, label: '');
const _blue = StockVariant(id: null, values: {'colour': 'blue'}, priceCents: 900, active: true, label: '');

/// A shirt as its form holds it.
StockItemValues _shirt({String code = 'S-1', String? group = 'g-1', List<StockVariant> variants = const [_red, _blue], bool parts = true, int price = 1000}) => StockItemValues(
  name: 'Shirt', priceCents: price, vatRateId: 'r-1', unit: 'piece', barcode: 'B-1',
  more: !parts ? const StockItemMore() : StockItemMore(groupId: group, tracking: 'lot', codes: [StockCodeDraft(code: code, kind: 'own')], variants: variants),
);

StockItemSave _save(OneItemServer s, {OneItemCompositions? compositions, StockItemValues? stored}) => StockItemSave(
  services: s, commands: s, registry: s, workspaceId: 'ws-1', groups: s, compositions: compositions,
  itemId: stored == null ? null : 'i-1', stored: stored, config: stored == null ? null : s.held,
);

void main() {
  test('a simple item is one command, on sale at once', () async {
    final s = OneItemServer();
    await _save(s).save(_shirt(parts: false));
    expect(s.log, ['create sellable=true 1000']);
  });

  test('an item with further parts is made not on sale, with its price, and goes on sale last', () async {
    final s = OneItemServer();
    await _save(s).save(_shirt());
    expect(s.log, ['create sellable=false 1000', 'group', 'service 1000', 'variants', 'settings sellable=false', 'settings sellable=true']);
    expect(s.held!.tracking, 'lot');
    expect(s.held!.codes.map((c) => c.code), ['B-1', 'S-1']);
  });

  test('the answer to the price is lost, Save again: nobody else is blamed, one item, on sale at the typed price', () async {
    final s = OneItemServer()..loses = 'service';
    final save = _save(s);
    await expectLater(save.save(_shirt()), throwsA(isNot(isA<StockServiceMoved>())));
    expect(s.held!.sellable, isFalse);
    await save.save(_shirt());
    expect((s.made, s.price, s.held!.sellable), (1, 1000, true));
  });

  test('the answer to the price is lost and another price is typed: it is a change of the own price', () async {
    final s = OneItemServer()..loses = 'service';
    final save = _save(s);
    await expectLater(save.save(_shirt()), throwsA(isNot(isA<StockServiceMoved>())));
    await save.save(_shirt(price: 1200));
    expect((s.made, s.price, s.held!.sellable), (1, 1200, true));
  });

  test('a price somebody else named after the lost answer is still told', () async {
    final s = OneItemServer()..loses = 'service';
    final save = _save(s);
    await expectLater(save.save(_shirt()), throwsA(isNot(isA<StockServiceMoved>())));
    s.price = 700;
    await expectLater(save.save(_shirt(price: 1200)), throwsA(isA<StockServiceMoved>()));
    expect((s.price, s.held!.sellable), (700, false));
  });

  test('the refused last code, then fixed, then a lost answer: one item, its variants once, on sale only at the end', () async {
    final s = OneItemServer()..takenCode = 'S-1';
    final save = _save(s);
    await expectLater(save.save(_shirt()), throwsA(isA<StockConfigRefused>()));
    expect(save.saved, [StockItemPart.item, StockItemPart.group, StockItemPart.service, StockItemPart.variants]);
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
      final s = OneItemServer()..loses = part;
      final save = _save(s);
      await expectLater(save.save(_shirt()), throwsException, reason: part);
      await save.save(_shirt());
      expect((s.made, s.writes, s.held!.sellable), (1, 5, true), reason: part);
      expect(s.log, contains('$part again'));
    }
  });

  test('a variant added later leaves the stored ones the ones they are', () async {
    final s = OneItemServer();
    final save = _save(s);
    await save.save(_shirt(variants: const [_red]));
    await save.save(_shirt(variants: const [_blue, _red]));
    expect(s.kept.last.id, 'v-0', reason: 'red keeps its id');
  });

  test('the settings of a stored item are saved without the codes of its variants, and say that those stay', () async {
    const onVariant = StockCodeDraft(code: 'V-1', kind: 'own', variantId: 'v-1');
    final s = OneItemServer()
      ..held = const StockItemConfig(itemId: 'i-1', revision: 3, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [], codes: [StockCodeDraft(code: 'B-1', kind: 'own'), onVariant]);
    StockItemValues mug(StockItemMore more) => StockItemValues(name: 'Mug', priceCents: 500, vatRateId: null, unit: 'piece', barcode: 'B-1', more: more);
    final read = StockItemMore.of(s.held!, barcode: itemBarcode(s.held!));
    expect(read.codes, isEmpty);
    final compositions = OneItemCompositions();
    await _save(s, stored: mug(read), compositions: compositions).save(
      mug(read.copyWith(settings: StockItemMore(shelfLifeDays: 9, codes: read.codes), components: const [CompositionPartDraft(itemId: 'i-2', unit: 'piece')])),
    );
    expect(s.held!.codes.map((c) => (c.code, c.variantId)), [('B-1', null)]);
    expect(s.held!.toSave()['variant_codes'], 'kept');
    const both = StockItemConfig(itemId: 'i-1', revision: 3, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [], codes: [onVariant]);
    expect(both.toSave()['codes'], isEmpty, reason: 'whoever sends back what it read does not touch them either');
    expect(s.held!.shelfLifeDays, 9);
    expect(compositions.asked, [(0, 1)]);
  });
}
