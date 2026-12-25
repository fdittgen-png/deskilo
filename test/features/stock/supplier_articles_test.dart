// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier takes for an article: its price before VAT is always there, in the currency of the supplier's orders;
// the list says it in one line; and an article that is not bought any more is stopped and used again, and overwrites nothing.
import 'dart:async';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/data/in_memory_supplier_contact_repository.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/stock/application/stock_reads.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_mapping_form.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'supplier_articles_app.dart';

final _en = AppLocalizationsEn();

/// Suppliers of whom Atelier Lumi places its orders in Swiss francs, unless what they agreed [cannotBeRead].
class _Suppliers extends InMemorySupplierContacts {
  bool cannotBeRead = false;

  @override
  Future<SupplierTerms> terms(String workspaceId, String supplierId) async {
    if (cannotBeRead) throw TimeoutException('no answer');
    return SupplierTerms(orderCurrency: supplierId == 'demo-supplier-lumi' ? 'CHF' : null);
  }
}

/// What the only save sent as price and currency.
(Object?, Object?) _price(RecordedArticles config) =>
    (config.sent.single.body['net_price_cents'], config.sent.single.body['price_currency']);

/// A new article AP-204 of [supplier], with [price] typed.
Future<void> _new(WidgetTester tester, {required String supplier, required String price}) async {
  await tapArticle(tester, 'stock-mapping-add');
  await chooseSupplier(tester, supplier);
  await typeArticle(tester, 'stock-mapping-article', 'AP-204');
  if (price.isNotEmpty) await typeArticle(tester, 'stock-mapping-price', price);
}

/// Gives the mugs' article a price and a day, as somebody else would: past what the page has sent.
Future<void> _price215(RecordedArticles config) async {
  final m = await config.kept('demo-map-1');
  await config.saveMapping(
    'ws-1',
    mapping: SupplierMappingDraft(
      supplierId: m.supplierId,
      itemId: m.itemId,
      articleRef: m.articleRef,
      purchaseUnit: m.purchaseUnit,
      active: true,
      terms: const MappingTerms(netPriceCents: 21500, priceCurrency: 'EUR', leadDays: 1),
    ),
    requestId: 'somebody-else',
    mappingId: m.id,
    expectedRevision: m.revision,
  );
  config.sent.clear();
}

void main() {
  group('the price', () {
    testWidgets('is in the currency the orders of the supplier are placed in', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers());
      await _new(tester, supplier: 'Atelier Lumi', price: '215');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (21500, 'CHF'));
    });

    testWidgets('stands in the business\'s own currency where the supplier\'s cannot be read', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers()..cannotBeRead = true);
      await _new(tester, supplier: 'Atelier Lumi', price: '215');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (21500, 'EUR'));
    });

    testWidgets('keeps the currency it was typed in when another supplier is chosen', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers());
      await _new(tester, supplier: 'Torréfacteur du Midi', price: '215');
      await chooseSupplier(tester, 'Atelier Lumi');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (21500, 'EUR'));
    });

    testWidgets('takes another currency that is chosen, and refuses one that does not exist under its field', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers());
      await _new(tester, supplier: 'Atelier Lumi', price: '215');
      await tapArticle(tester, 'stock-mapping-other-currency');
      await typeArticle(tester, 'stock-mapping-currency', 'QQQ');
      await tapArticle(tester, 'stock-mapping-save');
      expect(find.text(_en.masterDataUnknownCode), findsOneWidget);
      expect(config.sent, isEmpty);
      await typeArticle(tester, 'stock-mapping-currency', 'USD');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (21500, 'USD'));
    });

    testWidgets('may stay empty: the article is sent without a currency', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers());
      await _new(tester, supplier: 'Atelier Lumi', price: '');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (null, null));
      expect((await config.mappings('ws-1')).singleWhere((m) => m.articleRef == 'AP-204').terms.priceCurrency, isNull);
    });

    testWidgets('names the unit the article is bought in, and follows it', (tester) async {
      await openArticles(tester, RecordedArticles());
      await tapArticle(tester, 'stock-mapping-demo-map-1');
      expect(find.text(_en.stockMappingPrice('box')), findsOneWidget);
      await tapArticle(tester, 'stock-mapping-unit');
      await tester.tap(find.text('piece').last);
      await tester.pumpAndSettle();
      expect(find.text(_en.stockMappingPrice('piece')), findsOneWidget);
    });

    testWidgets('is what the business pays, and named so, where it charges no VAT', (tester) async {
      await openArticles(tester, RecordedArticles(), chargesVat: false);
      await tapArticle(tester, 'stock-mapping-demo-map-1');
      expect(find.text('Price including tax per box'), findsOneWidget);
      expect(find.text(_en.stockMappingPrice('box')), findsNothing);
    });

    testWidgets('and "Other currency" are as high as a finger needs', (tester) async {
      await openArticles(tester, RecordedArticles());
      await tapArticle(tester, 'stock-mapping-add');
      for (final key in ['stock-mapping-price', 'stock-mapping-other-currency']) {
        expect(tester.getSize(find.byKey(ValueKey(key))).height, greaterThanOrEqualTo(48), reason: key);
      }
    });
  });

  group('the list', () {
    testWidgets('says supplier, reference, price and days, and leaves out what is not known', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config);
      expect(find.text('Atelier Lumi · MUG-BOX-6'), findsOneWidget);
      await _new(tester, supplier: 'Torréfacteur du Midi', price: '215');
      await typeArticle(tester, 'stock-mapping-lead-days', '5');
      await tapArticle(tester, 'stock-mapping-save');
      expect(find.text('Torréfacteur du Midi · AP-204 · €215.00 per piece · 5 days'), findsOneWidget);
    });

    for (final (locale, words) in [
      ('en', 'per box · 1 day'),
      ('de', 'je box · 1 Tag'),
      ('fr', 'par box · 1 jour'),
      ('es', 'por box · 1 día'),
      ('it', 'per box · 1 giorno'),
    ]) {
      testWidgets('reads right in $locale on a phone with letters twice as large', (tester) async {
        final config = RecordedArticles();
        await _price215(config);
        await openArticles(tester, config, locale: Locale(locale), textScale: 2);
        expect(find.text('Atelier Lumi · MUG-BOX-6 · €215.00 $words'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byKey(const ValueKey('stock-mapping-stop-demo-map-1'))).height, greaterThanOrEqualTo(48));
      });
    }
  });

  group('the title', () {
    testWidgets('names the item, and its supplier once it is chosen', (tester) async {
      await openArticles(tester, RecordedArticles());
      await tapArticle(tester, 'stock-mapping-add');
      expect(find.text(_en.stockMappingNewFor('Mugs')), findsOneWidget);
      await chooseSupplier(tester, 'Atelier Lumi');
      expect(find.text('Mugs at Atelier Lumi'), findsOneWidget);
    });

    testWidgets('of an article there is names the item and its supplier', (tester) async {
      await openArticles(tester, RecordedArticles());
      await tapArticle(tester, 'stock-mapping-demo-map-1');
      expect(find.text('Mugs at Atelier Lumi'), findsOneWidget);
    });
  });

  testWidgets('a form whose suppliers cannot be named keeps the supplier of the article', (tester) async {
    final config = RecordedArticles();
    final read = await StockReads(config).mappingsOf('ws-1', 'demo-item-mugs');
    await openArticles(tester, config);
    unawaited(
      showStockMappingForm(
        tester.element(find.byKey(const ValueKey('stock-mapping-add'))),
        workspaceId: 'ws-1',
        itemName: 'Mugs',
        data: (item: read.item, mappings: read.mappings, suppliers: const [], variants: read.variants, inheritedUnit: null),
        mapping: read.mappings.single,
        format: AppFormat.fallback.copyWith(currencyCode: 'EUR'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(_en.stockMappingNewFor('Mugs')), findsOneWidget);
    await tapArticle(tester, 'stock-mapping-save');
    expect(config.sent.single.body['supplier_id'], 'demo-supplier-lumi');
  });

  group('an article that is not used any more', () {
    const stop = 'stock-mapping-stop-demo-map-1';
    const again = 'stock-mapping-again-demo-map-1';

    testWidgets('is stopped without a question, proposes nothing, and Undo uses it again', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config);
      await tapArticle(tester, stop);
      expect(config.sent.single.body, {'active': false});
      expect((config.sent.single.id, config.sent.single.revision), ('demo-map-1', 1));
      expect(find.text(_en.stockMappingNoLongerUsed), findsOneWidget);
      expect(find.text(_en.stockMappingStopped('MUG-BOX-6')), findsOneWidget);
      expect(await config.termsFor('ws-1', supplierId: 'demo-supplier-lumi', itemId: 'demo-item-mugs'), isNull);
      await tapArticle(tester, 'stock-mapping-undo');
      expect(config.sent.last.body, {'active': true});
      expect(config.sent.last.revision, 2);
      expect(find.text(_en.stockMappingNoLongerUsed), findsNothing);
      expect(await config.termsFor('ws-1', supplierId: 'demo-supplier-lumi', itemId: 'demo-item-mugs'), isNotNull);
    });

    testWidgets('keeps everything else, and is used again from "No longer used"', (tester) async {
      final config = RecordedArticles();
      await _price215(config);
      await openArticles(tester, config);
      await tapArticle(tester, stop);
      expect(find.text(_en.stockMappingNoneInUse), findsOneWidget);
      expect(find.text(_en.stockMappingNone), findsNothing);
      final stopped = await config.kept('demo-map-1');
      expect((stopped.active, stopped.terms.netPriceCents, stopped.purchaseUnit), (false, 21500, 'box'));
      await tapArticle(tester, again);
      expect((await config.kept('demo-map-1')).active, isTrue);
      expect(find.text(_en.stockMappingUsedAgain('MUG-BOX-6')), findsOneWidget);
      expect(find.byKey(const ValueKey(stop)), findsOneWidget);
    });

    testWidgets('stays stopped when its form is saved', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config);
      await tapArticle(tester, stop);
      await tapArticle(tester, 'stock-mapping-demo-map-1');
      await typeArticle(tester, 'stock-mapping-article', 'MUG-6');
      await tapArticle(tester, 'stock-mapping-save');
      expect(config.sent.last.body.containsKey('active'), isFalse);
      final kept = await config.kept('demo-map-1');
      expect((kept.articleRef, kept.active), ('MUG-6', false));
    });

    testWidgets('that the server refuses to stop stays in use, and the page says why', (tester) async {
      final config = RecordedArticles()..refuseWith = const StockConfigRefused('request', StockRefusal.malformed);
      await openArticles(tester, config);
      await tapArticle(tester, stop);
      expect(find.text(_en.stockReasonMalformed), findsOneWidget);
      expect(find.byKey(const ValueKey(stop)), findsOneWidget);
      expect(find.text(_en.stockMappingNoLongerUsed), findsNothing);
      await tapArticle(tester, stop);
      expect((await config.kept('demo-map-1')).active, isFalse, reason: 'the second try goes through');
      expect(find.text(_en.stockReasonMalformed), findsNothing);
    });

    testWidgets('whose answer was lost stands as the server keeps it, and the page says the answer is missing', (tester) async {
      final config = RecordedArticles()..loseAnswer = true;
      await openArticles(tester, config);
      await tapArticle(tester, stop);
      expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
      expect(find.text(_en.stockMappingNoLongerUsed), findsOneWidget);
      expect(find.byKey(const ValueKey(again)), findsOneWidget);
    });

    testWidgets('that somebody else has changed is read again, and nothing is overwritten', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config);
      await _price215(config);
      await tapArticle(tester, stop);
      expect(find.text(_en.stockMappingChangedMeanwhile), findsOneWidget);
      final kept = await config.kept('demo-map-1');
      expect((kept.active, kept.terms.netPriceCents), (true, 21500));
      expect(find.text('Atelier Lumi · MUG-BOX-6 · €215.00 per box · 1 day'), findsOneWidget);
    });

    testWidgets('and a form saved over a change of somebody else says so and overwrites nothing', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config);
      await tapArticle(tester, 'stock-mapping-demo-map-1');
      await _price215(config);
      await tapArticle(tester, 'stock-mapping-save');
      expect(find.text(_en.stockMappingChangedMeanwhile), findsOneWidget);
      expect((await config.kept('demo-map-1')).terms.netPriceCents, 21500);
    });
  });
}
