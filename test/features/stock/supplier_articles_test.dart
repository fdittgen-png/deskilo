// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier takes for an article: its price before VAT is always there, in the currency of the supplier's orders.
import 'dart:async';

import 'package:deskilo/features/money/data/in_memory_supplier_contact_repository.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'supplier_articles_app.dart';

final _en = AppLocalizationsEn();

/// Suppliers of whom Textiles Nord places its orders in Swiss francs, unless what they agreed [cannotBeRead].
class _Suppliers extends InMemorySupplierContacts {
  bool cannotBeRead = false;

  @override
  Future<SupplierTerms> terms(String workspaceId, String supplierId) async {
    if (cannotBeRead) throw TimeoutException('no answer');
    return SupplierTerms(orderCurrency: supplierId == 'demo-supplier-1' ? 'CHF' : null);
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

void main() {
  group('the price', () {
    testWidgets('is in the currency the orders of the supplier are placed in', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers());
      await _new(tester, supplier: 'Textiles Nord', price: '215');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (21500, 'CHF'));
    });

    testWidgets('stands in the business\'s own currency where the supplier\'s cannot be read', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers()..cannotBeRead = true);
      await _new(tester, supplier: 'Textiles Nord', price: '215');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (21500, 'EUR'));
    });

    testWidgets('keeps the currency it was typed in when another supplier is chosen', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers());
      await _new(tester, supplier: 'Café Import', price: '215');
      await chooseSupplier(tester, 'Textiles Nord');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (21500, 'EUR'));
    });

    testWidgets('takes another currency that is chosen, and refuses one that does not exist under its field', (tester) async {
      final config = RecordedArticles();
      await openArticles(tester, config, suppliers: _Suppliers());
      await _new(tester, supplier: 'Textiles Nord', price: '215');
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
      await _new(tester, supplier: 'Textiles Nord', price: '');
      await tapArticle(tester, 'stock-mapping-save');
      expect(_price(config), (null, null));
      expect((await config.mappings('ws-1')).last.terms.priceCurrency, isNull);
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

    testWidgets('and "Other currency" are as high as a finger needs', (tester) async {
      await openArticles(tester, RecordedArticles());
      await tapArticle(tester, 'stock-mapping-add');
      for (final key in ['stock-mapping-price', 'stock-mapping-other-currency']) {
        expect(tester.getSize(find.byKey(ValueKey(key))).height, greaterThanOrEqualTo(48), reason: key);
      }
    });
  });
}
