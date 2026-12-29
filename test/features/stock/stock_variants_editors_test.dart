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
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_check.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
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
  await tapItemAction(tester, 'stock-edit-variants-$_itemId');
  await tester.tap(find.byKey(const ValueKey('stock-item-use-variants')));
  await _settle(tester);
}

Future<void> _choose(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
  await tester.tap(find.text(text).last);
  await _settle(tester);
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('a variant is one value per dimension, saved and read back with its label; the same combination twice is said under it and not sent', (tester) async {
        final config = DemoStockConfigCommands('ws-1');
        await _open(tester, config, size);
        await _openSizes(tester);
        await _choose(tester, 'stock-variant-0-demo-dim-colour', 'Red');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-variants-add')));
        await tester.tap(find.byKey(const ValueKey('stock-variants-add')));
        await _settle(tester);
        await _choose(tester, 'stock-variant-1-demo-dim-colour', 'Red');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-new-item-save')));
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _settle(tester);
        expect(find.text(_en.stockReasonCombinationDuplicate), findsOneWidget);
        expect(await config.variants('ws-1', 'demo-item-shirt'), isEmpty, reason: 'a mistake the screen can see is not sent');
        await _choose(tester, 'stock-variant-1-demo-dim-colour', 'Blue');
        await tester.ensureVisible(find.byKey(const ValueKey('stock-new-item-save')));
        await tester.tap(find.byKey(const ValueKey('stock-new-item-save')));
        await _settle(tester);
        final saved = await config.variants('ws-1', 'demo-item-shirt');
        expect(saved.map((v) => v.label), ['Colour: Red', 'Colour: Blue']);
        expect((await config.item('ws-1', 'demo-item-shirt'))!.revision, 2, reason: 'the item revision moved with the variants');
        // #4480 -- back on the item, its variants are listed.
        final variants = find.byKey(const ValueKey('stock-item-section-variants'));
        expect(find.descendant(of: variants, matching: find.text('Colour: Red')), findsOneWidget);
        expect(find.descendant(of: variants, matching: find.text('Colour: Blue')), findsOneWidget);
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
        await _choose(tester, 'stock-variant-0-demo-dim-size', 'XL');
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
