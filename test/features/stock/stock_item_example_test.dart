// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The example in the form for goods: before anything is saved it says what buying and selling the item does to the stock and
// the money. It comes after a pause, never holds up Save, and an answer for an older draft is not shown.
import 'dart:async';

import 'package:deskilo/features/stock/domain/item_example.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/presentation/stock_item_example.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'stock_item_uses_app.dart';

/// Two boxes of 12 arrive, one is sold for 2.00 and one pack of 6 for 10.50, as the server answers it.
ItemExample _table({List<Map<String, Object?>> hints = const [], int? earned}) => ItemExample.fromJson({
  'unreadable': <Object?>[],
  'lines': [
    {'kind': 'arrives', 'quantity': '2', 'unit': 'box', 'holds': '12', 'stock': '24'},
    {'kind': 'sold', 'quantity': '1', 'unit': 'piece', 'stock': '23', 'amount_minor': 200, 'earned_minor': ?earned},
    {'kind': 'sold', 'quantity': '1', 'unit': 'pack', 'stock': '17', 'amount_minor': 1050},
  ],
  'hints': hints,
  'parts': <Object?>[],
});

/// The settings of a stored item with one pack.
const _stored = StockItemConfig(itemId: 'i-1', revision: 1, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'piece', tracking: 'none', shelfLifeDays: null, units: [usesPack], codes: []);

/// Lets the pause after the last key pass, and the answer arrive.
Future<void> _pause(WidgetTester tester) async {
  await tester.pump(StockItemExample.pause);
  await settleStock(tester);
}

/// Types [text] into the price.
Future<void> _price(WidgetTester tester, String text) => tester.enterText(usesKey('stock-new-item-price'), text);

/// Every sentence of the example, in order.
List<String> _said(WidgetTester tester) => [
  for (var i = 0; usesKey('stock-item-example-$i').evaluate().isNotEmpty; i++) tester.widget<Text>(usesKey('stock-item-example-$i')).data!,
];

void main() {
  testWidgets('the example says what arrives, what is sold and what is left, on a phone with large text', (tester) async {
    final asked = <Map<String, Object?>>[];
    await usesOpen(tester, UsesShop(), text: 2, stored: _stored, sizes: const [], example: (d) async {
      asked.add(d);
      return _table();
    });
    await _price(tester, '2');
    await _pause(tester);
    final said = _said(tester);
    expect(said, hasLength(3));
    expect(said[0], allOf(contains('2 × box of 12 arrive'), contains('24')));
    expect(said[1], allOf(contains('23'), contains('2.00'), contains('left')));
    expect(said[2], allOf(contains('17'), contains('10.50'), isNot(contains('invoice'))));
    expect(asked.last['price_cents'], 200);
    expect(asked.last['units'], [{'unit': 'box', 'factor_num': 6, 'factor_den': 1, 'price_cents': null}]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no example while the price is missing', (tester) async {
    var asked = 0;
    await usesOpen(tester, UsesShop(), example: (_) async {
      asked++;
      return _table();
    });
    await _pause(tester);
    expect(asked, 0);
    expect(usesKey('stock-item-example'), findsNothing);
  });

  testWidgets('it asks once after the last key, and leaves a late answer for an older draft aside', (tester) async {
    final answers = <Completer<ItemExample>>[];
    await usesOpen(tester, UsesShop(), stored: _stored, sizes: const [], example: (_) {
      answers.add(Completer());
      return answers.last.future;
    });
    await _pause(tester);
    answers.single.complete(_table());
    await settleStock(tester);
    final height = tester.getSize(usesKey('stock-item-example')).height;

    await _price(tester, '3');
    await tester.pump(const Duration(milliseconds: 300));
    await _price(tester, '30');
    await tester.pump(const Duration(milliseconds: 300));
    expect(answers, hasLength(1), reason: 'half a second after the last key, not after the first');
    await tester.pump(const Duration(milliseconds: 200));
    expect(answers, hasLength(2));
    expect(_said(tester), hasLength(3), reason: 'the last example stays');
    expect(tester.getSize(usesKey('stock-item-example')).height, height, reason: 'nothing moves while it waits');

    await _price(tester, '40');
    await _pause(tester);
    answers[2].complete(const ItemExample(lines: [ItemExampleLine(arrives: false, quantity: '1', unit: 'piece', amountMinor: 4000)]));
    await settleStock(tester);
    answers[1].complete(_table());
    await settleStock(tester);
    expect(_said(tester).single, contains('40.00'));
  });

  testWidgets('an example that cannot be read says so, can be tried again, and Save works all the same', (tester) async {
    var fails = true;
    final shop = UsesShop()..price = 1500;
    await usesOpen(tester, shop, stored: _stored, sizes: const [], example: (_) async => fails ? throw StateError('no connection') : _table());
    await _pause(tester);
    expect(usesKey('stock-item-example-failed'), findsOneWidget);
    fails = false;
    await usesTap(tester, 'stock-item-example-again');
    expect(usesKey('stock-item-example-failed'), findsNothing);
    expect(_said(tester), hasLength(3));
    fails = true;
    await _price(tester, '17');
    await _pause(tester);
    expect(usesKey('stock-item-example-failed'), findsOneWidget);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log.where((l) => l == 'service 1700'), hasLength(1));
  });

  testWidgets('a server without the function shows nothing and is not asked again', (tester) async {
    var asked = 0;
    await usesOpen(tester, UsesShop(), stored: _stored, sizes: const [], example: (_) async {
      asked++;
      return null;
    });
    await _pause(tester);
    await _price(tester, '18');
    await _pause(tester);
    expect(asked, 1);
    expect(usesKey('stock-item-example'), findsNothing);
    expect(usesKey('stock-item-example-failed'), findsNothing);
  });

  testWidgets('a field that cannot be read is named in the words of the form, with no line and no zero', (tester) async {
    await usesOpen(tester, UsesShop(), stored: _stored, sizes: const [], example: (d) async =>
        ItemExample.fromJson({'unreadable': [if (d['price_cents'] == '?') 'price', 'units[0].factor_num'], 'lines': <Object?>[], 'hints': <Object?>[], 'parts': <Object?>[]}));
    await _price(tester, '1.2.3');
    await _pause(tester);
    expect(_said(tester).single, allOf(contains(usesEn.servicesPrice), contains(usesEn.stockItemExampleFieldPack), isNot(contains('0.00'))));
  });

  testWidgets('hints say what they mean and that saving is possible all the same', (tester) async {
    await usesOpen(tester, UsesShop(), stored: _stored, sizes: const [], example: (_) async => _table(earned: -25, hints: [
      {'code': 'pack_dearer', 'unit': 'box', 'amount_minor': 1300, 'other_minor': 1200},
      {'code': 'under_cost', 'unit': 'piece', 'amount_minor': 167, 'other_minor': 192},
      {'code': 'remainder', 'unit': 'box', 'num': 1, 'den': 3},
      {'code': 'promotion'},
      {'code': 'of a later version'},
    ]));
    await _pause(tester);
    final said = _said(tester);
    expect(said, hasLength(8));
    expect(said[2], allOf(startsWith('Earned'), contains('0.25')));
    expect(said.sublist(4), everyElement(contains('save it all the same')));
    expect(said[4], allOf(contains('13.00'), contains('12.00')));
    expect(said[6], contains('1/3'));
  });

  testWidgets('an amount that is not known is not said, and never a zero', (tester) async {
    for (final tillOn in [false, true]) {
      await usesOpen(tester, UsesShop(), stored: _stored, sizes: const [], tillOn: tillOn, example: (_) async => ItemExample.fromJson({
        'unreadable': <Object?>[],
        'lines': [
          {'kind': 'arrives', 'quantity': '2', 'unit': 'box'},
          {'kind': 'sold', 'quantity': '1', 'unit': 'piece', 'stock': '9'},
          {'kind': 'sold', 'quantity': '1', 'unit': 'pack', 'stock': '3'},
          {'kind': 'sold', 'quantity': '1', 'unit': 'pack'},
        ],
        'hints': [
          {'code': 'pack_dearer', 'unit': 'box', 'amount_minor': 1300},
          {'code': 'under_cost', 'unit': 'piece', 'other_minor': 192},
          {'code': 'remainder', 'unit': 'box', 'den': 3},
          {'code': 'remainder', 'num': 1, 'den': 3},
        ],
        'parts': <Object?>[],
      }));
      await _pause(tester);
      final said = _said(tester);
      expect(said, hasLength(2), reason: 'a line with neither stock nor money, and a hint without its numbers, say nothing');
      expect(said[0], allOf(contains('9'), contains('left')));
      expect(said[1], allOf(contains('3'), tillOn ? contains('on an invoice') : isNot(contains('invoice'))));
      expect(said, everyElement(isNot(contains('0.00'))));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a business that charges no VAT is not told of a price before VAT', (tester) async {
    for (final charges in [true, false]) {
      await usesOpen(tester, UsesShop(), stored: _stored, sizes: const [], chargesVat: charges, example: (_) async => _table(earned: -25, hints: [
        {'code': 'under_cost', 'unit': 'piece', 'amount_minor': 167, 'other_minor': 192},
      ]));
      await _pause(tester);
      final said = _said(tester);
      expect(said, hasLength(5));
      expect(said.last, allOf(contains('1.67'), contains('1.92'), contains('save it all the same')));
      expect(said, charges ? contains(contains('VAT')) : everyElement(isNot(contains('VAT'))));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('where the business has a till, the line of a pack says that it is sold on an invoice', (tester) async {
    await usesOpen(tester, UsesShop(), stored: _stored, sizes: const [], tillOn: true, example: (_) async => _table());
    await _pause(tester);
    final said = _said(tester);
    expect(said[1], isNot(contains('invoice')));
    expect(said[2], contains('on an invoice'));
  });

  testWidgets('every use of the form reaches the draft', (tester) async {
    late Map<String, Object?> asked;
    await usesOpen(tester, UsesShop(), stored: _stored, sizes: const [], example: (d) async {
      asked = d;
      return _table();
    });
    await _pause(tester);
    expect(asked, containsPair('stockable', true));
    final pack = find.byWidgetPredicate((w) => w is EditableText && w.controller.text == '6');
    await tester.ensureVisible(pack);
    await tester.enterText(pack, '8');
    await _pause(tester);
    expect((asked['units']! as List).single, containsPair('factor_num', 8), reason: 'typing in a pack asks again');
    await usesTap(tester, 'stock-item-use-packs');
    await _pause(tester);
    expect(asked['units'], isEmpty);
    await usesTap(tester, 'stock-item-use-variants');
    await usesTap(tester, 'stock-variants-value-m');
    await _pause(tester);
    expect(asked, contains('variant'));
    await usesTap(tester, 'stock-item-use-keep');
    await _pause(tester);
    expect(asked, containsPair('stockable', false));
  });
}
