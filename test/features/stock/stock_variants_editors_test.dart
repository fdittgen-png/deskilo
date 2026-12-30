// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4169 (B2) -- the variants, dimensions and supplier articles as a person
// edits them, against the Demo's in-memory configuration (which refuses as
// the server does): a variant is one value per dimension; a duplicate
// combination is said under its variant before anything is sent; the saved
// variant reads back with its label; a dimension gains a value; a supplier
// article is mapped once and refused for a unit the item does not list.
// #4480 -- each editor is opened from its section of the item's page, and the page shows what was saved.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_registry.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_check.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_variants_draft.dart';
import 'package:deskilo/features/stock/presentation/stock_variants_table.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart';

final _en = AppLocalizationsEn();

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _open(WidgetTester tester, DemoStockConfigCommands config, Size size) async {
  final ledger = DemoStockLedger('ws-1', config);
  await pumpApp(
    tester,
    null,
    router: stockItemsRouter(),
    size: size,
    overrides: [
      // an item is a service too: the form for goods reads its name and price there
      ...standardTestOverrides(money: DemoMoney()..services.add(_shirt)),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(ledger)),
      stockRegistryProvider.overrideWithValue(DemoStockRegistry('ws-1', ledger, config)),
      stockConfigCommandsProvider.overrideWithValue(config),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.viewStock, WorkspacePermission.manageStock}),
    ],
  );
  await _settle(tester);
}

/// The Demo's T-shirt: the item whose variants and supplier articles are edited.
const _itemId = 'demo-item-shirt';

/// The service the T-shirt is.
const _shirt = ServiceItem(id: _itemId, workspaceId: 'ws-1', name: 'T-shirt', priceCents: 1900, active: true);

/// Opens the form at the sizes of the shirt, which has none yet, and says that it comes in some: the first one is there to be filled.
Future<void> _openSizes(WidgetTester tester) async {
  await openStockItem(tester, _itemId);
  await tapItemAction(tester, 'stock-item-change-variants');
  await tester.tap(find.byKey(const ValueKey('stock-item-use-variants')));
  await _settle(tester);
}

/// Scrolls to the control [key] and taps it.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// A dimension [id] with [n] values.
StockDimension _dimension(String id, int n) => StockDimension(
  id: id, revision: 1, name: id, active: true,
  values: [for (var i = 1; i <= n; i++) StockDimensionValue(id: '$id$i', label: '$id$i', active: true)],
);

/// The combinations of [dimensions] with every value chosen, for an item with the [stored] variants.
VariantsDraft _draft(List<StockDimension> dimensions, [List<StockVariant> stored = const []]) {
  final draft = VariantsDraft(DemoStockConfigCommands('ws-1'), 'ws-1', dimensions, stored, const AppFormat(locale: 'en', currencyCode: 'EUR'));
  for (final d in dimensions) {
    for (final v in d.values) {
      if (!draft.isChosen(d.id, v.id!)) draft.choose(d.id, v.id!, on: true);
    }
  }
  return draft;
}

Future<void> _choose(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
  await tester.tap(find.text(text).last);
  await _settle(tester);
}

void main() {
  final shirt = [_dimension('colour', 4), _dimension('size', 5), _dimension('cloth', 2)];

  test('4 colours, 5 sizes and 2 cloths without three combinations are 37 variants', () {
    final draft = _draft(shirt);
    expect((draft.rows.length, draft.ticked), (40, 40));
    for (final i in [0, 7, 39]) {
      draft.rows[i].active = false;
    }
    expect(draft.validate(_en), isEmpty);
    expect(draft.variants, hasLength(37));
    expect(draft.variants.every((v) => v.values.length == 3), isTrue);
  });

  test('more than 500 combinations are said before anything is sent, and what was typed comes back with fewer', () {
    final draft = _draft([_dimension('colour', 10), _dimension('size', 10), _dimension('cloth', 5)]);
    draft.rows.first.price.text = '12';
    draft.dimensions = [draft.dimensions[0], draft.dimensions[1], _dimension('cloth', 6)];
    draft.choose('cloth', 'cloth6', on: true);
    expect(draft.tooMany, 600);
    expect(draft.validate(_en), {'variants': _en.stockVariantsTooMany('600', '500')});
    draft.choose('cloth', 'cloth6', on: false);
    expect((draft.rows.length, draft.rows.first.price.text), (500, '12'));
  });

  test('a new colour adds only its combinations; what is stored keeps its id, price and code and is switched off, not left out', () {
    const stored = [
      StockVariant(id: 'a', values: {'colour': 'colour1', 'size': 'size1'}, priceCents: 900, active: true, label: '', codes: [StockCodeDraft(code: 'A', kind: 'own')]),
      StockVariant(id: 'b', values: {'colour': 'colour1', 'size': 'size2'}, priceCents: null, active: true, label: '', codes: []),
      StockVariant(id: 'c', values: {'colour': 'colour2', 'size': 'size1'}, priceCents: null, active: true, label: '', codes: []),
    ];
    final draft = VariantsDraft(DemoStockConfigCommands('ws-1'), 'ws-1', [_dimension('colour', 3), _dimension('size', 2)], stored, const AppFormat(locale: 'en', currencyCode: 'EUR'));
    expect((draft.rows.length, draft.variants.length), (4, 3), reason: 'the one that was left out is shown without a tick');
    draft.choose('colour', 'colour3', on: true);
    expect(draft.variants.where((v) => v.id == null).map((v) => v.values['colour']), ['colour3', 'colour3']);
    draft.choose('size', 'size2', on: false);
    final sent = {for (final v in draft.variants) if (v.id != null) v.id: v};
    expect((sent['a']!.priceCents, sent['a']!.codes!.single.code, sent['a']!.active), (900, 'A', true));
    expect(sent['b']!.active, isFalse, reason: 'it is sent as switched off');
  });

  test('a column is filled down and pasted from a spreadsheet, and what was not taken is said', () {
    final draft = _draft([_dimension('size', 4)]);
    draft.rows[0].price.text = '19.90';
    draft.rows[2].price.text = '25';
    draft.rows[0].code.text = 'TS-009';
    expect((draft.fill(VariantColumn.price), draft.fill(VariantColumn.code)), (2, 3));
    expect([for (final r in draft.rows) (r.price.text, r.code.text)], [('19.90', 'TS-009'), ('19.90', 'TS-010'), ('25', 'TS-011'), ('19.90', 'TS-012')]);
    final both = draft.paste('10\tA1\r\n\tA2\r\ncheap\tA3\r\n', VariantColumn.price);
    expect((both.taken, both.left.length, both.without, both.wider), (3, 0, 1, false));
    expect([for (final r in draft.rows) (r.price.text, r.code.text)], [('10', 'A1'), ('', 'A2'), ('cheap', 'A3'), ('19.90', 'TS-012')]);
    expect(draft.validate(_en).keys, ['variants[2].price_cents'], reason: 'it is named at its line and never taken as zero');
    final long = draft.paste('B1\nB2\nB3\nB4\nB5\nB6', VariantColumn.code);
    expect(long.taken, 4);
    expect(long.left, ['B5', 'B6']);
  });

  test('a refusal names the line that was sent, and the line of the list it is', () {
    final draft = _draft(shirt);
    draft.rows[0].active = false;
    draft.rows[7].active = false;
    draft.rows[8].active = false;
    expect(draft.placeOf('variants[36].codes[0].code'), 'variants[39].code');
    expect(draft.placeOf('variants[0].active'), 'variants[1].values');
    expect(draft.placeOf('variants'), isNull);
  });

  for (final (width, scale) in [(390.0, 1.0), (390.0, 2.0), (768.0, 1.0), (1440.0, 1.0)]) {
    testWidgets('the combinations fit in German at $width with text at $scale', (tester) async {
      const stored = StockVariant(id: 'a', values: {'colour': 'colour1', 'size': 'size1', 'cloth': 'cloth1'}, priceCents: null, active: true, label: '', codes: [
        StockCodeDraft(code: 'A', kind: 'own'),
        StockCodeDraft(code: 'A-BOX', kind: 'own', unit: 'box'),
      ]);
      final draft = _draft(shirt, const [stored])
        ..rows.first.active = false
        ..rows[1].price.text = 'x';
      addTearDown(draft.dispose);
      await pumpApp(
        tester,
        Scaffold(body: SingleChildScrollView(child: StockVariantsTable(draft: draft, refresh: () {}))),
        locale: const Locale('de'), size: Size(width, 900), textScale: scale,
      );
      expect(tester.takeException(), isNull);
      final de = AppLocalizationsDe();
      expect(find.text(de.stockVariantsGoesOff), findsOneWidget);
      expect(find.byKey(const ValueKey('stock-variant-0-further-A-BOX')), findsOneWidget);
      final tick = tester.getRect(find.byKey(const ValueKey('stock-variant-1-ticked'))), price = tester.getRect(find.byKey(const ValueKey('stock-variant-1-price')));
      expect(price.top >= tick.bottom, width < 768, reason: 'under the name on a phone, beside it in a table');
      expect(tick.height, greaterThanOrEqualTo(48));
    });
  }

  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('two colours are two variants, saved with their codes in one call and listed on the item', (tester) async {
        final config = DemoStockConfigCommands('ws-1');
        await _open(tester, config, size);
        await _openSizes(tester);
        await _press(tester, 'stock-new-item-save');
        expect(find.text(_en.stockVariantsNone), findsOneWidget, reason: 'nothing is chosen yet');
        for (final v in (await config.dimensions('ws-1')).firstWhere((d) => d.id == 'demo-dim-colour').values.where((v) => const ['Red', 'Blue'].contains(v.label))) {
          await _press(tester, 'stock-variants-value-${v.id}');
        }
        await tester.enterText(find.byKey(const ValueKey('stock-variant-0-code')), 'same');
        await tester.enterText(find.byKey(const ValueKey('stock-variant-1-code')), 'same');
        await tester.enterText(find.byKey(const ValueKey('stock-variant-1-price')), '1x');
        await _press(tester, 'stock-new-item-save');
        expect(find.text(_en.stockReasonCodeDuplicate), findsOneWidget);
        expect(find.text('1x'), findsOneWidget, reason: 'what cannot be read stays as it was typed');
        expect(await config.variants('ws-1', _itemId), isEmpty, reason: 'a mistake the screen can see is not sent');
        await tester.enterText(find.byKey(const ValueKey('stock-variant-1-code')), 'other');
        await tester.enterText(find.byKey(const ValueKey('stock-variant-1-price')), '21');
        await _press(tester, 'stock-new-item-save');
        final saved = await config.variants('ws-1', _itemId);
        expect(saved.map((v) => (v.label, v.priceCents, v.codes!.single.code)), [('Colour: Red', null, 'same'), ('Colour: Blue', 2100, 'other')]);
        expect((await config.item('ws-1', _itemId))!.revision, 2, reason: 'one call, one revision');
        final variants = find.byKey(const ValueKey('stock-item-section-variants'));
        expect(find.descendant(of: variants, matching: find.text('Colour: Red')), findsOneWidget);
      });

      testWidgets('a dimension gains a value, and the sizes in the form offer it', (tester) async {
        final config = DemoStockConfigCommands('ws-1');
        await _open(tester, config, size);
        await _openSizes(tester);
        await tester.ensureVisible(find.byKey(const ValueKey('stock-dimensions-manage')));
        await tester.tap(find.byKey(const ValueKey('stock-dimensions-manage')));
        await _settle(tester);
        await tester.tap(find.byKey(const ValueKey('stock-dimension-demo-dim-size')));
        await _settle(tester);
        await tester.ensureVisible(find.byKey(const ValueKey('stock-dimension-add-value')));
        await tester.tap(find.byKey(const ValueKey('stock-dimension-add-value')));
        await _settle(tester);
        await tester.enterText(find.byKey(const ValueKey('stock-dimension-value-2')), 'XL');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-dimension-save')));
        await tester.tap(find.byKey(const ValueKey('stock-dimension-save')));
        await _settle(tester);
        final sizes = (await config.dimensions('ws-1')).firstWhere((d) => d.id == 'demo-dim-size');
        expect(sizes.values.map((v) => v.label), ['M', 'L', 'XL']);
        expect(sizes.revision, 2);
        // the list of sizes and colours lies over the form
        Navigator.of(tester.element(find.byKey(const ValueKey('stock-dimension-demo-dim-size')))).pop();
        await _settle(tester);
        await _press(tester, 'stock-variants-value-${sizes.values.last.id}');
      });

      testWidgets('a supplier article is mapped to the item; the same article twice is refused under its field', (tester) async {
        final config = DemoStockConfigCommands('ws-1');
        await _open(tester, config, size);
        await openStockItem(tester, _itemId);
        await tapItemAction(tester, 'stock-edit-mappings-$_itemId');
        expect(find.byKey(const ValueKey('stock-mappings-none')), findsOneWidget);
        for (final attempt in [1, 2]) {
          await tester.tap(find.byKey(const ValueKey('stock-mapping-add')));
          await _settle(tester);
          await _choose(tester, 'stock-mapping-supplier', 'Atelier Lumi');
          await tester.enterText(find.byKey(const ValueKey('stock-mapping-article')), 'TX-100');
          await tester.ensureVisible(find.byKey(const ValueKey('stock-mapping-save')));
          await tester.tap(find.byKey(const ValueKey('stock-mapping-save')));
          await _settle(tester);
          if (attempt == 1) {
            expect((await config.mappings('ws-1')).where((m) => m.articleRef == 'TX-100'), hasLength(1));
          } else {
            expect(find.text(_en.stockReasonMappingDuplicate), findsOneWidget);
            expect((await config.mappings('ws-1')).where((m) => m.articleRef == 'TX-100'), hasLength(1), reason: 'nothing was saved twice');
          }
        }
      });

      testWidgets('#4521 a supplier article carries its description, price, currency, minimum, multiple and lead time; a minimum that is no multiple is said under its field', (tester) async {
        final config = DemoStockConfigCommands('ws-1');
        await _open(tester, config, size);
        await openStockItem(tester, _itemId);
        await tapItemAction(tester, 'stock-edit-mappings-$_itemId');
        await tester.tap(find.byKey(const ValueKey('stock-mapping-add')));
        await _settle(tester);
        await _choose(tester, 'stock-mapping-supplier', 'Atelier Lumi');
        await tester.enterText(find.byKey(const ValueKey('stock-mapping-article')), 'TX-200');
        await tester.enterText(find.byKey(const ValueKey('stock-mapping-description')), 'Cotton shirt, box of 10');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-mapping-other-currency')));
        await tester.tap(find.byKey(const ValueKey('stock-mapping-other-currency')));
        await _settle(tester);
        await tester.enterText(find.byKey(const ValueKey('stock-mapping-currency')), 'CHF');
        await _settle(tester);
        await tester.enterText(find.byKey(const ValueKey('stock-mapping-price')), '18.50');
        await tester.enterText(find.byKey(const ValueKey('stock-mapping-minimum')), '10');
        await tester.enterText(find.byKey(const ValueKey('stock-mapping-multiple')), '4');
        await tester.enterText(find.byKey(const ValueKey('stock-mapping-lead-days')), '14');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-mapping-save')));
        await tester.tap(find.byKey(const ValueKey('stock-mapping-save')));
        await _settle(tester);
        expect(find.text(_en.stockReasonNotAMultiple), findsOneWidget);
        expect((await config.mappings('ws-1')).where((m) => m.articleRef == 'TX-200'), isEmpty, reason: 'nothing was saved');
        await tester.enterText(find.byKey(const ValueKey('stock-mapping-minimum')), '12');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-mapping-save')));
        await tester.tap(find.byKey(const ValueKey('stock-mapping-save')));
        await _settle(tester);
        final saved = (await config.mappings('ws-1')).singleWhere((m) => m.articleRef == 'TX-200').terms;
        expect(
          (saved.description, saved.priceCurrency, saved.netPriceCents, saved.minOrderQuantity, saved.orderMultiple, saved.leadDays),
          ('Cotton shirt, box of 10', 'CHF', 1850, 12.0, 4.0, 14),
        );
      });
    });
  }

  test('the Demo refuses what the server refuses: a stale item revision, a unit the item lacks, a value of another dimension', () async {
    final config = DemoStockConfigCommands('ws-1');
    await expectLater(
      config.saveVariants('ws-1', 'demo-item-shirt', variants: const [], expectedRevision: 9, requestId: 'r'),
      throwsA(isA<StockConfigStale>()),
    );
    await expectLater(
      config.saveMapping('ws-1', mapping: const SupplierMappingDraft(supplierId: 'demo-supplier-lumi', itemId: 'demo-item-shirt', articleRef: 'A', purchaseUnit: 'box', active: true), requestId: 'r'),
      throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.unitNotOfItem)),
    );
    await expectLater(
      config.saveVariants('ws-1', 'demo-item-shirt', variants: const [StockVariant(id: null, values: {'demo-dim-colour': 'demo-val-m'}, priceCents: null, active: true, label: '')], expectedRevision: 1, requestId: 'r'),
      throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.valueForeign)),
    );
  });

  test('#4521 the terms of an article are refused as the server refuses them: field, then reason', () {
    StockRefusal? reason(MappingTerms t) => mappingTermsRefusal(t)?.reason;
    String? field(MappingTerms t) => mappingTermsRefusal(t)?.field;
    expect(mappingTermsRefusal(const MappingTerms()), isNull, reason: 'every term is optional');
    expect(reason(const MappingTerms(netPriceCents: 100)), StockRefusal.priceNeedsCurrency);
    expect(reason(const MappingTerms(netPriceCents: 100, priceCurrency: 'QQQ')), StockRefusal.currencyUnknown);
    expect(field(const MappingTerms(netPriceCents: -1, priceCurrency: 'EUR')), 'net_price_cents');
    expect(reason(MappingTerms(description: ''.padRight(201, 'x'))), StockRefusal.outOfRange);
    expect(field(const MappingTerms(minOrderQuantity: 0)), 'min_order_quantity');
    expect(field(const MappingTerms(orderMultiple: -3)), 'order_multiple');
    expect(reason(const MappingTerms(minOrderQuantity: 10, orderMultiple: 4)), StockRefusal.notAMultiple);
    expect(mappingTermsRefusal(const MappingTerms(minOrderQuantity: 12, orderMultiple: 4)), isNull);
    expect(mappingTermsRefusal(const MappingTerms(minOrderQuantity: 1.2, orderMultiple: 0.4)), isNull, reason: 'decimals are multiples to the thousandth');
    expect(field(const MappingTerms(leadDays: 366)), 'lead_days');
    expect(mappingTermsRefusal(const MappingTerms(leadDays: 0)), isNull);
  });
}
