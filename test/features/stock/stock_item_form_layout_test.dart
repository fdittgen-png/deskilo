// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods as it stands on a phone, a tablet and a desk: what is side by side, that nothing scrolls at 900
// px with "More" closed, that every control is as high as a finger needs; "Try again" where a list was not read; and
// a price in a currency without cents or with three decimals, which is read back as the number it was.
import 'package:deskilo/features/stock/application/stock_item_save.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/domain/stock_service_creator.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/stock_item_form.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show vatSplit;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import '../../ux/experience_guards.dart' show loadRealFonts;

final _en = AppLocalizationsEn();

/// Every port of the form in one; it keeps the changes of the service it was sent.
class _Ports implements StockServiceCreator, StockConfigCommands, StockRegistry {
  final changes = <StockServiceChange>[];

  /// The settings as they were saved last; null while none were.
  StockItemConfig? saved;

  @override
  Future<StockSaved> saveItem(String workspaceId, StockItemConfig config, String requestId) async {
    saved = config;
    return (id: config.itemId, revision: config.revision + 1, replayed: false);
  }

  @override
  int beforeVat(int grossCents, double percent) => vatSplit(grossCents, percent).netCents;

  @override
  Future<void> change(String itemId, StockServiceChange change, {required StockServiceFacts seen}) async => changes.add(change);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _main = StockPlaceConfig(id: 'p-main', revision: 1, kind: 'warehouse', code: 'MAIN', name: 'Main', barcode: null, parentId: null, active: true, virtual: false, addressPath: 'MAIN');

const _beer = StockItemConfig(
  itemId: 'i-1', revision: 1, stockable: true, purchasable: true, sellable: true, inventoryUnit: 'piece', tracking: 'none',
  shelfLifeDays: null, units: [], codes: [],
);

/// The beer while it is not sold.
const _kept = StockItemConfig(
  itemId: 'i-1', revision: 1, stockable: true, purchasable: true, sellable: false, inventoryUnit: 'piece', tracking: 'none',
  shelfLifeDays: null, units: [], codes: [],
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// A list that cannot be read the first [failures] times.
Future<StockFormRead<T>> _list<T>(List<T> value, int failures) async {
  var left = failures;
  final list = StockFormRead<T>(() async => left-- > 0 ? throw StateError('not read') : value);
  await list.read();
  return list;
}

/// Opens the form for the beer priced [price] in [currency]; without a price for a new item.
Future<_Ports> _open(
  WidgetTester tester,
  Size size, {
  int? price,
  String currency = 'EUR',
  int ratesFail = 0,
  int placesFail = 0,
  StockItemConfig config = _beer,
}) async {
  final ports = _Ports();
  final vat = await _list<StockVatChoice>(const [(id: 'vat-std', label: 'Standard', percent: 20)], ratesFail);
  final places = await _list(const [_main], placesFail);
  final values = StockItemValues(name: 'Beer', priceCents: price ?? 0, vatRateId: '', unit: 'piece', sellable: config.sellable);
  await pumpApp(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          key: const ValueKey('open'),
          onPressed: () => StockItemForm.show(
            context,
            price == null
                ? StockItemSave(services: ports, commands: ports, registry: ports, workspaceId: 'ws-1')
                : StockItemSave(services: ports, commands: ports, registry: ports, workspaceId: 'ws-1', itemId: 'i-1', stored: values, config: config),
            StockItemFormSetup(
              vat: vat,
              places: places,
              separator: '-',
              currency: currency,
              unit: 'piece',
              units: pickableUnits(builtInUnits, unitsOn: false),
            ),
            start: price == null ? null : (values: values, config: config),
            onServiceSettings: price == null ? null : () async {},
          ),
          child: const Text('open'),
        ),
      ),
    ),
    size: size,
  );
  await tester.tap(_key('open'));
  await settleStock(tester);
  return ports;
}

/// Whether the control [right] stands beside [left].
bool _beside(WidgetTester tester, String left, String right) =>
    tester.getRect(_key('stock-new-item-$right')).left >= tester.getRect(_key('stock-new-item-$left')).right;

void main() {
  // whether two labels fit side by side is asked of the letters a person sees
  setUpAll(loadRealFonts);

  testWidgets('390 wide: the price and the rate share a row', (tester) async {
    await _open(tester, const Size(390, 844), price: 500);
    expect(_beside(tester, 'price', 'vat'), isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final width in [768.0, 1440.0]) {
    testWidgets('${width.round()} wide: two columns, and nothing scrolls at 900 high', (tester) async {
      await _open(tester, Size(width, 900), price: 500);
      expect(_beside(tester, 'price', 'vat'), isTrue);
      expect(_beside(tester, 'unit', 'barcode'), isTrue);
      final scroll = find.ancestor(of: _key('stock-new-item-name'), matching: find.byType(Scrollable)).first;
      expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0);
    });
  }

  for (final size in const [Size(390, 844), Size(768, 900), Size(1440, 900)]) {
    testWidgets('${size.width.round()} wide: every control is at least 48 high, also under More', (tester) async {
      await _open(tester, size, price: 500);
      await tester.ensureVisible(_key('stock-item-form-more'));
      await tester.tap(_key('stock-item-form-more'));
      await settleStock(tester);
      for (final key in [
        for (final k in ['name', 'price', 'vat', 'unit', 'barcode', 'home', 'save']) 'stock-new-item-$k',
        for (final k in ['more', 'description', 'sale-unit', 'service-settings']) 'stock-item-form-$k',
      ]) {
        expect(tester.getSize(_key(key)).height, greaterThanOrEqualTo(48), reason: key);
      }
    });
  }

  testWidgets('rates that could not be read say so, and Try again brings them', (tester) async {
    await _open(tester, const Size(390, 844), ratesFail: 1);
    expect(_key('stock-item-form-vat-failed'), findsOneWidget);
    expect(_key('stock-new-item-vat'), findsNothing);
    await tester.enterText(_key('stock-new-item-name'), 'Oat bar');
    await tester.enterText(_key('stock-new-item-price'), '2.50');
    await tester.tap(_key('stock-new-item-save'));
    await settleStock(tester);
    expect(find.text(_en.stockReadFailed), findsWidgets, reason: 'no item is made at a rate nobody could see');
    await tester.tap(find.descendant(of: _key('stock-item-form-vat-failed'), matching: find.byType(TextButton)));
    await settleStock(tester);
    expect(_key('stock-item-form-vat-failed'), findsNothing);
    expect(_key('stock-new-item-vat'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Oat bar'), findsOneWidget, reason: 'what was typed stays');
  });

  testWidgets('places that could not be read say so, and Try again brings them with the only one preset', (tester) async {
    await _open(tester, const Size(390, 844), placesFail: 1);
    expect(_key('stock-item-form-places-failed'), findsOneWidget);
    await tester.tap(find.descendant(of: _key('stock-item-form-places-failed'), matching: find.byType(TextButton)));
    await settleStock(tester);
    expect(_key('stock-item-form-places-failed'), findsNothing);
    expect(find.descendant(of: _key('stock-new-item-home'), matching: find.text('MAIN')), findsWidgets);
  });

  testWidgets('once stock has moved the unit is shown, cannot be chosen, and says since when', (tester) async {
    await _open(tester, const Size(390, 844), price: 500, config: _beer.withMovedSince(DateTime.utc(2026, 12, 3, 9)));
    expect(find.text(_en.stockItemUnitStays('Dec 3, 2026')), findsOneWidget);
    await tester.ensureVisible(_key('stock-new-item-unit'));
    await tester.tap(_key('stock-new-item-unit'), warnIfMissed: false);
    await settleStock(tester);
    expect(find.text('kg'), findsNothing, reason: 'no list opens');
  });

  testWidgets('an item that is sold asks for a price that was taken away', (tester) async {
    final sold = await _open(tester, const Size(390, 844), price: 500);
    await tester.enterText(_key('stock-new-item-price'), '');
    await tester.tap(_key('stock-new-item-save'));
    await settleStock(tester);
    expect(find.text(_en.stockItemPriceAsk), findsOneWidget);
    expect(sold.changes, isEmpty);
  });

  testWidgets('an item that was not sold is asked for its price when it is put on sale: its stored 0 is nobody\'s price', (tester) async {
    final ports = await _open(tester, const Size(390, 844), price: 0, config: _kept);
    expect(_key('stock-new-item-price'), findsNothing);
    await tester.tap(_key('stock-item-form-sold'));
    await settleStock(tester);
    await tester.tap(_key('stock-new-item-save'));
    await settleStock(tester);
    expect(find.text(_en.stockItemPriceAsk), findsOneWidget);
    expect(ports.changes, isEmpty, reason: 'nothing is sent');
  });

  testWidgets('taken off sale an item keeps its price: it is not shown, and stands in the field when it is sold again', (tester) async {
    final off = await _open(tester, const Size(390, 844), price: 500);
    await tester.tap(_key('stock-item-form-sold'));
    await settleStock(tester);
    expect(_key('stock-new-item-price'), findsNothing);
    await tester.tap(_key('stock-item-form-sold'));
    await settleStock(tester);
    expect(find.widgetWithText(TextField, '5.00'), findsOneWidget, reason: 'off and on again');
    await tester.tap(_key('stock-item-form-sold'));
    await settleStock(tester);
    await tester.tap(_key('stock-new-item-save'));
    await settleStock(tester);
    expect(off.saved?.sellable, isFalse);
    expect(off.changes, isEmpty, reason: 'the price that is stored is left alone');
  });

  testWidgets('an item that is not sold but has a price shows it again when it is put on sale', (tester) async {
    await _open(tester, const Size(390, 844), price: 500, config: _kept);
    expect(_key('stock-new-item-price'), findsNothing);
    await tester.tap(_key('stock-item-form-sold'));
    await settleStock(tester);
    expect(find.widgetWithText(TextField, '5.00'), findsOneWidget);
  });

  for (final (currency, minor, shown) in [('JPY', 500, '500'), ('KWD', 1250, '1.250'), ('EUR', 1250, '12.50')]) {
    testWidgets('a price in $currency is read back as it is stored, and a new one in its own minor units', (tester) async {
      final ports = await _open(tester, const Size(1440, 900), price: minor, currency: currency);
      expect(find.widgetWithText(TextField, shown), findsOneWidget);
      await tester.enterText(_key('stock-new-item-name'), 'Ale');
      await tester.tap(_key('stock-new-item-save'));
      await settleStock(tester);
      expect((ports.changes.single.name, ports.changes.single.priceCents), ('Ale', null), reason: 'the price did not change');
    });
  }
}
