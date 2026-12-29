// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo works the example of an item out as the server does: both answer the cases of test/fixtures/item_example_cases.json
// (the server in supabase/tests/database/899_item_example_table.sql, generated from the same file).
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_item_example.dart';
import 'package:deskilo/core/demo/data/demo_item_parts.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

typedef _Row = Map<String, Object?>;

/// The rows of the [key] of [from].
List<_Row> _rows(_Row from, String key) => ((from[key] ?? const <Object?>[]) as List).cast<_Row>();

/// The business of the table; [finances] is the right to read what it earns.
DemoItemExample _business(_Row table, {bool finances = true, bool setsUp = true, int? promo}) {
  final items = {for (final i in _rows(table, 'items')) i['id']! as String: i};
  final groups = {for (final g in _rows(table, 'groups')) g['id']! as String: g};
  final vat = table['vat']! as _Row;
  _Row own(String? id) => groups[id]?['params'] as _Row? ?? const {};
  return DemoItemExample(
    DemoExampleBooks(
      parts: DemoItemParts(
        madeOf: (goods) => switch (_rows(items[goods.$1]!, 'made_of')) {
          [] => null,
          final made => [
            for (final p in made)
              CompositionPart(itemId: p['item']! as String, itemName: '', quantity: ExactQuantity.parse(p['quantity']! as String), unit: p['unit']! as String, wastePercent: ExactQuantity.zero),
          ],
        },
        itemOf: (id) => switch (items[id]) {
          null => null,
          final i => StockItemConfig(
            itemId: id, revision: 1, stockable: true, purchasable: true, sellable: true, inventoryUnit: i['inventory']! as String,
            tracking: 'none', shelfLifeDays: null, codes: const [],
            units: [for (final u in _rows(i, 'units')) StockUnitDraft(unit: u['unit']! as String, factorNum: u['num']! as int, factorDen: u['den']! as int)],
          ),
        },
        conversions: () => const [],
      ),
      knows: items.containsKey,
      nameOf: (goods) => items[goods.$1]!['name']! as String,
      sizesOf: (_) => const {},
      groupValues: (id) => groups.containsKey(id) ? {...own(groups[id]!['parent'] as String?), ...own(id)} : null,
      unitCodes: () => {'piece', ...(table['units']! as List).cast<String>()},
      vatPercents: () => {vat['id']! as String: vat['percent']! as num},
      chargesVat: () => true,
      promoOf: (_) => promo,
      maySetUp: () => setsUp,
      seesFinances: () => finances,
    ),
  );
}

void main() {
  final table = jsonDecode(File('test/fixtures/item_example_cases.json').readAsStringSync()) as _Row;

  for (final c in _rows(table, 'cases')) {
    test('as the server: ${c['why']}', () {
      expect(_business(table, finances: c['as'] != 'stock').of(c['draft']! as _Row), c['answer']);
    });
  }

  test('an amount that is not known is left out, never zero', () {
    final answer = _business(table).of({'inventory_unit': 'bottle', 'stockable': true, 'sold': true, 'price_cents': null, 'cost': {'minor': 100, 'num': 1, 'den': 1}});
    expect(answer['lines'], [
      {'kind': 'arrives', 'quantity': '10', 'unit': 'bottle', 'stock': '10'},
      {'kind': 'sold', 'quantity': '1', 'unit': 'bottle', 'stock': '9'},
    ]);
    expect(answer['hints'], isEmpty);
  });

  test('a special offer of today counts, and is said', () {
    final water = _rows(table, 'items').first['id'];
    final answer = _business(table, promo: 150).of({'item_id': water, 'inventory_unit': 'bottle', 'stockable': false, 'sold': true, 'price_cents': 200});
    expect(answer['lines'], [{'kind': 'sold', 'quantity': '1', 'unit': 'bottle', 'amount_minor': 150}]);
    expect(answer['hints'], [{'code': 'promotion'}]);
  });

  test('who may not set up an item, an item of nobody and a draft without a unit are refused by code', () {
    Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));
    const draft = {'inventory_unit': 'bottle', 'stockable': true, 'sold': true, 'price_cents': 200};
    expect(() => _business(table, setsUp: false).of(draft), refused(DkCode.dkn01));
    expect(() => _business(table).of({...draft, 'item_id': 'x'}), refused(DkCode.dkg04));
    expect(() => _business(table).of(const {'stockable': true}), refused(DkCode.dkg11));
  });

  test('a price too large to count with is as good as unreadable', () {
    final answer = _business(table).of({'inventory_unit': 'bottle', 'stockable': true, 'sold': true, 'price_cents': 999999999999999, 'units': [{'unit': 'box', 'factor_num': 999999999999, 'factor_den': 1}]});
    expect(answer['unreadable'], ['price']);
    expect(answer['lines'], isEmpty);
    final bought = _business(table).of({'inventory_unit': 'bottle', 'stockable': true, 'sold': true, 'price_cents': 1, 'purchase_unit': 'box', 'units': [{'unit': 'box', 'factor_num': 999999999999999, 'factor_den': 1}]});
    expect(bought['unreadable'], ['price'], reason: 'more than a stock can keep');
  });
}
