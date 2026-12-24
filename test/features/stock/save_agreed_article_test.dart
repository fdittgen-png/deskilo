// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A price agreed on an order becomes the supplier's article: the one there is keeps the rest of what it says, a missing one is made.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/stock/application/save_agreed_article.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DemoStockConfigCommands commands;
  late SupplierItemMapping article;
  setUp(() async {
    commands = DemoStockConfigCommands(demoFirstSpaceId);
    article = (await commands.mappings(demoFirstSpaceId)).firstWhere((m) => m.active && m.variantId == null);
  });

  AgreedSupplierPrice agreed({required String supplierId}) =>
      (supplierId: supplierId, itemId: article.itemId, itemName: 'The item', unit: null, netPriceCents: 777, currency: 'EUR');

  test('an article gets the new price and keeps its number, unit, minimum and lead time', () async {
    await saveAgreedArticle(commands, demoFirstSpaceId, agreed(supplierId: article.supplierId), 'r1');
    final after = (await commands.mappings(demoFirstSpaceId)).firstWhere((m) => m.id == article.id);
    expect((after.terms.netPriceCents, after.terms.priceCurrency), (777, 'EUR'));
    expect(
      (after.articleRef, after.purchaseUnit, after.terms.minOrderQuantity, after.terms.leadDays),
      (article.articleRef, article.purchaseUnit, article.terms.minOrderQuantity, article.terms.leadDays),
    );
  });

  test('a supplier without the article gets one under the name of the item', () async {
    final known = {for (final m in await commands.mappings(demoFirstSpaceId)) if (m.itemId == article.itemId) m.supplierId};
    final other = (await commands.suppliers(demoFirstSpaceId)).firstWhere((s) => !known.contains(s.id));
    await saveAgreedArticle(commands, demoFirstSpaceId, agreed(supplierId: other.id), 'r2');
    final after = await commands.mappings(demoFirstSpaceId);
    final made = after.singleWhere((m) => m.supplierId == other.id && m.itemId == article.itemId);
    expect((made.articleRef, made.terms.netPriceCents, made.active), ('The item', 777, true));
    final before = after.singleWhere((m) => m.id == article.id);
    expect((before.supplierId, before.articleRef), (article.supplierId, article.articleRef), reason: 'it takes no other article\'s place');
  });
}
