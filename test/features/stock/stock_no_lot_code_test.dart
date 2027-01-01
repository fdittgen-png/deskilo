// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods without a lot have no lot, however the server says it: null, an empty code and a blank one are the same thing
// in every answer of the stock that carries an optional code, and a real code is kept as it was given. The pages that
// read those answers then show the place alone and "No lot", never the word "Lot" with nothing behind it.
import 'dart:async';

import 'package:deskilo/features/stock/application/stock_view.dart';
import 'package:deskilo/features/stock/domain/goods_to_count.dart';
import 'package:deskilo/features/stock/domain/handling_units.dart';
import 'package:deskilo/features/stock/domain/stock_bulk_read.dart';
import 'package:deskilo/features/stock/domain/stock_code_resolver.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/domain/stock_trace.dart';
import 'package:deskilo/features/stock/domain/stock_trace_chain.dart';
import 'package:deskilo/features/stock/domain/stock_track_find.dart';
import 'package:deskilo/features/stock/domain/stock_where_is.dart';
import 'package:deskilo/features/stock/presentation/stock_movement_screen.dart';
import 'package:deskilo/features/stock/presentation/stock_screen.dart';
import 'package:deskilo/features/stock/presentation/stock_where_is_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Map<String, Object?> _held(Object? code) => {
  'workspace_id': 'ws-1', 'item_id': 'i', 'item_name': 'Wine', 'lot_id': 'lot-1', 'lot_code': code,
  'location_id': 'p-MAIN', 'location_code': 'MAIN', 'location_name': '', 'quantity': '6', 'unit': 'piece', //
};

Map<String, Object?> _moved(Object? code) => {
  'workspace_id': 'ws-1', 'id': 'm-1', 'item_id': 'i', 'item_name': 'Wine', 'lot_id': 'lot-1', 'lot_code': code,
  'from_location_id': 'p-SUPPLIER', 'from_location_code': 'SUPPLIER', 'to_location_id': 'p-MAIN', 'to_location_code': 'MAIN',
  'quantity': '6', 'unit': 'piece', 'entered_quantity': '6', 'entered_unit': 'piece',
  'occurred_at': '2026-11-22T10:00:00+00:00', 'reason': 'receipt', //
};

Map<String, Object?> _place(Object? code) => {
  'location_id': 'p-MAIN', 'location_code': 'MAIN', 'location_name': '', 'location_kind': 'warehouse', 'virtual': false,
  'quantity': '6', 'lot_id': 'lot-1', 'lot_code': code, //
};

/// Every answer of the stock that carries a code the goods may not have, and how it is read.
final _codes = <String, String? Function(Object? code)>{
  'on hand': (c) => StockOnHandRow.fromJson(_held(c)).lotCode,
  'a movement': (c) => StockMovementRow.fromJson(_moved(c)).lotCode,
  'where it is': (c) => WhereIsPlace.fromJson(_place(c)).lotCode,
  'the trace of a movement': (c) => StockTrace.fromJson(
    JsonReader.of({
      'movement': {'movement_id': 'm-1', 'quantity': '6', 'reason': 'receipt'},
      'lot': {'lot_id': 'lot-1', 'lot_code': c},
      'purchase': {'state': 'not_linked'},
    }, context: 'test'),
  ).lotCode,
  'the chain of a lot': (c) => TraceChain.fromJson({'subject': 'lot', 'lot': {'code': c}}).lotCode,
  'the chain of a piece': (c) => TraceChain.fromJson({'subject': 'piece', 'piece': {'tag': c}}).pieceTag,
  'a scanned code': (c) => StockCodeResolution.fromJson({'kind': 'tag', 'code': 'X', 'lot': {'id': 'lot-1', 'code': c}}).lotCode,
  'a code of a bulk read': (c) => BulkCode.fromJson({'input': 'X', 'kind': 'tag', 'lot': {'code': c}}).lotCode,
  'goods to count, the lot': (c) => _toCount(lot: c).lotCode,
  'goods to count, the piece': (c) => _toCount(piece: c).piece,
  'a found lot': (c) => TrackFindLot.fromJson({'id': 'lot-1', 'item_id': 'i', 'code': c}).code,
  'the label of a found lot': (c) => TrackFindLot.fromJson({'id': 'lot-1', 'item_id': 'i', 'label_code': c}).labelCode,
  'the label of a handling unit': (c) =>
      HandlingUnit.fromJson({'id': 'u', 'code': 'P-1', 'label_code': c, 'location_id': 'p-MAIN', 'revision': 1}).labelCode,
};

GoodsToCount _toCount({Object? lot, Object? piece}) =>
    GoodsToCount.fromJson({'id': 'g', 'item_id': 'i', 'item_name': 'Wine', 'quantity': '1', 'lot_code': lot, 'piece': piece});

/// A stock of one row and one movement, as the server answers them.
class _Stock implements StockQueries {
  _Stock(this.code);

  final Object? code;

  @override
  Future<StockPage<StockOnHandRow>> onHandPage(String workspaceId, {String? itemId, String? locationId, int limit = 50, StockCursor? after}) async =>
      StockPage(rows: [StockOnHandRow.fromJson(_held(code))], complete: true);

  @override
  Future<StockPage<StockMovementRow>> movementsPage(String workspaceId, {String? itemId, String? locationId, int limit = 50, StockCursor? after}) async =>
      StockPage(rows: [StockMovementRow.fromJson(_moved(code))], complete: true);

  @override
  Future<StockMovementRow?> movement(String workspaceId, String movementId) async => StockMovementRow.fromJson(_moved(code));

  @override
  Future<List<StockPlace>> places(String workspaceId) async => const [StockPlace(id: 'p-MAIN', code: 'MAIN', name: '')];

  @override
  Future<List<StockItem>> items(String workspaceId) async => const [StockItem(id: 'i', name: 'Wine', unit: 'piece')];

  @override
  Future<List<StockItem>> unstocked(String workspaceId) async => const [];
}

/// Where the item is, as the server answers it.
class _Where implements StockWhereIs {
  _Where(this.code);

  final Object? code;

  @override
  Future<WhereIsAnswer> whereIs(String workspaceId, String itemId, {String? lotId, DateTime? at}) async => WhereIsAnswer.fromJson({
    'item': {'id': 'i', 'name': 'Wine', 'unit': 'piece'},
    'as_of': null,
    'on_hand': '6',
    'places': [_place(code)],
    'documents': <Object?>[],
  });
}

/// A stock whose places answer when the test says so: the goods at MAIN have a lot, those at SHOP have none.
class _TwoPlaces extends _Stock {
  _TwoPlaces() : super('L-7');

  final shop = Completer<void>();

  @override
  Future<List<StockPlace>> places(String workspaceId) async => const [StockPlace(id: 'p-MAIN', code: 'MAIN', name: ''), StockPlace(id: 'p-SHOP', code: 'SHOP', name: '')];

  @override
  Future<StockPage<StockOnHandRow>> onHandPage(String workspaceId, {String? itemId, String? locationId, int limit = 50, StockCursor? after}) async {
    if (locationId != 'p-SHOP') return super.onHandPage(workspaceId);
    await shop.future;
    return StockPage(rows: [StockOnHandRow.fromJson({..._held(''), 'location_id': 'p-SHOP', 'location_code': 'SHOP'})], complete: true);
  }
}

Future<void> _open(WidgetTester tester, Widget page, Object? code, Size size, {Locale? locale}) async {
  await pumpApp(
    tester,
    page,
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(_Stock(code)),
      stockWhereIsProvider.overrideWithValue(_Where(code)),
    ],
  );
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The word "Lot" as this language writes it before a code, without the space.
String _lotWord(AppLocalizations l10n) => l10n.stockLotLabel('').trim();

void main() {
  for (final MapEntry(key: answer, value: read) in _codes.entries) {
    test('$answer: null, empty and blank are no code; a real one is kept', () {
      for (final none in [null, '', '  ']) {
        expect(read(none), isNull, reason: 'sent as ${none == null ? 'null' : '"$none"'}');
      }
      expect(read('L-7'), 'L-7');
    });
  }

  for (final size in const [Size(390, 844), Size(1280, 900)]) {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('goods without a lot at ${size.width.toInt()} px in $locale: the place alone, and "No lot"', (tester) async {
        final l10n = lookupAppLocalizations(locale);
        final lot = find.textContaining(_lotWord(l10n), findRichText: true);

        await _open(tester, const StockScreen(), '', size, locale: locale);
        expect(find.text('Wine'), findsOneWidget);
        expect(find.textContaining('MAIN'), findsOneWidget);
        expect(lot, findsNothing, reason: 'the word for a lot needs a code behind it');

        await tester.pumpWidget(const SizedBox.shrink());
        await _open(tester, const StockWhereIsScreen(itemId: 'i'), '', size, locale: locale);
        expect(find.textContaining('MAIN'), findsWidgets);
        expect(lot, findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await _open(tester, const StockMovementScreen(movementId: 'm-1'), '', size, locale: locale);
        expect(find.descendant(of: find.byKey(const ValueKey('stock-movement-lot')), matching: find.text(l10n.stockNoLot)), findsOneWidget);
      });
    }

    testWidgets('another place chosen at ${size.width.toInt()} px: no older lot stands beside its goods, nor while they are read', (tester) async {
      final stock = _TwoPlaces();
      await pumpApp(tester, const StockScreen(), size: size, overrides: [...standardTestOverrides(), stockQueriesProvider.overrideWithValue(stock)]);
      await tester.pumpAndSettle();
      expect(find.textContaining('L-7'), findsOneWidget);

      ProviderScope.containerOf(tester.element(find.byType(StockScreen))).read(stockViewProvider.notifier).filter(locationId: 'p-SHOP');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('L-7'), findsNothing, reason: 'while the goods of the other place are read');

      stock.shop.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stock-onhand-i-p-SHOP-lot-1')), findsOneWidget);
      expect(find.textContaining('L-7'), findsNothing);
    });

    testWidgets('a real lot is shown at ${size.width.toInt()} px', (tester) async {
      final l10n = lookupAppLocalizations(const Locale('en'));
      await _open(tester, const StockScreen(), 'L-7', size);
      expect(find.textContaining(l10n.stockLotLabel('L-7')), findsOneWidget);
    });
  }
}
