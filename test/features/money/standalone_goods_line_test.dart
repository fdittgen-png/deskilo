// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4433 -- a line of an invoice may sell an item kept in stock: choosing it makes the line a goods line (its unit is the
// item's and cannot be changed, an empty description takes the item's name), an item tracked piece by piece asks for
// the tags of the pieces, and choosing "no goods" gives the line back to the free text. The line editor stays whole on
// a phone and on a desktop window.
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/document_customer_field.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/item_rates_provider.dart';
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';
import '../../helpers/unit_line_prices.dart';
import '../../ux/experience_guards.dart';

const _coffee = InvoiceGoodsItem(id: 'item-coffee', name: 'Coffee beans', unit: 'kg');
const _phone = InvoiceGoodsItem(id: 'item-phone', name: 'Phone', unit: 'piece', byPiece: true);

/// Pumps a line editor over [form] offering [_coffee] and [_phone], and hands back the context to save with.
Future<BuildContext> _pump(WidgetTester tester, StandaloneLineForm form, {required Size size, List<Override> overrides = const [], Map<String, String> prices = const {}}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext context;
  VoidCallback rebuild = () {};
  final pricing = unitLinePrices(prices, context: () => context, changed: () => rebuild());
  addTearDown(pricing.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (c, setState) {
              context = c;
              rebuild = () => setState(() {});
              return StandaloneLineEditor(
                index: 0,
                form: form,
                rates: const [],
                goods: const [_coffee, _phone],
                pieces: true,
                workspaceId: 'ws',
                pricing: pricing,
                onChanged: () => setState(() {}),
                onRemove: null,
              );
            },
          ),
        ),
      ),
    ),
    ),
  );
  return context;
}

Future<void> _choose(WidgetTester tester, String name) async {
  await openLine(tester, 0);
  await tester.tap(find.byKey(const ValueKey('standalone-line-0-goods')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

final _en = AppLocalizationsEn();

/// The server's prices: the beer is 4.00, 3.80 for one customer; the magnesium 9.50.
class _Prices implements LinePriceReader {
  final asked = <LinePriceQuestion>[];
  bool down = false;

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    asked.add(question);
    if (down) throw StateError('unreached');
    if (question.itemId == 'item-magnesium') {
      return const ConfiguredLinePrice(unitPrice: '9.5', price: LinePrice(LinePriceSource.list, listUnitPrice: '9.5'));
    }
    return question.memberId == 'm-agreed'
        ? const ConfiguredLinePrice(unitPrice: '3.8', price: LinePrice(LinePriceSource.negotiatedPrice, listUnitPrice: '4'))
        : const ConfiguredLinePrice(unitPrice: '4', price: LinePrice(LinePriceSource.list, listUnitPrice: '4'));
  }
}

/// A few bounded frames: enough for the reads of one choice.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the new invoice of a business selling a beer at 20 % and magnesium at 5.5 %, or the saved [draft] line.
Future<_Prices> _openInvoice(
  WidgetTester tester, {
  Size size = const Size(900, 2400),
  ({bool exempt, String wording})? noVat,
  StandaloneLine? draft,
  Set<String> features = const {'billingCustomers', 'standaloneInvoicing', 'stockManagement', 'customerQuotes'},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final prices = _Prices();
  await pumpApp(
    tester,
    StandaloneInvoiceScreen(
      projectDraft: draft == null
          ? null
          : {
              'draft_id': 'd-1',
              'revision': 1,
              'customer': 'm-other',
              'day': '2026-12-01',
              'due': '2026-12-31',
              'reference': '',
              'order': '',
              'lines': [draft.toWire()],
            },
    ),
    overrides: replacingOverrides(standardTestOverrides(), [
      enabledFeatureKeysProvider.overrideWithValue(features),
      linePriceReaderProvider.overrideWithValue(prices),
      invoiceGoodsItemsProvider.overrideWith(
        (ref, ws) async => const [
          InvoiceGoodsItem(id: 'item-beer', name: 'Garrigue 33 cl', unit: 'piece'),
          InvoiceGoodsItem(id: 'item-magnesium', name: 'Magnesium', unit: 'piece'),
        ],
      ),
      itemRatesInForceProvider.overrideWith(
        (ref, ws) async => const {'item-beer': (sale: 'r-20', purchase: null), 'item-magnesium': (sale: 'r-55', purchase: null)},
      ),
      vatRatesProvider.overrideWith(
        (ref) async => const [
          VatRate(id: 'r-20', label: 'Normal', percent: 20, isDefault: true),
          VatRate(id: 'r-55', label: 'Reduced', percent: 5.5),
        ],
      ),
      businessNoVatProvider.overrideWithValue(noVat),
      itemOrderUnitsProvider.overrideWith((ref, key) async => const ItemOrderUnits(units: [LineUnit(code: 'piece', unEceCode: 'C62')], saleUnit: 'piece')),
      invoicingBusinessProvider.overrideWithValue((id: 'ws-1', currency: 'EUR', country: 'FR', dayOf: (d) => d)),
    ]),
  );
  await _settle(tester);
  return prices;
}

/// Chooses the customer [id] through the field's own callback.
void _customer(WidgetTester tester, String id) =>
    tester.widget<DocumentCustomerField>(find.byType(DocumentCustomerField)).onChanged(id);

/// Picks the item called [name] on the first line of the invoice.
Future<void> _pickGoods(WidgetTester tester, String name) async {
  await openLine(tester, 0);
  await _settle(tester);
  final field = tester.widget<AppDropdownField<String?>>(find.byKey(const ValueKey('standalone-line-0-goods')));
  field.onChanged!(field.items.firstWhere((i) => i.$2 == name).$1);
  await _settle(tester);
}

String _priceShown(WidgetTester tester) =>
    tester.widget<AppTextField>(find.byKey(const ValueKey('standalone-line-0-price'))).controller.text;

bool _gross(WidgetTester tester) =>
    tester.widget<SwitchListTile>(find.byKey(const ValueKey('standalone-line-0-gross'))).value;

void main() {
  for (final (label, size) in [('390 wide', const Size(390, 900)), ('1440 wide', const Size(1440, 900))]) {
    group(label, () {
      testWidgets('an item in kilograms makes a goods line: its unit is the item\'s, the name fills an empty description', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        final context = await _pump(tester, form, size: size);
        expect(find.byKey(const ValueKey('standalone-line-0-unit')), findsOneWidget, reason: 'a free line picks its unit');

        await _choose(tester, 'Coffee beans');
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('standalone-line-0-goods-unit-field')), findsOneWidget);
        expect(find.byKey(const ValueKey('standalone-line-0-unit')), findsNothing, reason: 'the item fixes the unit');
        expect(find.byKey(const ValueKey('standalone-line-0-pieces')), findsNothing, reason: 'a bulk item names no pieces');

        final wire = form.toLine(context).toWire();
        expect(wire['item_id'], 'item-coffee');
        expect(wire['description'], 'Coffee beans');
        expect((wire['unit'] as Map)['code'], 'kg');
        expect(wire['supply'], 'goods');
        expect(wire.containsKey('units'), isFalse);
      });

      testWidgets('an item tracked piece by piece asks for the tags and sends each once, in order', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        final context = await _pump(tester, form, size: size);

        await _choose(tester, 'Phone');
        expect(find.byKey(const ValueKey('standalone-line-0-pieces')), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('standalone-line-0-pieces')), 'SN-2, SN-1 SN-2');
        await tester.pump();

        final wire = form.toLine(context).toWire();
        expect(wire['item_id'], 'item-phone');
        expect(wire['units'], [
          {'tag': 'SN-2'},
          {'tag': 'SN-1'},
        ]);
      });

      testWidgets('choosing no goods gives the line back to the free text: no item, no tags, a unit to pick', (tester) async {
        final form = StandaloneLineForm();
        addTearDown(form.dispose);
        final context = await _pump(tester, form, size: size);
        await _choose(tester, 'Phone');
        await tester.enterText(find.byKey(const ValueKey('standalone-line-0-pieces')), 'SN-1');
        await tester.pump();

        await _choose(tester, 'Nothing from stock (a service)');
        expect(find.byKey(const ValueKey('standalone-line-0-unit')), findsOneWidget);
        expect(find.byKey(const ValueKey('standalone-line-0-pieces')), findsNothing);
        final wire = form.toLine(context).toWire();
        expect(wire.containsKey('item_id'), isFalse);
        expect(wire.containsKey('units'), isFalse);
      });
    });
  }

  group('on a new invoice the item brings its price, "incl. VAT" and its rate', () {
    testWidgets('the price agreed with this customer, and the list price for another', (tester) async {
      final world = await _openInvoice(tester);
      _customer(tester, 'm-agreed');
      await _pickGoods(tester, 'Garrigue 33 cl');
      expect(_priceShown(tester), '3.80');
      expect(_gross(tester), isTrue);
      expect(find.text(_en.standaloneRateFromItem('20%')), findsOneWidget);
      expect(find.text(_en.linePriceBesideList(_en.linePriceNegotiated, '€4.00')), findsOneWidget);
      expect(world.asked.last.memberId, 'm-agreed');
      final price = tester.getRect(find.byKey(const ValueKey('standalone-line-0-price')));
      final origin = tester.getRect(find.byKey(const ValueKey('standalone-line-0-price-source')));
      expect(origin.top, greaterThanOrEqualTo(price.bottom), reason: 'the origin stands under the price');

      _customer(tester, 'm-other');
      await _settle(tester);
      expect(_priceShown(tester), '4.00');
      expect(find.text(_en.linePriceList), findsOneWidget);
    });

    testWidgets('the agreed price stands with quotes and orders off too', (tester) async {
      final world = await _openInvoice(tester, features: const {'standaloneInvoicing', 'stockManagement'});
      _customer(tester, 'm-agreed');
      await _pickGoods(tester, 'Garrigue 33 cl');
      expect(_priceShown(tester), '3.80');
      expect(find.text(_en.linePriceBesideList(_en.linePriceNegotiated, '€4.00')), findsOneWidget);
      expect(world.asked.last.memberId, 'm-agreed');

      // unread, no list price takes its place, and a typed price stays
      world.down = true;
      await _pickGoods(tester, 'Magnesium');
      expect(_priceShown(tester), isEmpty);
      expect(find.text(_en.linePriceUnread), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('standalone-line-0-price')), '3.10');
      _customer(tester, 'm-other');
      await _settle(tester);
      expect(_priceShown(tester), '3.10');
    });

    testWidgets('another item brings its own rate, and a rate chosen by hand stays', (tester) async {
      await _openInvoice(tester);
      _customer(tester, 'm-other');
      await _pickGoods(tester, 'Garrigue 33 cl');
      await _pickGoods(tester, 'Magnesium');
      expect(find.text(_en.standaloneRateFromItem('5.5%')), findsOneWidget);
      expect(_priceShown(tester), '9.50');
      tester.widget<AppDropdownField<String?>>(find.byKey(const ValueKey('standalone-line-0-rate'))).onChanged!(null);
      await _settle(tester);
      expect(find.text(_en.standaloneRateUsual('20%')), findsOneWidget, reason: 'the usual rate shows its figure too');
    });

    testWidgets('a typed price stays when the customer changes', (tester) async {
      await _openInvoice(tester);
      _customer(tester, 'm-other');
      await _pickGoods(tester, 'Garrigue 33 cl');
      await tester.enterText(find.byKey(const ValueKey('standalone-line-0-price')), '3.10');
      _customer(tester, 'm-agreed');
      await _settle(tester);
      expect(_priceShown(tester), '3.10');
    });

    testWidgets('a price that cannot be read is said under the price', (tester) async {
      final world = await _openInvoice(tester);
      world.down = true;
      _customer(tester, 'm-other');
      await _pickGoods(tester, 'Garrigue 33 cl');
      expect(_priceShown(tester), isEmpty);
      expect(find.text(_en.linePriceUnread), findsOneWidget);
    });

    testWidgets('a business that charges no VAT shows the reason and no rate field', (tester) async {
      await _openInvoice(tester, noVat: (exempt: true, wording: 'TVA non applicable, art. 293 B du CGI'));
      expect(find.byKey(const ValueKey('standalone-line-0-rate')), findsNothing);
      expect(find.text(_en.standaloneNoVatCharged('TVA non applicable, art. 293 B du CGI')), findsOneWidget);
    });

    testWidgets('a saved draft opens with its price, unit and rate, and keeps them for another customer', (tester) async {
      const line = StandaloneLine(description: 'Garrigue', quantity: '16.000000', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '3.50', vatRateId: 'r-20', itemId: 'item-beer', supply: 'goods', lineId: 'l-1');
      final world = await _openInvoice(tester, draft: line);
      expect(_priceShown(tester), '3.50');
      expect(tester.widget<AppTextField>(find.byKey(const ValueKey('standalone-line-0-quantity'))).controller.text, '16');
      _customer(tester, 'm-agreed');
      await _settle(tester);
      expect(_priceShown(tester), '3.50');
      expect(world.asked, isEmpty, reason: 'no price is asked in place of the saved one');
    });
  });

  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px the quantity and its unit stand side by side, and the price beside them where there is room', (tester) async {
      await loadSheetFonts(always: true);
      await _openInvoice(tester, size: Size(width, 1800));
      expect(tester.takeException(), isNull);
      final customer = tester.getRect(find.byKey(const ValueKey('standalone-customer')));
      final card = tester.getRect(find.byKey(const ValueKey('standalone-line-0')));
      final quantity = tester.getRect(find.byKey(const ValueKey('standalone-line-0-quantity')));
      final price = tester.getRect(find.byKey(const ValueKey('standalone-line-0-price')));
      final unit = tester.getRect(find.byKey(const ValueKey('standalone-line-0-unit')));
      expect(card.top, greaterThan(customer.bottom));
      expect(card.right, lessThanOrEqualTo(width));
      expect((quantity.top - unit.top).abs(), lessThan(2), reason: 'side by side');
      expect(unit.left, greaterThan(quantity.right));
      if (width == 390) {
        expect(price.top, greaterThan(quantity.bottom), reason: 'under the quantity on a phone');
      } else {
        expect((quantity.top - price.top).abs(), lessThan(2), reason: 'one row with room for it');
        expect(price.left, greaterThan(unit.right));
      }
    });
  }

  testWidgets('a goods line sells any unit its item converts from, starts in the sale unit at that unit\'s price, and keeps a price the member typed', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    final context = await _pump(
      tester,
      form,
      size: const Size(390, 900),
      overrides: [
        itemOrderUnitsProvider.overrideWith(
          (ref, key) async => const ItemOrderUnits(units: [LineUnit(code: 'piece'), LineUnit(code: 'carton', label: 'Carton')], saleUnit: 'carton'),
        ),
        invoicingBusinessProvider.overrideWithValue((id: 'ws', currency: 'EUR', country: 'FR', dayOf: (d) => d)),
      ],
      prices: const {'carton': '11', 'piece': '1'},
    );
    await _choose(tester, 'Phone');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(form.goodsUnit?.code, 'carton', reason: 'the item\'s sale unit');
    expect(form.price.text, '11.00', reason: 'the carton\'s own price, not twelve pieces');

    await tester.tap(find.byKey(const ValueKey('standalone-line-0-goods-unit-pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('piece').last);
    await tester.pumpAndSettle();
    expect(form.goodsUnit?.code, 'piece');
    expect(form.price.text, '1.00', reason: 'the price filled in follows the unit');
    expect((form.toLine(context).toWire()['unit'] as Map)['code'], 'piece');

    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-price')), '0.90');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('standalone-line-0-goods-unit-pick')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Carton').last);
    await tester.pumpAndSettle();
    expect(form.goodsUnit?.code, 'carton');
    expect(form.price.text, '0.90', reason: 'a price the member typed is never replaced');
  });
}
