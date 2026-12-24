// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While a variant of an item is still to be chosen and variants have prices of their own, a line of a quote or an order
// shows no price: the item's price would be gone after the save. Chosen, the variant's price is there.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/domain/line_variant.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/item_variants_provider.dart';
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'unfinished_draft_bench.dart';

/// A server that states 12 for the item and 15 for its red variant.
class _Server implements LinePriceReader {
  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    final price = question.variantId == 'v-red' ? '15' : '12';
    return ConfiguredLinePrice(unitPrice: price, price: LinePrice(LinePriceSource.list, listUnitPrice: price));
  }
}

const _red = LineVariant(id: 'v-red', label: 'Colour: Red', priceCents: 1500);
const _blue = LineVariant(id: 'v-blue', label: 'Colour: Blue');

/// Twelve mugs at a typed price, their variant not chosen.
const _mugs = StandaloneLine(
  description: 'Mugs',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '47',
  itemId: 'item-mugs',
  supply: 'goods',
  lineNo: '10',
  price: LinePrice(LinePriceSource.manual),
);

/// The price the reader of a draft's lines answers for the mugs, with [variants] to choose from (null: unread).
Future<String?> _answer(List<LineVariant>? variants, {String? variantId}) async {
  final container = ProviderContainer(
    overrides: [
      linePriceReaderProvider.overrideWithValue(_Server()),
      itemVariantsProvider.overrideWith((ref, key) async => variants ?? (throw StateError('unreached'))),
    ],
    retry: (_, _) => null,
  );
  addTearDown(container.dispose);
  final question = LinePriceQuestion(itemId: 'item-mugs', unit: 'piece', variantId: variantId);
  return (await container.read(draftLinePriceReaderProvider).linePrice('ws', question)).unitPrice;
}

void main() {
  final l10n = AppLocalizationsEn();

  test('no price while a variant with a price of its own may still be chosen', () async {
    expect(await _answer(const [_red, _blue]), isNull);
    expect(await _answer(const [_red, _blue], variantId: 'v-red'), '15');
    expect(await _answer(const [_red, _blue], variantId: 'v-blue'), '12', reason: 'it has the price of the item');
  });

  test('the price of the item where its variants have none of their own, or cannot be read', () async {
    expect(await _answer(const [_blue]), '12');
    expect(await _answer(const []), '12');
    expect(await _answer(null), '12');
  });

  for (final (kind, address) in [
    ('quote', Routes.moneyQuoteEdit('quote-1')),
    ('order', Routes.moneyOrderEdit('order-1')),
  ]) {
    testWidgets('the $kind editor has no configured price to take until the variant is chosen', (tester) async {
      await openUnfinishedDraft(
        tester,
        address,
        width: 390,
        lines: const [_mugs],
        extra: [
          linePriceReaderProvider.overrideWithValue(_Server()),
          itemVariantsProvider.overrideWith((ref, key) async => const [_red, _blue]),
        ],
      );
      final reset = find.byKey(const ValueKey('standalone-line-0-price-reset'));
      String price() => draftField(tester, 'standalone-line-0-price').controller.text;
      await tester.ensureVisible(reset);
      await tapDraft(tester, 'standalone-line-0-price-reset');
      expect(price(), '47', reason: 'the price of the item is no price of the line yet');

      final variant = find.byKey(const ValueKey('standalone-line-0-variant'));
      await tester.ensureVisible(variant);
      await tapDraft(tester, 'standalone-line-0-variant');
      await tester.tap(find.text('Colour: Red').last);
      await settleDraft(tester);
      expect(find.text(l10n.lineAskVariant), findsNothing);
      await tester.ensureVisible(reset);
      await tapDraft(tester, 'standalone-line-0-price-reset');
      expect(price(), '15.00');
    });
  }
}
