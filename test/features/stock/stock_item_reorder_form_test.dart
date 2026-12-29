// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reorder point in the form for goods: what a group proposes for a site, and how it is saved after the item.
import 'dart:async';

import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo/features/stock/presentation/stock_config_text.dart' show stockRefusalText;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'stock_item_uses_app.dart';

/// The reorder points of a server: [fails] is what the next save meets.
class _Reorder implements StockReorder {
  List<StockReorderPoint> kept = const [];
  Exception? fails;
  final sent = <({Map<String, Object?> point, String request, int? revision})>[];

  @override
  Future<List<StockReorderPoint>> points(String workspaceId) async => kept;

  @override
  Future<StockSaved> savePoint(String workspaceId, {required StockReorderPointDraft point, required String requestId, String? pointId, int? expectedRevision}) async {
    sent.add((point: point.toJson(), request: requestId, revision: expectedRevision));
    if (fails case final e?) {
      fails = null;
      throw e;
    }
    return (id: 'r-1', revision: 1, replayed: false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A site called [code].
StockPlaceConfig _site(String code) => StockPlaceConfig(id: 'p-$code', revision: 1, kind: 'warehouse', code: code, name: code, barcode: null, parentId: null, active: true, virtual: false, addressPath: code);

/// A stored point of the shirt.
StockReorderPoint _stored(String point, {int revision = 1}) =>
    StockReorderPoint(id: 'r-1', revision: revision, itemId: 'i-1', siteId: 'p-A', reorderPoint: ExactQuantity.parse(point), reorderQuantity: ExactQuantity.parse('20'), active: true);

const _group = {'inventory_unit': 'piece', 'reorder_point_default': 12, 'reorder_quantity_default': 24};

/// The key of the field [name] of the site [code].
String _key(String name, [String code = 'A']) => 'stock-item-form-reorder-$name-p-$code';

/// What stands in the field [key].
String _text(WidgetTester tester, String key) => tester.widget<EditableText>(find.descendant(of: usesKey(key), matching: find.byType(EditableText))).controller.text;

/// Types [text] into the field [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(usesKey(key));
  await tester.enterText(usesKey(key), text);
  await settleStock(tester);
}

void main() {
  testWidgets('a new item takes the point and the quantity of its group for the only site, and they are saved after it', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(_group), reorder = _Reorder();
    await usesOpen(tester, shop, reorder: reorder, homes: [_site('A')]);
    await _type(tester, 'stock-new-item-name', 'Cola');
    await _type(tester, 'stock-new-item-price', '2');
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    expect((_text(tester, _key('point')), _text(tester, _key('quantity'))), ('12', '24'));
    expect(tester.widget<Text>(usesKey('stock-item-form-reorder-point-from')).data, usesEn.itemGroupFrom('Drinks'));
    await _type(tester, _key('point'), '5');
    expect(tester.widget<Text>(usesKey('stock-item-form-reorder-point-from')).data, usesEn.itemGroupOwn);
    await usesTap(tester, 'stock-new-item-save');
    expect(reorder.sent.single.point, {'item_id': 'i-1', 'variant_id': null, 'site_id': 'p-A', 'reorder_point': '5', 'reorder_quantity': '24', 'target_quantity': null, 'active': true});
  });

  testWidgets('a refused point: the item is saved and on sale, the form says what is not, and Save sends the point alone', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(_group), reorder = _Reorder()..fails = TimeoutException('no answer');
    await usesOpen(tester, shop, reorder: reorder, homes: [_site('A')]);
    await _type(tester, 'stock-new-item-name', 'Cola');
    await _type(tester, 'stock-new-item-price', '2');
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    await usesTap(tester, 'stock-new-item-save');
    expect(find.textContaining(usesEn.stockItemPartReorder), findsWidgets);
    expect(find.textContaining(usesEn.stockItemNotOnSaleYet), findsNothing);
    await usesTap(tester, 'stock-new-item-save');
    expect(reorder.sent, hasLength(2));
    expect(reorder.sent.last.request, reorder.sent.first.request, reason: 'the same words are the same request');
    expect(usesKey('stock-new-item-save'), findsNothing, reason: 'the form closes');
  });

  testWidgets('with several sites none is chosen beforehand, and the chosen one takes the values of the group', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(_group), reorder = _Reorder();
    await usesOpen(tester, shop, reorder: reorder, homes: [_site('A'), _site('B')]);
    await usesChoose(tester, 'stock-item-form-group', 'Drinks');
    expect(usesKey(_key('point')), findsNothing);
    expect(usesKey(_key('point', 'B')), findsNothing);
    await usesChoose(tester, 'stock-item-form-reorder-site-0', 'B');
    expect(_text(tester, _key('point', 'B')), '12');
    expect(usesKey(_key('point')), findsNothing);
  });

  testWidgets('a stored item shows its point; one changed meanwhile is told, and saved from what is stored now', (tester) async {
    final shop = UsesShop()..drinks = usesDrinks(_group), reorder = _Reorder()..kept = [_stored('10')];
    await usesOpen(tester, shop, reorder: reorder, homes: [_site('A')], stored: usesStored());
    expect(_text(tester, _key('point')), '10');
    await _type(tester, _key('point'), '7');
    reorder
      ..fails = const StockConfigStale()
      ..kept = [_stored('9', revision: 2)];
    await usesTap(tester, 'stock-new-item-save');
    expect(find.text(usesEn.stockItemReorderNow('9')), findsOneWidget);
    await usesTap(tester, 'stock-new-item-save');
    expect(reorder.sent.map((s) => s.revision), [1, 2]);
    expect(reorder.sent.last.point, {'reorder_point': '7', 'reorder_quantity': '20', 'target_quantity': null, 'active': true});
  });

  testWidgets('a quantity without a point is said under the point and nothing is sent; an item that is not kept has no point', (tester) async {
    final shop = UsesShop(), reorder = _Reorder();
    await usesOpen(tester, shop, reorder: reorder, homes: [_site('A')]);
    await _type(tester, 'stock-new-item-name', 'Cola');
    await _type(tester, 'stock-new-item-price', '2');
    await _type(tester, _key('quantity'), '20');
    await usesTap(tester, 'stock-new-item-save');
    expect(find.text(stockRefusalText(usesEn, StockRefusal.quantityInvalid)), findsOneWidget);
    await usesTap(tester, 'stock-item-use-keep');
    expect(usesKey(_key('point')), findsNothing);
    await usesTap(tester, 'stock-new-item-save');
    expect(reorder.sent, isEmpty);
  });
}
