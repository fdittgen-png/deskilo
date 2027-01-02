// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5759 -- two deliveries of one item at one place are two lots in the books. Without a lot code nobody can tell them
// apart, so "On hand" shows one row with their sum; a lot with a code, another variant and another place stay rows of
// their own. A sum whose rows go on in the next page is not shown by half.
import 'package:deskilo/features/stock/domain/on_hand_by_place.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/presentation/stock_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

StockOnHandRow _row(String item, String place, String quantity, String lot, {String? code, String? variant}) => StockOnHandRow(
  workspaceId: 'w',
  itemId: 'i-$item',
  itemName: item,
  lotId: lot,
  lotCode: code,
  locationId: 'p-$place',
  locationCode: place,
  locationName: '',
  quantity: ExactQuantity.parse(quantity),
  unit: 'piece',
  variantId: variant,
  variantLabel: variant == null ? null : 'Size: $variant',
);

List<String> _shown(List<StockOnHandRow> rows, {bool more = false}) => [
  for (final r in onHandByPlace(rows, more: more)) '${r.itemLabel} ${r.locationCode} ${r.lotCode ?? '-'} ${r.quantity}',
];

/// The stock in pages of two.
class _Stock implements StockQueries {
  _Stock(this.rows);

  final List<StockOnHandRow> rows;
  int asked = 0;

  @override
  Future<StockPage<StockOnHandRow>> onHandPage(String workspaceId, {String? itemId, String? locationId, int limit = 50, StockCursor? after}) async {
    asked++;
    final from = (after?['offset'] as int?) ?? 0;
    final more = from + 2 < rows.length;
    return StockPage(rows: rows.skip(from).take(2).toList(), complete: !more, next: more ? {'offset': from + 2} : null);
  }

  @override
  Future<StockPage<StockMovementRow>> movementsPage(String workspaceId, {String? itemId, String? locationId, int limit = 50, StockCursor? after}) async =>
      const StockPage(rows: [], complete: true);

  @override
  Future<StockMovementRow?> movement(String workspaceId, String movementId) async => null;

  @override
  Future<List<StockPlace>> places(String workspaceId) async => const [StockPlace(id: 'p-MAIN', code: 'MAIN', name: '')];

  @override
  Future<List<StockItem>> items(String workspaceId) async => const [StockItem(id: 'i-Coffee', name: 'Coffee', unit: 'piece')];

  @override
  Future<List<StockItem>> unstocked(String workspaceId) async => const [];
}

void main() {
  test('deliveries without a code count together; a code, a variant and a place keep rows apart', () {
    expect(
      _shown([
        _row('Coffee', 'MAIN', '5', 'a'),
        _row('Coffee', 'MAIN', '3', 'b', code: 'L-7'),
        _row('Coffee', 'MAIN', '7.5', 'c'),
        _row('Coffee', 'SHOP', '2', 'd'),
        _row('Coffee', 'SHOP', '1', 'e', variant: 'M'),
        _row('Coffee', 'SHOP', '4', 'f', variant: 'M'),
      ]),
      ['Coffee MAIN - 12.5', 'Coffee MAIN L-7 3', 'Coffee SHOP - 2', 'Coffee · Size: M SHOP - 5'],
    );
  });

  test('one delivery keeps its lot, so that it still opens its own way; a sum names none', () {
    final shown = onHandByPlace([_row('Coffee', 'MAIN', '5', 'a'), _row('Tea', 'MAIN', '1', 'b'), _row('Tea', 'MAIN', '1', 'c')], more: false);
    expect([for (final r in shown) r.lotId], ['a', null]);
  });

  test('while rows follow, the last item and place waits for them; its coded lots do not', () {
    final rows = [_row('Coffee', 'MAIN', '5', 'a'), _row('Tea', 'MAIN', '1', 'b'), _row('Tea', 'MAIN', '9', 'c', code: 'L-1')];
    expect(_shown(rows, more: true), ['Coffee MAIN - 5', 'Tea MAIN L-1 9']);
    expect(_shown(rows), hasLength(3));
    expect(_shown([], more: true), isEmpty);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('#5759 five deliveries of one item over three pages are one row at ${size.width.toInt()} px', (tester) async {
      final stock = _Stock([
        for (final (i, q) in ['1', '2', '3', '4', '5'].indexed) _row('Coffee', 'MAIN', q, 'lot-$i'),
      ]);
      await pumpApp(tester, const StockScreen(), size: size, overrides: [...standardTestOverrides(), stockQueriesProvider.overrideWithValue(stock)]);
      await tester.pumpAndSettle();
      expect(find.text('Coffee'), findsOneWidget);
      expect(find.textContaining('15'), findsOneWidget);
      expect(stock.asked, 3, reason: 'nothing of one item and place can be shown before all of it is read');
      expect(find.text(AppLocalizationsEn().portalDirectoryShowMore), findsNothing);
    });
  }

  testWidgets('#5759 a sum is not shown by half: the rows that go on stand there after the next page', (tester) async {
    final stock = _Stock([_row('Coffee', 'MAIN', '5', 'a'), _row('Tea', 'MAIN', '1', 'b'), _row('Tea', 'MAIN', '2', 'c')]);
    await pumpApp(tester, const StockScreen(), size: const Size(390, 844), overrides: [...standardTestOverrides(), stockQueriesProvider.overrideWithValue(stock)]);
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.text('Tea'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('stock-more')));
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
    expect(find.textContaining('3 piece'), findsOneWidget);
  });
}
