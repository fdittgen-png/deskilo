// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery sheet names what leaves, from where and on which day: a scan field for tracked lines only, pieces complete
// before anything is sent, a refusal that keeps what was scanned, and an untouched sheet that sends what it always sent.
import 'package:deskilo/app/goods_leave_from.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_section.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/stock/presentation/delivery_scan_field.dart' show deliveryCodesFromStock, deliveryScannerFromStock;
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
ExactQuantity _q(String t) => ExactQuantity.parse(t);

const _main = DeliveryPlace(id: 'p1', code: 'MAIN', name: '', lineIds: {'drills', 'milk'});
const _north = DeliveryPlace(id: 'p2', code: 'NORTH', name: '', lineIds: {'drills'});
const _northAll = DeliveryPlace(id: 'p2', code: 'NORTH', name: '', lineIds: {'drills', 'milk'});
const _southAll = DeliveryPlace(id: 'p3', code: 'SOUTH', name: '', lineIds: {'drills', 'milk'});

/// Remembers what was sent; answers the facts it was given, and refuses once when told to.
class _Port implements GoodsDeliveryPort {
  _Port({this.places = const [_main], this.tracked = true});

  final List<DeliveryPlace> places;
  final bool tracked;
  final sent = <({Map<String, String> lines, DeliveryExtras extras})>[];
  PostgrestException? refuse;

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => DeliveryFacts(
    today: DateTime(2026, 12, 20),
    since: DateTime(2026, 12, 18),
    salePlace: _main,
    places: places,
    lines: tracked
        ? const {'drills': LineTracking(itemId: 'drill', byPiece: true), 'milk': LineTracking(itemId: 'milk')}
        : const {},
  );

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async => const [];

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) async {
    if (refuse case final e?) {
      refuse = null;
      throw e;
    }
    sent.add((lines: {for (final e in lines.entries) e.key: e.value.text}, extras: extras));
    return const DeliveryMade(deliveryId: 'd1', replayed: false);
  }

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

const _atMain = {'p1': 'MAIN'};
const _stock = {
  'A': ScannedGoods(kind: ScannedGoodsKind.piece, code: 'A', itemId: 'drill', places: _atMain),
  'B': ScannedGoods(kind: ScannedGoodsKind.piece, code: 'B', itemId: 'drill', places: {'p1': 'MAIN', 'p2': 'NORTH'}),
  'SAW': ScannedGoods(kind: ScannedGoodsKind.piece, code: 'SAW', itemId: 'saw', places: _atMain),
  'L7': ScannedGoods(kind: ScannedGoodsKind.lot, code: 'L7', itemId: 'milk', lotId: 'lot-7', lot: 'L7', places: _atMain),
};

/// The field in the place of the stock's own, answering from [_stock].
Widget _scanner(ValueChanged<ScannedGoods> onGoods, {String? error}) => TextField(
  key: const ValueKey('scan'),
  decoration: InputDecoration(errorText: error),
  onSubmitted: (code) => onGoods(_stock[code] ?? ScannedGoods(kind: ScannedGoodsKind.unknown, code: code)),
);

/// What the app puts behind the seams of the sheet; this test answers in their place.
final _seams = [goodsLeaveFromApp, deliveryScannerFromStock, deliveryCodesFromStock];

/// Lets a sheet open, or an answer arrive and be shown.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the sheet over two drills, two milk and one untracked line.
Future<void> _open(WidgetTester tester, _Port port, Size size, {bool readsStock = true}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: GoodsDeliverySection(
          workspaceId: 'ws-1',
          source: GoodsDeliverySource.order,
          sourceId: 'o-1',
          lines: [
            (lineId: 'drills', label: 'Drill', quantity: _q('2')),
            (lineId: 'milk', label: 'Milk', quantity: _q('2')),
            (lineId: 'bags', label: 'Bags', quantity: _q('1')),
          ],
          canDeliver: true,
        ),
      ),
    ),
    size: size,
    overrides: [
      for (final o in standardTestOverrides())
        if (!_seams.any((s) => identical(s, o))) o,
      goodsLeaveFromProvider.overrideWith((ref) => 'MAIN'),
      goodsDeliveryPortProvider.overrideWithValue(port),
      deliveryScannerProvider.overrideWith((ref) => _scanner),
      deliveryCodesReadableProvider.overrideWith((ref) => readsStock),
    ],
  );
  await _frames(tester);
  await tester.tap(find.byKey(const ValueKey('goods-deliver')));
  await _frames(tester);
}

Future<void> _scan(WidgetTester tester, String code) async {
  await tester.ensureVisible(find.byKey(const ValueKey('scan')));
  await tester.enterText(find.byKey(const ValueKey('scan')), code);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _frames(tester);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pump();
  await tester.tap(find.byKey(ValueKey(key)));
  await _frames(tester);
}

void main() {
  for (final size in const [Size(390, 844), Size(1280, 900)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('without a tracked line there is no field, and the untouched sheet sends what it sends today', (tester) async {
        final port = _Port(tracked: false);
        await _open(tester, port, size);
        expect(find.byKey(const ValueKey('scan')), findsNothing);
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent.single.lines, {'drills': '2', 'milk': '2', 'bags': '1'});
        expect(port.sent.single.extras.isEmpty, isTrue);
      });

      testWidgets('one of two pieces is not sent; both are, by name, and the lot by the first expiry', (tester) async {
        final port = _Port();
        await _open(tester, port, size);
        expect(find.byKey(const ValueKey('scan')), findsOneWidget);
        expect(find.text(_en.goodsDeliverLotsByExpiry), findsOneWidget);
        expect(find.byKey(const ValueKey('goods-deliver-pieces-bags')), findsNothing);
        await _scan(tester, 'A');
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent, isEmpty);
        expect(find.text(_en.goodsDeliverPiecesMissing('1')), findsOneWidget);
        await _scan(tester, 'B');
        expect(find.text(_en.goodsDeliverPieces('2', '2')), findsOneWidget);
        await _tap(tester, 'goods-deliver-submit');
        final picks = port.sent.single.extras.picks;
        expect(picks.keys, ['drills']);
        expect(picks['drills']!.map((p) => p.toJson()), [{'tag': 'A'}, {'tag': 'B'}]);
      });

      testWidgets('a piece twice, of another item, unknown: said at the field; one can be taken back', (tester) async {
        await _open(tester, _Port(), size);
        await _scan(tester, 'A');
        await _scan(tester, 'A');
        expect(find.text(_en.goodsDeliverPickTwice('A')), findsOneWidget);
        await _scan(tester, 'SAW');
        expect(find.text(_en.goodsDeliverPickOther('SAW')), findsOneWidget);
        await _scan(tester, 'ZZ');
        expect(find.text(_en.goodsDeliverPickUnknown('ZZ')), findsOneWidget);
        await _tap(tester, 'goods-deliver-drop-drills-A');
        expect(find.text(_en.goodsDeliverPieces('0', '2')), findsOneWidget);
      });

      testWidgets('a scanned lot takes the quantity of its line, and must come to it', (tester) async {
        final port = _Port();
        await _open(tester, port, size);
        await _scan(tester, 'A');
        await _scan(tester, 'B');
        await _scan(tester, 'L7');
        await tester.enterText(find.byKey(const ValueKey('goods-deliver-lot-milk-lot-7')), '1');
        await _tap(tester, 'goods-deliver-submit');
        expect(find.text(_en.goodsDeliverLotsDiffer('1', '2')), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('goods-deliver-lot-milk-lot-7')), '2');
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent.single.extras.picks['milk']!.single.toJson(), {'lot_id': 'lot-7', 'quantity': '2'});
      });

      testWidgets('another place takes back what does not lie there; the place is asked only when there are two', (tester) async {
        final port = _Port(places: const [_main, _north]);
        await _open(tester, port, size);
        await _scan(tester, 'A');
        await _scan(tester, 'B');
        await _tap(tester, 'goods-deliver-change');
        await _tap(tester, 'goods-deliver-place');
        await tester.tap(find.text('NORTH').last);
        await _frames(tester);
        expect(find.text(_en.goodsDeliverTakenBack('NORTH', 'A')), findsOneWidget);
        expect(find.text(_en.goodsDeliverPieces('1', '2')), findsOneWidget);
      });

      testWidgets('everything in one other place: that place is proposed, said and sent', (tester) async {
        final port = _Port(places: const [_northAll]);
        await _open(tester, port, size);
        expect(find.text(_en.goodsDeliverTodayFrom('NORTH')), findsOneWidget);
        expect(find.text(_en.goodsDeliverTodayFrom('MAIN')), findsNothing);
        await _tap(tester, 'goods-deliver-change');
        expect(find.byKey(const ValueKey('goods-deliver-place')), findsOneWidget);
        await _scan(tester, 'B');
        // A lies in the usual place alone, which this delivery does not leave from
        await _scan(tester, 'A');
        expect(find.text(_en.goodsDeliverPickLiesIn('A', 'MAIN')), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('goods-deliver-drills')), '1');
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent.single.extras.placeId, 'p2');
      });

      testWidgets('the button names the place only where there is another one to choose', (tester) async {
        for (final (places, said) in [
          (const [_main], _en.goodsDeliverChangeDay),
          (const [_northAll], _en.goodsDeliverChangeDay),
          (const [_main, _north], _en.goodsDeliverChange),
        ]) {
          await _open(tester, _Port(places: places), size);
          expect(find.descendant(of: find.byKey(const ValueKey('goods-deliver-change')), matching: find.text(said)), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('two other places and nothing in the usual one: the place is asked before anything is sent', (tester) async {
        final port = _Port(places: const [_northAll, _southAll], tracked: false);
        await _open(tester, port, size);
        expect(find.text(_en.goodsDeliverToday), findsOneWidget);
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent, isEmpty);
        expect(find.text(_en.goodsDeliverPlaceMissing), findsOneWidget);
        await _tap(tester, 'goods-deliver-place');
        await tester.tap(find.text('SOUTH').last);
        await _frames(tester);
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent.single.extras.placeId, 'p3');
      });

      testWidgets('a line left out does not decide the place', (tester) async {
        final port = _Port(places: const [_main, _north], tracked: false);
        await _open(tester, port, size);
        await tester.enterText(find.byKey(const ValueKey('goods-deliver-drills')), '0');
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent.single.lines.keys, isNot(contains('drills')));
        expect(port.sent.single.extras.isEmpty, isTrue);
      });

      testWidgets('who may not read the stock reads a sentence, and only where a line is kept piece by piece', (tester) async {
        await _open(tester, _Port(), size, readsStock: false);
        expect(find.byKey(const ValueKey('scan')), findsNothing);
        expect(find.text(_en.goodsDeliverPiecesNeedStock), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('goods-deliver-drills')), '0');
        await _frames(tester);
        expect(find.text(_en.goodsDeliverPiecesNeedStock), findsNothing);
      });

      testWidgets('a day in the past is sent, tomorrow is not; one place is not asked about', (tester) async {
        final port = _Port();
        await _open(tester, port, size);
        await _scan(tester, 'A');
        await _scan(tester, 'B');
        await _tap(tester, 'goods-deliver-change');
        expect(find.byKey(const ValueKey('goods-deliver-place')), findsNothing);
        final day = find.descendant(of: find.byKey(const ValueKey('goods-deliver-day')), matching: find.byType(EditableText));
        await tester.enterText(day, '12/21/2026');
        await _frames(tester);
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent, isEmpty);
        await tester.enterText(day, '12/19/2026');
        await _frames(tester);
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent.single.extras.day, DateTime(2026, 12, 19));
        expect(port.sent.single.extras.placeId, isNull);
      });

      for (final (reason, said) in [
        ('"expired"', _en.goodsDeliverPickExpired('B')),
        ('"elsewhere", "place": "NORTH"', _en.goodsDeliverPickLiesIn('B', 'NORTH')),
      ]) {
        testWidgets('the server refuses the second piece: $reason', (tester) async {
          final port = _Port()
            ..refuse = PostgrestException(
              message: 'refused',
              code: DkCode.dkj10,
              details: '{"line_id": "drills", "pick": 2, "reason": $reason}',
            );
          await _open(tester, port, size);
          await _scan(tester, 'A');
          await _scan(tester, 'B');
          await _tap(tester, 'goods-deliver-submit');
          expect(find.text(_en.goodsDeliverPickAt('Drill', said)), findsOneWidget);
        });
      }

      testWidgets('a refusal names the line and the piece and keeps what was scanned', (tester) async {
        final port = _Port()
          ..refuse = const PostgrestException(
            message: 'refused',
            code: DkCode.dkj10,
            details: '{"line_id": "drills", "pick": 2, "reason": "gone"}',
          );
        await _open(tester, port, size);
        await _scan(tester, 'A');
        await _scan(tester, 'B');
        await _tap(tester, 'goods-deliver-submit');
        expect(find.text(_en.goodsDeliverPickAt('Drill', _en.goodsDeliverPickGone('B'))), findsOneWidget);
        expect(find.text(_en.goodsDeliverPieces('2', '2')), findsOneWidget);
        await _tap(tester, 'goods-deliver-submit');
        expect(port.sent.single.extras.picks['drills'], hasLength(2));
      });
    });
  }
}
