// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4434 (G19) -- "Where is it" as a person uses it, at a phone (390) and a desk (1440) width, over the Demo ledger: the places
// that hold the mugs add up to what the item holds, the goods on the road say from where to where, the pieces of the gift
// basket are listed with their tag, a past day is replayed from the movements (and says the pieces are not shown yet), and a
// failed read says so and can be asked again. The read itself: the answer is parsed as it comes and balances.
// #4432: a piece opens "Every movement of this piece", asked of the chain by the piece and nothing else.
import 'dart:io';

import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/core/demo/data/demo_stock_where_is.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/stock/domain/stock_trace_chain.dart';
import 'package:deskilo/features/stock/domain/stock_where_is.dart';
import 'package:deskilo/features/stock/presentation/stock_where_is_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

class _Failing implements StockWhereIs {
  int calls = 0;

  @override
  Future<WhereIsAnswer> whereIs(String workspaceId, String itemId, {String? lotId, DateTime? at}) async {
    calls++;
    throw StateError('unreachable');
  }
}

/// #4414 -- a read that never reaches the server.
class _Offline implements StockWhereIs {
  int calls = 0;

  @override
  Future<WhereIsAnswer> whereIs(String workspaceId, String itemId, {String? lotId, DateTime? at}) async {
    calls++;
    throw const SocketException('no route to host');
  }
}

class _Chain implements StockTraceChainReader {
  final asked = <String>[];

  @override
  Future<TraceChain> chain(String workspaceId, {String? lotId, String? pieceId, String? movementId, String? counterLineId}) async {
    asked.add('lot=$lotId piece=$pieceId movement=$movementId');
    return const TraceChain(subject: 'piece', steps: []);
  }
}

/// #5225 -- one answer, as a server sends it for a past day: the road as a place of the ledger, no transfers.
class _Fixed implements StockWhereIs {
  _Fixed(this.answer);

  final WhereIsAnswer answer;

  @override
  Future<WhereIsAnswer> whereIs(String workspaceId, String itemId, {String? lotId, DateTime? at}) async => answer;
}

WhereIsAnswer _pastAnswer() => WhereIsAnswer.fromJson({
  'item': {'id': 'i1', 'name': 'Mugs', 'unit': 'piece'},
  'as_of': '2026-11-22T00:00:00+00:00',
  'on_hand': '9.000000',
  'places': [
    {'location_id': 'a', 'location_code': 'MAIN', 'location_name': '', 'location_kind': 'warehouse', 'virtual': false, 'quantity': '7.000000'},
    {'location_id': 'b', 'location_code': 'TRANSIT', 'location_name': '', 'location_kind': 'in_transit', 'virtual': false, 'quantity': '2.000000'},
    {'location_id': 'c', 'location_code': 'LOSS', 'location_name': '', 'location_kind': 'loss', 'virtual': true, 'quantity': '1.000000'},
  ],
  'documents': <Object?>[],
});

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

DemoStockWhereIs _demo() {
  final config = DemoStockConfigCommands('ws-1');
  return DemoStockWhereIs(DemoStockLedger('ws-1', config), DemoStockTags());
}

Future<void> _open(WidgetTester tester, StockWhereIs port, String itemId, Size size, {_Chain? chain, bool routed = false}) async {
  // #5225 -- routed: the screen under a router that also knows Transfers, so a tap on the road can be followed.
  final router = routed
      ? GoRouter(routes: [
          GoRoute(path: '/', builder: (_, _) => StockWhereIsScreen(itemId: itemId)),
          GoRoute(path: Routes.stockTransfers, builder: (_, _) => const Text('transfers-page')),
        ])
      : null;
  await pumpApp(
    tester,
    router == null ? StockWhereIsScreen(itemId: itemId) : null,
    router: router,
    size: size,
    overrides: [
      ...standardTestOverrides(),
      stockWhereIsProvider.overrideWithValue(port),
      // #5225 -- the places as the stock's lists name them
      stockConfigCommandsProvider.overrideWithValue(DemoStockConfigCommands('ws-1')),
      stockTraceChainReaderProvider.overrideWithValue(chain ?? _Chain()),
    ],
  );
  await _frames(tester);
}

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    group('on a $name', () {
      testWidgets('the mugs: every place with its quantity, the road with its from and to, and what the places add up to', (tester) async {
        await _open(tester, _demo(), 'demo-item-mugs', size);
        expect(find.text('Mugs'), findsWidgets);
        expect(find.byKey(const ValueKey('stock-where-on-hand')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-where-now')), findsOneWidget);
        final answer = await _demo().whereIs('ws-1', 'demo-item-mugs');
        expect(answer.balances, isTrue, reason: 'the real places add up to what the item holds');
        expect(answer.places, isNotEmpty);
        for (final p in answer.real) {
          expect(find.byKey(ValueKey('stock-where-place-${p.locationId}--${p.lotId ?? ''}')), findsOneWidget);
        }
        expect(answer.transit, isNotEmpty, reason: 'six mugs are on the road in the Demo');
        expect(find.text(_en.stockWhereIsTransit), findsOneWidget);
        final t = answer.transit!.first;
        // #5225 -- from and to by the words the stock's lists use: a known place by its address and name
        expect(find.byKey(ValueKey('stock-where-transit-${t.transferId}-${t.lotId ?? ''}')), findsOneWidget);
        expect(find.textContaining(_en.stockWhereIsTransitLine('MAIN · Main store', '')), findsOneWidget);
      });

      // #5225 -- on site and on the road are said apart, each once; the places outside say which way the goods went, the
      // shelf by its whole address, the pieces in the reader's plural.
      testWidgets('#5225 the mugs: 46 pieces on site, 6 on the road once, 54 came in and 2 went out', (tester) async {
        await _open(tester, _demo(), 'demo-item-mugs', size);
        final answer = await _demo().whereIs('ws-1', 'demo-item-mugs');
        expect(find.text(_en.stockWhereIsOnSite('46 pieces')), findsOneWidget);
        expect(find.text(_en.stockWhereIsOnRoad('6 pieces')), findsOneWidget);
        expect(find.textContaining('in all'), findsNothing, reason: 'no total mixes on site and the road');
        final road = answer.places.where((p) => p.onTheRoad).single;
        expect(find.byKey(ValueKey('stock-where-away-${road.locationId}-')), findsNothing, reason: 'the road is not a place outside');
        expect(find.byKey(ValueKey('stock-where-place-${road.locationId}--')), findsNothing, reason: 'nor a place on site');
        expect(find.text(_en.stockWhereIsCameIn('54 pieces')), findsOneWidget, reason: 'the supplier: came in, never -54');
        expect(find.text(_en.stockWhereIsWentOut('2 pieces')), findsOneWidget);
        expect(find.textContaining('-54'), findsNothing);
        expect(find.text('MAIN-SHELF-A · Shelf A'), findsOneWidget, reason: 'a shelf by its whole address, as the stock list shows it');
        expect(find.text(_en.purchasesSupplier), findsOneWidget, reason: 'a place outside by the app\'s word, not its code');
        expect(find.textContaining('36 pieces'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5225 at a past day the road is one quantity, never a place outside', (tester) async {
        await _open(tester, _Fixed(_pastAnswer()), 'i1', size);
        expect(find.text(_en.stockWhereIsOnSite('7 pieces')), findsOneWidget);
        expect(find.text(_en.stockWhereIsOnRoad('2 pieces')), findsNWidgets(2), reason: 'on top, and as the road\'s one line');
        expect(find.byKey(const ValueKey('stock-where-transit-total')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-where-away-b-')), findsNothing);
        expect(find.text(_en.stockWhereIsWentOut('1 piece')), findsOneWidget, reason: 'one piece, in the singular');
      });

      testWidgets('#5225 a load on the road opens Transfers, where it is received', (tester) async {
        await _open(tester, _demo(), 'demo-item-mugs', size, routed: true);
        final t = (await _demo().whereIs('ws-1', 'demo-item-mugs')).transit!.first;
        final row = find.byKey(ValueKey('stock-where-transit-${t.transferId}-${t.lotId ?? ''}'));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await _frames(tester);
        expect(find.text('transfers-page'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#5225 at a past day the road\'s one line opens Transfers as it is', (tester) async {
        await _open(tester, _Fixed(_pastAnswer()), 'i1', size, routed: true);
        final row = find.byKey(const ValueKey('stock-where-transit-total'));
        await tester.ensureVisible(row);
        await tester.tap(row);
        await _frames(tester);
        expect(find.text('transfers-page'), findsOneWidget);
      });

      testWidgets('the gift basket: its pieces are listed with their tag', (tester) async {
        await _open(tester, _demo(), 'demo-item-basket', size);
        expect(find.text(_en.stockWhereIsPieces), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-where-piece-demo-piece-1')), findsOneWidget);
        expect(find.textContaining('E2801160600002054AF3E001'), findsOneWidget);
      });

      testWidgets('a piece opens every movement of that piece, asked by the piece alone', (tester) async {
        final chain = _Chain();
        await _open(tester, _demo(), 'demo-item-basket', size, chain: chain);
        final open = find.byKey(const ValueKey('stock-where-piece-chain-demo-piece-1'));
        await tester.ensureVisible(open);
        await tester.tap(open);
        await _frames(tester);
        expect(find.byKey(const ValueKey('stock-chain-sheet')), findsOneWidget);
        expect(find.text(_en.stockChainPieceTitle), findsOneWidget);
        expect(chain.asked, ['lot=null piece=demo-piece-1 movement=null']);
        expect(find.byKey(const ValueKey('stock-chain-empty')), findsOneWidget);
      });

      testWidgets('a failed read says so and asks again; it is never an empty list', (tester) async {
        final port = _Failing();
        await _open(tester, port, 'demo-item-mugs', size);
        expect(find.byKey(const ValueKey('stock-where-failed')), findsOneWidget);
        expect(find.byKey(const ValueKey('stock-where-nowhere')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('stock-where-retry')));
        await _frames(tester);
        expect(port.calls, 2);
      });

      // #4414 -- a read that never reached the server says so, in the shared
      // view's words, and Try again asks again.
      testWidgets('an offline read says there is no connection, with Try again', (tester) async {
        final port = _Offline();
        await _open(tester, port, 'demo-item-mugs', size);
        // A lost connection is retried by the provider before it fails.
        for (var i = 0; i < 12 && find.byKey(const ValueKey('stock-where-failed')).evaluate().isEmpty; i++) {
          await tester.pump(const Duration(seconds: 7));
        }
        expect(find.byKey(const ValueKey('stock-where-failed')), findsOneWidget);
        expect(find.text(_en.readStateOffline), findsOneWidget);
        final before = port.calls;
        await tester.tap(find.byKey(const ValueKey('stock-where-retry')));
        await tester.pump();
        expect(port.calls, greaterThan(before), reason: 'Try again asks again');
      });
    });
  }

  test('a past day is replayed from the movements: before the first booking nothing is held, and the pieces are not claimed', () async {
    final port = _demo();
    final long = await port.whereIs('ws-1', 'demo-item-basket', at: DateTime(2000));
    expect(long.places, isEmpty);
    expect(long.onHand, isNotNull);
    expect(long.balances, isTrue);
    expect(long.pieces, isNull);
    expect(long.transit, isNull);
    final now = await port.whereIs('ws-1', 'demo-item-mugs');
    final today = await port.whereIs('ws-1', 'demo-item-mugs', at: DateTime.utc(2100));
    expect(today.onHand, now.onHand, reason: 'replayed at this moment the movements give the balances');
  });

  test('#5225 every piece is somewhere: what came in from outside is what is on site, on the road and went out again', () async {
    final a = await _demo().whereIs('ws-1', 'demo-item-mugs');
    var outside = ExactQuantity.zero;
    for (final p in a.outside) {
      outside = outside + p.quantity;
    }
    expect(a.onSite + a.onTheRoad + outside, ExactQuantity.zero, reason: '54 - 2 = 46 + 6, once');
    expect(a.outside.where((p) => p.cameIn), isNotEmpty);
    expect(a.onTheRoad, ExactQuantity.parse('6'));
  });

  test('the answer of the server is read as it comes: places, road, documents, pieces, and the balance', () {
    final a = WhereIsAnswer.fromJson({
      'item': {'id': 'i1', 'name': 'Mugs', 'unit': 'piece'},
      'lot_id': null,
      'as_of': null,
      'on_hand': '9.000000',
      'places': [
        {'location_id': 'a', 'location_code': 'MAIN', 'location_name': '', 'location_kind': 'warehouse', 'virtual': false, 'variant_id': null, 'variant_label': null, 'lot_id': 'l1', 'lot_code': 'L-1', 'expires_on': null, 'quantity': '7.000000'},
        {'location_id': 'b', 'location_code': 'TRANSIT', 'location_name': '', 'location_kind': 'in_transit', 'virtual': false, 'variant_id': null, 'variant_label': null, 'lot_id': 'l1', 'lot_code': 'L-1', 'expires_on': null, 'quantity': '2.000000'},
        {'location_id': 'c', 'location_code': 'LOSS', 'location_name': '', 'location_kind': 'loss', 'virtual': true, 'variant_id': null, 'variant_label': null, 'lot_id': 'l1', 'lot_code': 'L-1', 'expires_on': null, 'quantity': '1.000000'},
      ],
      'transit': [
        {'transfer_id': 't', 'from_location_code': 'MAIN', 'to_location_code': 'ANNEX', 'variant_id': null, 'lot_id': 'l1', 'quantity': '2.000000'},
      ],
      'documents': [
        {'movement_id': 'm', 'reason': 'loss', 'occurred_at': '2026-11-22T10:00:00+00:00', 'from_location_code': 'MAIN', 'to_location_code': 'LOSS', 'quantity': '1.000000', 'invoice_id': null, 'event_id': null, 'receipt_line_id': null, 'purchase_line_id': null},
      ],
      'pieces': <Object?>[],
      'pieces_more': false,
    });
    expect(a.balances, isTrue);
    expect(a.real.length, 2);
    // #5225 -- the server counts the road among its real places: the screen says it apart
    expect((a.onSite, a.onTheRoad), (ExactQuantity.parse('7'), ExactQuantity.parse('2')));
    expect(a.onSitePlaces.map((p) => p.locationCode), ['MAIN']);
    expect(a.outside.map((p) => p.locationCode), ['LOSS']);
    expect(a.transit!.single.toCode, 'ANNEX');
    expect(a.documents.single.reason, 'loss');
    expect(a.pieces, isEmpty);
  });
}
