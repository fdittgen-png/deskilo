// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Forty shirts in the whole form for goods: a refused bar code, a lost answer and somebody else's change lose nothing that
// was typed and make nothing twice; the price of the item stands in grey in a line without one; a column pasted into a field
// goes into the lines below it; and every field can be used on a phone, a tablet and a desk with large text.
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'stock_item_uses_app.dart';

/// A server whose shirts come in 4 colours, 5 sizes and 2 cloths, and where [takenCode] belongs to another item.
class _ShirtShop extends UsesShop {
  /// Whether the item was on sale at any answer before its last part went through.
  bool soldEarly = false;

  /// A dimension [id] with [n] values.
  static StockDimension _of(String id, int n) => StockDimension(
    id: id, revision: 1, name: id, active: true,
    values: [for (var i = 1; i <= n; i++) StockDimensionValue(id: '$id$i', label: '$id$i', active: true)],
  );

  @override
  Future<List<StockDimension>> dimensions(String workspaceId) async => [_of('colour', 4), _of('size', 5), _of('cloth', 2)];

  @override
  Future<StockSaved> saveVariants(String workspaceId, String itemId, {required List<StockVariant> variants, required int expectedRevision, required String requestId}) async {
    soldEarly = soldEarly || held!.sellable;
    final at = variants.indexWhere((v) => v.codes!.any((c) => c.code == takenCode));
    // as the server: all of them or none
    if (at >= 0) throw StockConfigRefused('variants[$at].codes[0].code', StockRefusal.codeDuplicate);
    return super.saveVariants(workspaceId, itemId, variants: variants, expectedRevision: expectedRevision, requestId: requestId);
  }
}

/// Every value of the shirts.
final _values = [for (var i = 1; i <= 4; i++) 'colour$i', for (var i = 1; i <= 5; i++) 'size$i', for (var i = 1; i <= 2; i++) 'cloth$i'];

/// Puts [text] on the clipboard of the device.
void _copy(WidgetTester tester, String text) {
  void answer(Future<Object?>? Function(MethodCall call)? handler) =>
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, handler);
  answer((call) async => call.method == 'Clipboard.getData' ? {'text': text} : null);
  addTearDown(() => answer(null));
}

/// Types a new shirt for 15 and chooses every value: forty combinations.
Future<void> _shirts(WidgetTester tester) async {
  await tester.enterText(usesKey('stock-new-item-name'), 'Shirt');
  await tester.enterText(usesKey('stock-new-item-price'), '15');
  await usesTap(tester, 'stock-item-use-variants');
  for (final v in _values) {
    await usesTap(tester, 'stock-variants-value-$v');
  }
}

/// Types [text] into the field [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(usesKey(key));
  await tester.enterText(usesKey(key), text);
  await settleStock(tester);
}

/// What stands in the field [key].
String _in(WidgetTester tester, String key) =>
    tester.widget<EditableText>(find.descendant(of: usesKey(key), matching: find.byType(EditableText))).controller.text;

/// How visible the grey text [hint] is in the field [key]: 0 where it is not drawn.
double _seen(WidgetTester tester, String key, String hint) {
  final text = find.descendant(of: usesKey(key), matching: find.text(hint));
  if (text.evaluate().isEmpty) return 0;
  // the field keeps an unseen one in its place, faded out
  final fades = tester.widgetList<AnimatedOpacity>(find.ancestor(of: text.first, matching: find.byType(AnimatedOpacity)));
  return fades.fold(1, (least, f) => f.opacity < least ? f.opacity : least);
}

void main() {
  testWidgets('forty variants whose last code another item has: named at its line, repaired, the answer lost, saved once', (tester) async {
    final shop = _ShirtShop()
      ..takenCode = 'TAKEN'
      ..loses = 'variants';
    await usesOpen(tester, shop);
    await _shirts(tester);
    expect(tester.widget<Text>(usesKey('stock-variants-count')).data, usesEn.stockVariantsTicked('40', '40'));
    _copy(tester, '${[for (var i = 0; i < 39; i++) 'TS-${100 + i}', 'TAKEN'].join('\r\n')}\r\n');
    await usesTap(tester, 'stock-variants-paste-code');
    await _type(tester, 'stock-variant-7-price', '19');
    await usesTap(tester, 'stock-new-item-save');
    // the last line says it, and no other
    expect(find.descendant(of: usesKey('stock-variant-39-code'), matching: find.textContaining(usesEn.stockReasonCodeDuplicate)), findsOneWidget);
    expect(find.textContaining(usesEn.stockReasonCodeDuplicate), findsOneWidget);
    expect((shop.made, shop.kept.length, shop.held!.sellable), (1, 0, false), reason: 'none of the forty is there, and the item is not on sale');
    expect((_in(tester, 'stock-variant-0-code'), _in(tester, 'stock-variant-7-price'), _in(tester, 'stock-variant-39-code')), ('TS-100', '19', 'TAKEN'));

    await _type(tester, 'stock-variant-39-code', 'TS-139');
    await usesTap(tester, 'stock-new-item-save');
    expect(usesKey('stock-new-item-save'), findsOneWidget, reason: 'the answer got lost: the form stays');
    expect((shop.held!.sellable, _in(tester, 'stock-variant-39-code')), (false, 'TS-139'));

    await usesTap(tester, 'stock-new-item-save');
    expect(usesKey('stock-new-item-save'), findsNothing, reason: 'everything is saved');
    expect((shop.made, shop.kept.length, shop.kept.map((v) => v.id).toSet().length), (1, 40, 40));
    expect([for (final v in shop.kept) v.codes!.single.code], [for (var i = 0; i < 40; i++) 'TS-${100 + i}']);
    expect(shop.kept[7].values, {'colour': 'colour1', 'size': 'size4', 'cloth': 'cloth2'});
    expect((shop.kept[7].priceCents, shop.kept[8].priceCents), (1900, null));
    expect(shop.log.where((l) => l.startsWith('variants')), ['variants', 'variants again'], reason: 'the second one is the same request, which writes nothing');
    expect(shop.log.where((l) => l.startsWith('create')), hasLength(1));
    expect((shop.soldEarly, shop.log.where((l) => l.contains('sellable=true')).length, shop.log.last), (false, 1, 'settings sellable=true'));
  });

  testWidgets('somebody else changed the item meanwhile: it is told, what was typed stays, and the next Save has it', (tester) async {
    final shop = UsesShop();
    await usesOpen(tester, shop, stored: usesStored());
    await usesTap(tester, 'stock-variants-value-m');
    await _type(tester, 'stock-variant-0-price', '17');
    await _type(tester, 'stock-variant-1-code', '222');
    shop.held = usesStored(revision: 4);
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, isEmpty, reason: 'nothing is written over unseen');
    expect(find.textContaining(usesEn.stockItemFormMoved('|').split('|').first), findsOneWidget);
    expect((_in(tester, 'stock-variant-0-price'), _in(tester, 'stock-variant-1-code')), ('17', '222'));
    await usesTap(tester, 'stock-new-item-save');
    expect(shop.log, ['variants']);
    expect([for (final v in shop.kept) (v.id, v.priceCents, v.codes!.single.code)], [('v-s', 1700, '111'), ('v-0', null, '222')]);
  });

  testWidgets('a line without a price shows the price of the item in grey, and no longer once it has its own', (tester) async {
    await usesOpen(tester, UsesShop());
    await usesShirt(tester);
    expect(_seen(tester, 'stock-variant-0-price', '15'), 1);
    expect(_in(tester, 'stock-variant-0-price'), isEmpty, reason: 'it is shown, not typed');
    await _type(tester, 'stock-variant-0-price', '19');
    expect(_seen(tester, 'stock-variant-0-price', '15'), 0);
    await _type(tester, 'stock-variant-0-price', '');
    await _type(tester, 'stock-new-item-price', '16');
    expect(_seen(tester, 'stock-variant-0-price', '16'), 1, reason: 'it follows the price of the item');
  });

  testWidgets('closing without saving asks first, and nothing of the forty variants is stored', (tester) async {
    final shop = _ShirtShop();
    await usesOpen(tester, shop);
    await _shirts(tester);
    await tester.binding.handlePopRoute();
    await settleStock(tester);
    expect(usesKey('stock-new-item-save'), findsOneWidget); // the form is still there under the question
    await tester.tap(usesKey('unsaved-changes-discard'));
    await settleStock(tester);
    expect(usesKey('stock-new-item-save'), findsNothing);
    expect((shop.made, shop.log.isEmpty, shop.held), (0, true, null));
    expect(find.text(usesEn.stockItemKeptUnfinished('Shirt')), findsNothing);
  });

  testWidgets('the help symbol beside the values leads to the chapter about many sizes at once', (tester) async {
    await usesOpen(tester, _ShirtShop());
    await _shirts(tester);
    expect(find.byWidgetPredicate((w) => w is HelpDot && w.anchor == MoneyHelpAnchor.moneyStockSizes), findsOneWidget);
  });

  testWidgets('a column pasted into a field goes into the lines from there on, and it is said', (tester) async {
    await usesOpen(tester, _ShirtShop());
    await _shirts(tester);
    await _type(tester, 'stock-variant-1-code', 'A-1\r\nA-2\r\nA-3\r\n');
    expect([for (var i = 0; i < 5; i++) _in(tester, 'stock-variant-$i-code')], ['', 'A-1', 'A-2', 'A-3', '']);
    expect(tester.widget<Text>(usesKey('stock-variants-said')).data, '${usesEn.stockVariantsPasted(3)} ${usesEn.stockVariantsPasteShort(36)}');
    await _type(tester, 'stock-variant-2-price', '10\tB-1\n20\tB-2');
    expect([for (var i = 2; i < 4; i++) (_in(tester, 'stock-variant-$i-price'), _in(tester, 'stock-variant-$i-code'))], [('10', 'B-1'), ('20', 'B-2')]);
    // one cell copied from a spreadsheet ends with a line end: it is a code like any typed one
    await _type(tester, 'stock-variant-4-code', 'C-1\r\n');
    expect((_in(tester, 'stock-variant-4-code'), _in(tester, 'stock-variant-5-code')), ('C-1', ''));
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the whole form at $width in German with text twice as large: every field can be used', (tester) async {
      final shop = _ShirtShop()..drinks = usesDrinks();
      await usesOpen(tester, shop, size: Size(width, 1000), text: 2, locale: const Locale('de'));
      await _shirts(tester);
      await usesTap(tester, 'stock-item-use-lots');
      expect(tester.takeException(), isNull);
      for (final key in ['stock-variant-0-price', 'stock-variant-0-code', 'stock-variant-39-price', 'stock-variant-39-code']) {
        await _type(tester, key, '12');
        final field = tester.getRect(usesKey(key));
        expect(field.left >= 0 && field.right <= width, isTrue, reason: '$key lies in the window');
        expect(field.width, greaterThanOrEqualTo(160), reason: '$key has room for a price or a code in large letters');
        expect(usesKey(key).hitTestable(), findsOneWidget);
      }
      final tick = tester.getRect(usesKey('stock-variant-39-ticked')), price = tester.getRect(usesKey('stock-variant-39-price'));
      // large words need the room of a table twice, and the form is never that wide: the fields stand under the name at every
      // width, as on a phone, and nothing is cut
      expect(price.top, greaterThanOrEqualTo(tick.bottom));
      // without its tick the last one is not made, and its fields go
      await usesTap(tester, 'stock-variant-39-ticked');
      expect(usesKey('stock-variant-39-code'), findsNothing);
      await usesTap(tester, 'stock-new-item-save');
      expect(tester.takeException(), isNull);
      expect(shop.kept, hasLength(39));
    });
  }

  for (final (width, table) in [(390.0, false), (768.0, false), (1440.0, true)]) {
    testWidgets('at $width with text of the usual size the list is ${table ? 'a table' : 'a name over its two fields'}', (tester) async {
      await usesOpen(tester, _ShirtShop(), size: Size(width, 1000));
      await _shirts(tester);
      Rect at(String part) => tester.getRect(usesKey('stock-variant-0-$part'));
      final tick = at('ticked'), price = at('price'), code = at('code');
      expect(price.left >= tick.right, table, reason: '$tick, $price');
      expect(code.left, greaterThan(price.right), reason: 'price and code stand beside each other');
      for (final field in [price, code]) {
        expect(field.width, greaterThanOrEqualTo(110));
        expect(field.right, lessThanOrEqualTo(width));
      }
    });
  }
}
