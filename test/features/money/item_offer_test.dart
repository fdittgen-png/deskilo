// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is sold is offered where something is sold, what is bought where something is bought. A line keeps an item that
// left the offer and says so while the document can be changed; the choices of a new line do not have it. At a phone, a
// tablet and a desk width, with larger letters and in German too.
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/invoice_services.dart';
import 'package:deskilo/features/money/domain/item_offer.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/standalone/line_goods_field.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_item_fields.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_form.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_lines_editor.dart';
import 'package:deskilo/features/money/providers/goods_form_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart' show ServiceItemCatalogue;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

const _bar = InvoiceGoodsItem(id: 'bar', name: 'Oat bar', unit: 'piece');
const _cloths = InvoiceGoodsItem(id: 'cloths', name: 'Cleaning cloths', unit: 'piece', sellable: false);

/// An item of the catalogue; goods unless [goods] is off.
ServiceItem _item(String id, String name, {bool goods = true, bool active = true, bool bought = true, bool sold = true}) => ServiceItem(
  id: id, workspaceId: 'ws', name: name, priceCents: 900, active: active, stockable: goods, purchasable: bought, sellable: sold,
);

final _items = [
  _item('beer', 'Beer'),
  _item('mug', 'Own mug', bought: false),
  _item('jam', 'Own jam', bought: false),
  _item('print', 'Printing', goods: false, bought: false),
];

Finder _key(String key) => find.byKey(ValueKey(key));

/// Frames enough for a list or an answer to arrive (bounded: no settling loop).
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Shows what [child] builds, with larger letters, in [locale]; [held] is what the person may do, [goods] the form for new
/// goods where stock is kept, [stock] whether it is kept at all.
Future<void> _show(
  WidgetTester tester,
  Widget Function(VoidCallback refresh) child, {
  Size size = const Size(390, 844),
  String locale = 'en',
  Set<WorkspacePermission> held = const {},
  NewGoodsForm? goods,
  bool stock = true,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: StatefulBuilder(builder: (context, setState) => child(() => setState(() {}))),
      ),
    ),
    size: size,
    locale: Locale(locale),
    textScale: 1.3,
    overrides: [
      servicesProvider.overrideWith((ref) async => _items),
      newGoodsFormProvider.overrideWithValue(goods),
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue({if (stock) WorkspaceFeature.stockManagement}),
      enabledFeatureKeysProvider.overrideWithValue({if (stock) WorkspaceFeature.stockManagement.name, WorkspaceFeature.purchaseAnalytics.name}),
      pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece')]),
      itemOrderUnitsProvider.overrideWith(
        (ref, key) async => const ItemOrderUnits(units: [LineUnit(code: 'piece')], defaultUnit: 'piece', inventoryUnit: 'piece'),
      ),
    ],
  );
  await _frames(tester);
}

/// A line of a draft that has the article [id]; [codes] shows the article as a quote or an order does.
Widget _saleLine(StandaloneLineForm form, VoidCallback refresh, {bool enabled = true, CodesByArticle? codes, List<InvoiceService> services = const []}) => StandaloneLineEditor(
  index: 0,
  services: services,
  form: form..more.value = true,
  rates: const [],
  goods: const [_bar, _cloths],
  customerCodes: codes,
  workspaceId: 'ws',
  enabled: enabled,
  onChanged: refresh,
  onRemove: null,
);

/// An order whose only line has the item [id].
PurchaseOrderForm _order(String? id) {
  final form = PurchaseOrderForm(null, _items, 'EUR', 'en', workspaceId: 'ws')..itemIds[0] = id;
  addTearDown(form.dispose);
  return form;
}

void main() {
  // whether a sentence fits is asked of the letters a person sees
  setUpAll(loadRealFonts);

  test('goods that are sold are offered for sale; a line says when its item left the sale, never before a read', () {
    expect([for (final g in ItemOffer.toSell(const [_bar, _cloths])) g.id], ['bar']);
    expect(ItemOffer.leftSale(const [_bar, _cloths], 'cloths'), isTrue);
    expect(ItemOffer.leftSale(const [_bar], 'switched-off'), isTrue, reason: 'an item that is not active is not read at all');
    expect(ItemOffer.leftSale(const [_bar], 'bar'), isFalse);
    expect(ItemOffer.leftSale(const [], 'bar'), isFalse, reason: 'nothing was read');
    expect(ItemOffer.leftSale(const [_bar], null), isFalse);
  });

  test('goods that are bought and every active service are offered to a purchase', () {
    expect([for (final i in ItemOffer.toBuy(_items)) i.id], ['beer', 'print']);
    expect(ItemOffer.toBuy([_item('old', 'Old', active: false)]), isEmpty);
    expect(ItemOffer.notBought(_items), 2);
    expect((ItemOffer.leftPurchase(_items, 'mug'), ItemOffer.leftPurchase(_items, 'print')), (true, false));
    expect(ItemOffer.leftPurchase(const [], 'mug'), isFalse);
  });

  test('a service is offered for sale as long as it is active, whatever its switches say', () async {
    final printing = _item('print', 'Printing', goods: false, sold: false);
    expect((ItemOffer.sells(printing), ItemOffer.sells(_item('mug', 'Own mug', sold: false))), (true, false));
    final offered = await ServiceItemCatalogue((_) async => [printing, _item('old', 'Old', goods: false, active: false)]).services('ws');
    expect([for (final s in offered) s.id], ['print']);
  });

  test('the read of an item says whether it is sold; a server that does not say it sells it', () {
    expect(InvoiceGoodsItem.fromJson(const {'id': 'a', 'name': 'A', 'inventory_unit': 'piece', 'sellable': false}).sellable, isFalse);
    expect(InvoiceGoodsItem.fromJson(const {'id': 'a', 'name': 'A', 'inventory_unit': 'piece'}).sellable, isTrue);
  });

  testWidgets('a new line of an invoice offers what is sold only', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    await _show(tester, (refresh) => _saleLine(form, refresh));
    await tester.tap(_key('standalone-line-0-goods'));
    await _frames(tester);
    expect(find.text('Oat bar'), findsWidgets);
    expect(find.text('Cleaning cloths'), findsNothing);
  });

  testWidgets('the list of a quote offers what is sold only, and its line keeps the name of an item that is not', (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    final form = StandaloneLineForm()..sell(_cloths);
    addTearDown(form.dispose);
    await _show(tester, (refresh) => _saleLine(form, refresh, codes: const {}));
    expect(find.text('Cleaning cloths'), findsWidgets);
    expect(find.text(l.lineItemNotSold), findsOneWidget);
    await tester.tap(_key('standalone-line-0-goods'));
    await _frames(tester);
    expect(_key('line-goods-bar'), findsOneWidget);
    expect(_key('line-goods-cloths'), findsNothing);
  });

  testWidgets('a document that cannot be changed says nothing of what is no longer sold', (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    final form = StandaloneLineForm()..sell(_cloths);
    addTearDown(form.dispose);
    await _show(tester, (refresh) => _saleLine(form, refresh, enabled: false));
    expect(find.text(l.lineItemNotSold), findsNothing);
  });

  testWidgets('a line keeps a service that is not active any more, and says so while it can be changed', (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    const offered = [InvoiceService(id: 'print', name: 'Printing', priceCents: 900)];
    for (final (enabled, notes) in [(true, findsOneWidget), (false, findsNothing)]) {
      final form = StandaloneLineForm()..pick(const InvoiceService(id: 'old', name: 'Binding', priceCents: 500), priceText: '5');
      addTearDown(form.dispose);
      await _show(tester, (refresh) => _saleLine(form, refresh, enabled: enabled, services: offered));
      expect(find.text('Binding'), findsWidgets);
      expect(find.text(l.lineItemNotSold), notes);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a purchase order offers what is bought; the way to the items is there for whoever may see them', (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    final form = _order(null);
    await _show(tester, (refresh) => PurchaseOrderLinesEditor(form: form, asTable: false, refresh: refresh));
    expect(find.text(l.purchaseOrderItemsNotBought(2)), findsOneWidget);
    expect(_key('purchase-order-not-bought-items'), findsNothing);
    await tester.tap(_key('purchase-order-item-0'));
    await _frames(tester);
    expect(find.text('Beer'), findsWidgets);
    expect(find.text('Printing'), findsWidgets, reason: 'a service is offered as before');
    expect(find.text('Own mug'), findsNothing);
  });

  testWidgets('an order offers new items to whoever may make them only, and goods where stock is kept', (tester) async {
    Future<String?> leave(BuildContext context, WidgetRef ref, {required String workspaceId}) async => null;
    for (final (held, goods, item, service) in [
      (const <WorkspacePermission>{}, leave, findsNothing, findsNothing),
      (const {WorkspacePermission.manageServices}, null, findsWidgets, findsNothing),
      (const {WorkspacePermission.manageServices}, leave, findsWidgets, findsWidgets),
    ]) {
      final form = _order(null);
      await _show(tester, (refresh) => PurchaseOrderLinesEditor(form: form, asTable: false, refresh: refresh), held: held, goods: goods);
      await tester.tap(_key('purchase-order-item-0'));
      await _frames(tester);
      expect(_key('purchase-order-item-new-0'), item);
      expect(_key('purchase-order-service-new-0'), service);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('who makes services and not goods is offered a "New service" where stock is kept, a "New item" where it is not', (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    for (final (stock, words, never) in [(true, l.servicesNew, l.stockItemNewTitle), (false, l.stockItemNewTitle, l.servicesNew)]) {
      final form = _order(null);
      await _show(
        tester,
        (refresh) => PurchaseOrderLinesEditor(form: form, asTable: false, refresh: refresh),
        held: const {WorkspacePermission.manageServices},
        stock: stock,
      );
      await tester.tap(_key('purchase-order-item-0'));
      await _frames(tester);
      expect(find.descendant(of: _key('purchase-order-item-new-0'), matching: find.text(words), matchRoot: true), findsWidgets, reason: 'stock kept: $stock');
      expect(find.text(never), findsNothing, reason: 'stock kept: $stock');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a line of a supplier\'s bill keeps an item that is no longer bought and says so', (tester) async {
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    final entry = ValueNotifier<PurchaseItemEntry>((itemId: 'mug', quantity: '1', unit: 'piece'));
    addTearDown(entry.dispose);
    await _show(tester, (_) => PurchaseItemFields(workspaceId: 'ws', entry: entry));
    expect(find.text('Own mug'), findsWidgets);
    expect(find.text(l.lineItemNotBought), findsOneWidget);
    await tester.tap(_key('purchase-item'));
    await _frames(tester);
    expect(find.text('Own jam'), findsNothing);
  });

  for (final (width, locale) in [(390.0, 'en'), (390.0, 'de'), (768.0, 'de'), (1440.0, 'de')]) {
    testWidgets('${width.round()} wide in $locale: both notes stand under their items and nothing overflows', (tester) async {
      final l = await AppLocalizations.delegate.load(Locale(locale));
      final size = Size(width, 900);
      final sale = StandaloneLineForm()..sell(_cloths);
      addTearDown(sale.dispose);
      await _show(tester, (refresh) => _saleLine(sale, refresh), size: size, locale: locale);
      expect(find.text(l.lineItemNotSold), findsOneWidget);
      expect(find.text('Cleaning cloths'), findsWidgets);
      expect(tester.takeException(), isNull);

      final order = _order('mug');
      await _show(
        tester,
        (refresh) => PurchaseOrderLinesEditor(form: order, asTable: width > 1000, refresh: refresh),
        size: size, locale: locale, held: const {WorkspacePermission.viewStock},
      );
      expect(find.text(l.lineItemNotBought), findsOneWidget);
      expect(find.text('Own mug'), findsWidgets);
      expect(tester.getSize(_key('purchase-order-not-bought-items')).height, greaterThanOrEqualTo(48));
      // the sentence starts where "Add a line" starts; the button narrows its own space with larger letters, by a few points
      expect(
        tester.getTopLeft(find.text(l.purchaseOrderItemsNotBought(2))).dx,
        moreOrLessEquals(tester.getTopLeft(find.descendant(of: _key('purchase-order-add-line'), matching: find.byIcon(Icons.add))).dx, epsilon: 4),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
