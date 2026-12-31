// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a sale on a project, on a phone and at the desk: an item from the stock fills the name, the unit and the
// price before VAT and leaves what the person typed; the total is shown; a refusal and a price that could not be read
// are said at their field.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessChargesVatProvider;
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/projects/presentation/project_price_vat.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart' show stockConfigCommandsProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_schema_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The stock: a chair and a lamp, and the lamp has two variants.
class _Stock implements InvoiceGoodsCatalogue {
  /// Whether the chair is sold; the lamp always is.
  bool sellsChairs = true;

  @override
  Future<List<InvoiceGoodsItem>> items(String workspaceId) async => [
    InvoiceGoodsItem(id: 'chair', name: 'Oak chair', unit: 'piece', sellable: sellsChairs),
    const InvoiceGoodsItem(id: 'lamp', name: 'Lamp', unit: 'piece'),
  ];
}

/// How the stock keeps those items: no units of their own.
class _Config extends Fake implements StockConfigCommands {
  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => null;

  @override
  Future<List<StockVariant>> variants(String workspaceId, String itemId) async => [
    if (itemId == 'lamp')
      for (final name in ['Red', 'Blue'])
        StockVariant(id: name.toLowerCase(), values: const {}, priceCents: null, active: true, label: name),
  ];
}

/// The configured price of everything: [price], 144.00 at first; with [fails], none can be read.
class _Prices implements LinePriceReader {
  _Prices({this.fails = false});

  final bool fails;
  final asked = <LinePriceQuestion>[];

  /// The price of one, with its VAT.
  String price = '144.00';

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    asked.add(question);
    if (fails) throw Exception('SocketException: Connection reset by peer');
    return ConfiguredLinePrice(price: LinePrice.none, unitPrice: price);
  }
}

/// Opens the form of a new sale over [door] in a window of [size], in a business that keeps stock unless not [stock].
Future<void> _open(
  WidgetTester tester,
  FakeProjectDoor door, {
  Size size = const Size(1440, 900),
  _Prices? prices,
  bool stock = true,
  bool chargesVat = true,
  int? schema = projectPriceWithVatSince,
  _Stock? goods,
}) async {
  await pumpProjects(
    tester,
    door,
    at: '${Routes.moneyProjects}/p-1?part=work',
    size: size,
    features: {WorkspaceFeature.standaloneInvoicing, if (stock) WorkspaceFeature.stockManagement},
    more: [
      invoiceGoodsCatalogueProvider.overrideWithValue(goods ?? _Stock()),
      businessChargesVatProvider.overrideWithValue(chargesVat),
      currentWorkspaceSchemaProvider.overrideWithValue(schema),
      linePriceReaderProvider.overrideWithValue(prices ?? _Prices()),
      vatRatesProvider.overrideWith(
        (ref) async => const [VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true)],
      ),
      stockConfigCommandsProvider.overrideWithValue(_Config()),
    ],
  );
  await openPart(tester, en.projectsTabWork);
  await tester.tap(find.byKey(const ValueKey('project-add-sale')));
  await settle(tester);
}

/// Picks [name] in the field keyed [key].
Future<void> _pick(WidgetTester tester, String key, String name) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await settle(tester);
  await tester.tap(find.text(name).last);
  await settle(tester);
}

/// Types [text] into the project field [name].
Future<void> _type(WidgetTester tester, String name, String text) async {
  await tester.enterText(
    find.descendant(of: find.byKey(ValueKey('project-field-$name')), matching: find.byType(EditableText)),
    text,
  );
  await settle(tester);
}

/// What stands in the project field [name].
String _held(WidgetTester tester, String name) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(ValueKey('project-field-$name')), matching: find.byType(EditableText)),
    )
    .controller
    .text;

/// Saves the form and answers what was sent.
Future<List<ProjectRow>> _save(WidgetTester tester, FakeProjectDoor door) async {
  await tester.ensureVisible(find.byKey(const ValueKey('project-editor-save')));
  await tester.tap(find.byKey(const ValueKey('project-editor-save')));
  await settle(tester);
  return [for (final c in door.callsOf('add')) c.$2];
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('${size.width.toInt()}: an item fills the name, the unit and the price with its VAT', (tester) async {
      final door = FakeProjectDoor(), prices = _Prices();
      await _open(tester, door, size: size, prices: prices);
      await _pick(tester, 'project-field-item', 'Oak chair');
      expect(_held(tester, 'label'), 'Oak chair');
      expect(_held(tester, 'sell'), '144', reason: 'as the item is priced, with 20 % VAT in it');
      expect(_held(tester, 'quantity'), '1');
      expect(prices.asked.single.memberId, 'c-1');
      expect(find.text('Price and cost are for one unit.'), findsOneWidget);
      await _type(tester, 'quantity', '4');
      expect(find.textContaining('€576.00 ${en.standaloneInvoiceLineGrossMark}'), findsOneWidget);
      expect(tester.takeException(), isNull);
      final sent = (await _save(tester, door)).single;
      expect(
        [sent['item'], sent['quantity'], sent['unit'], sent['sell'], sent['sell_gross'], sent['label']],
        ['chair', '4', 'piece', '144', true, 'Oak chair'],
      );
    });
  }

  testWidgets('on a server that keeps no price with VAT in it an item fills the price before VAT', (tester) async {
    final door = FakeProjectDoor();
    await _open(tester, door, schema: projectPriceWithVatSince - 1);
    await _pick(tester, 'project-field-item', 'Oak chair');
    expect(_held(tester, 'sell'), '120', reason: '144.00 with 20 % VAT');
    final sent = (await _save(tester, door)).single;
    expect((sent['sell'], sent.containsKey('sell_gross')), ('120', false));
  });

  testWidgets('what the person typed stays, and what an item filled in goes with it', (tester) async {
    final door = FakeProjectDoor();
    await _open(tester, door);
    await _type(tester, 'label', 'My chair');
    await _pick(tester, 'project-field-item', 'Oak chair');
    expect(_held(tester, 'label'), 'My chair');
    await _pick(tester, 'project-field-item', en.standaloneInvoiceLineNoGoods);
    expect(_held(tester, 'sell'), isEmpty);
    await _type(tester, 'sell', '99');
    await _pick(tester, 'project-field-item', 'Lamp');
    expect([_held(tester, 'label'), _held(tester, 'sell')], ['My chair', '99']);
  });

  testWidgets('another day asks for the price of that day, and a typed one stays', (tester) async {
    final prices = _Prices();
    await _open(tester, FakeProjectDoor(), prices: prices);
    await _pick(tester, 'project-field-item', 'Oak chair');
    final first = prices.asked.length;
    prices.price = '168.00';
    await _type(tester, 'day', '01/15/2027');
    expect(prices.asked.skip(first).map((q) => q.onDate), [DateTime(2027, 1, 15)]);
    expect(_held(tester, 'sell'), '168');
    await _type(tester, 'sell', '99');
    await _type(tester, 'day', '01/16/2027');
    expect(_held(tester, 'sell'), '99');
  });

  testWidgets('an item with variants needs one, and the refusal stands at the field', (tester) async {
    final door = FakeProjectDoor();
    door.failures['add'] = Refusal(
      code: DkCode.dkg11,
      message: 'refused',
      details: jsonEncode({'field': 'variant', 'reason': 'missing'}),
    );
    await _open(tester, door);
    await _pick(tester, 'project-field-item', 'Lamp');
    await _save(tester, door);
    expect(find.text(en.standaloneInvoiceLineVariantHint), findsWidgets);
    door.failures.clear();
    await _pick(tester, 'project-field-variant', 'Red');
    expect((await _save(tester, door)).last['variant'], 'red');
  });

  testWidgets('a price that could not be read is said, and one typed is filed', (tester) async {
    final door = FakeProjectDoor();
    await _open(tester, door, prices: _Prices(fails: true));
    await _pick(tester, 'project-field-item', 'Oak chair');
    expect(find.text(en.linePriceUnread), findsOneWidget);
    await _type(tester, 'sell', '110');
    expect(find.text(en.linePriceUnread), findsNothing);
    expect((await _save(tester, door)).single['sell'], '110');
  });

  testWidgets('a business that charges no VAT takes the price as it is', (tester) async {
    await _open(tester, FakeProjectDoor(), chargesVat: false);
    await _pick(tester, 'project-field-item', 'Oak chair');
    expect(_held(tester, 'sell'), '144');
  });

  testWidgets('an item taken off sale while the form is open stays on it and says so, and is not offered again', (tester) async {
    final goods = _Stock();
    await _open(tester, FakeProjectDoor(), goods: goods);
    await _pick(tester, 'project-field-item', 'Oak chair');
    expect(find.text(en.lineItemNotSold), findsNothing);
    goods.sellsChairs = false;
    ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('project-field-item')))).invalidate(invoiceGoodsItemsProvider);
    await settle(tester);
    expect(find.text(en.lineItemNotSold), findsOneWidget);
    expect(find.text('Oak chair'), findsWidgets);
    await _pick(tester, 'project-field-item', 'Lamp');
    expect(find.text(en.lineItemNotSold), findsNothing);
    await tester.tap(find.byKey(const ValueKey('project-field-item')));
    await settle(tester);
    expect(find.text('Oak chair'), findsNothing);
  });

  testWidgets('without stock a sale has a quantity and a unit; left empty nothing is sent of them', (tester) async {
    final door = FakeProjectDoor();
    await _open(tester, door, stock: false);
    expect(find.byKey(const ValueKey('project-field-item')), findsNothing);
    expect(find.byKey(const ValueKey('project-field-quantity')), findsOneWidget);
    await _type(tester, 'label', 'Moodboard');
    await _type(tester, 'sell', '450');
    final sent = (await _save(tester, door)).single;
    expect(sent.keys.toSet().intersection({'quantity', 'unit', 'item', 'variant'}), isEmpty);
  });

  testWidgets('an older server is not asked for goods', (tester) async {
    await _open(tester, FakeProjectDoor(entries: [entry('a', 'Sale')]));
    expect(find.byKey(const ValueKey('project-field-quantity')), findsNothing);
    expect(find.byKey(const ValueKey('project-field-item')), findsNothing);
  });
}
