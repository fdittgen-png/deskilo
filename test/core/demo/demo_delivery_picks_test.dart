// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo delivers goods that are followed as the server does: gift baskets piece by piece, a crate of apples by its lot. A
// delivery names them, says its day and its place, and is refused for the server's reasons.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/goods_delivery_refusal.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_journey.dart';

const _basketA = 'E2801160600002054AF3E001';
const _basketB = 'E2801160600002054AF3E002';

/// The order of the scenario: two gift baskets and a crate of apples, confirmed today.
typedef _Desk = ({ProviderContainer container, GoodsDeliveryPort port, String order, String baskets, String apples});

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

StandaloneLine _line(String description, String item, String quantity) => StandaloneLine(
  description: description,
  quantity: quantity,
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '30',
  supply: 'goods',
  itemId: item,
);

/// Opens the Demo as its owner and confirms the order there.
Future<_Desk> _open(WidgetTester tester, {Size size = const Size(1280, 1600)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await _frames(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  final orders = container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
  final port = container.read(goodsDeliveryPortProvider);
  final customer = orders.owing(demoFirstSpaceId).first.subjectId;
  orders.seedConfirmed(
    demoFirstSpaceId,
    subjectId: customer,
    lines: [_line('Gift basket', 'demo-item-basket', '2'), _line('Crate of apples', 'demo-item-apples', '1')],
    orderedOn: journey.fixture.seededAt.subtract(const Duration(days: 2)),
  );
  final order = orders.owing(demoFirstSpaceId).last.id;
  final lines = orders.linesInForce(demoFirstSpaceId, order);
  return (container: container, port: port, order: order, baskets: lines.first.lineId!, apples: lines.last.lineId!);
}

/// The goods [code] names, as the desk's scan field reads them.
Future<ScannedGoods> _scan(_Desk desk, String code) async {
  final answer = await desk.container.read(stockCodeResolverProvider).resolve(demoFirstSpaceId, code);
  return ScannedGoods(
    kind: answer.isPieceTag ? ScannedGoodsKind.piece : ScannedGoodsKind.lot,
    code: answer.code,
    itemId: answer.item?.id,
    lotId: answer.lotId,
    lot: answer.lotCode,
  );
}

Future<void> _deliver(
  _Desk desk,
  Map<String, String> lines, {
  Map<String, List<DeliveryPick>> picks = const {},
  DateTime? day,
  String? place,
  String request = 'r',
}) => desk.port.deliver(
  demoFirstSpaceId,
  GoodsDeliverySource.order,
  desk.order,
  lines: {for (final e in lines.entries) e.key: ExactQuantity.parse(e.value)},
  requestId: request,
  extras: DeliveryExtras(picks: picks, day: day, placeId: place),
);

/// The pieces [codes] named for the line [line].
Future<Map<String, List<DeliveryPick>>> _pieces(_Desk desk, String line, List<String> codes) async => {
  line: [for (final c in codes) DeliveryPick(lineId: line, goods: await _scan(desk, c), byPiece: true)],
};

Future<Map<String, List<DeliveryPick>>> _lot(_Desk desk, String line, String code, String quantity) async => {
  line: [
    DeliveryPick(lineId: line, goods: await _scan(desk, code), byPiece: false, quantity: ExactQuantity.parse(quantity)),
  ],
};

Matcher _refused(String code, [String? reason]) => throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', code)
      .having((e) => pickRefusalReason(e.details as String?), 'reason', reason),
);

void main() {
  testWidgets('the facts: how each line is followed, the places that hold it, the days that may be said', (tester) async {
    final desk = await _open(tester);
    final facts = await desk.port.facts(demoFirstSpaceId, GoodsDeliverySource.order, desk.order);
    expect(facts.lines[desk.baskets]?.byPiece, isTrue);
    expect(facts.lines[desk.apples]?.byPiece, isFalse);
    expect(facts.salePlace?.code, 'MAIN');
    expect({for (final p in facts.places) p.code: p.lineIds}, {
      'BACK': {desk.apples},
      'MAIN': {desk.baskets},
      'SHELF-A': {desk.apples},
    });
    expect(facts.today!.difference(facts.since!).inDays, 2);
    expect(facts.delivered, isEmpty);
  });

  testWidgets('pieces and a lot leave on their own days and places, and the record names them', (tester) async {
    final desk = await _open(tester);
    final before = await desk.port.facts(demoFirstSpaceId, GoodsDeliverySource.order, desk.order);
    final back = before.places.firstWhere((p) => p.code == 'BACK').id;
    await _deliver(desk, {desk.baskets: '2'}, picks: await _pieces(desk, desk.baskets, [_basketA, _basketB]), day: before.since);
    await _deliver(desk, {desk.apples: '1'}, picks: await _lot(desk, desk.apples, 'APPLES-1', '1'), place: back, request: 'r2');
    final facts = await desk.port.facts(demoFirstSpaceId, GoodsDeliverySource.order, desk.order);
    expect([for (final g in facts.delivered[desk.baskets]!) g.tag], [_basketA, _basketB]);
    expect(facts.delivered[desk.apples]!.single.lot, 'APPLES-1');
    expect(facts.delivered[desk.apples]!.single.expiresOn, isNotNull);
    expect(facts.places.map((p) => p.code), ['MAIN', 'SHELF-A'], reason: 'the back room holds none any more');
    final made = await desk.port.deliveries(demoFirstSpaceId, GoodsDeliverySource.order, desk.order);
    expect(made.map((d) => d.deliveredOn), [before.since, before.today]);
    await desk.port.track(demoFirstSpaceId, made.first.id, const DeliveryCarriage(carrier: 'DHL', trackingCode: '1'));
    final tracked = await desk.port.deliveries(demoFirstSpaceId, GoodsDeliverySource.order, desk.order);
    expect(tracked.first.deliveredOn, before.since, reason: 'the carrier changes no day');
    final where = await desk.container.read(stockWhereIsProvider).whereIs(demoFirstSpaceId, 'demo-item-basket');
    expect(where.pieces!.where((p) => p.state == 'in_stock'), hasLength(3));
  });

  testWidgets('it refuses for the reasons of the server and moves nothing', (tester) async {
    final desk = await _open(tester);
    final facts = await desk.port.facts(demoFirstSpaceId, GoodsDeliverySource.order, desk.order);
    final [back, shelf] = [for (final code in ['BACK', 'SHELF-A']) facts.places.firstWhere((p) => p.code == code).id];
    final one = {desk.baskets: '1'};
    final crate = {desk.apples: '1'};
    await expectLater(_deliver(desk, one), _refused(DkCode.dkj11));
    await expectLater(
      _deliver(desk, one, picks: await _pieces(desk, desk.baskets, [_basketA, _basketB])),
      _refused(DkCode.dkj11),
    );
    await expectLater(
      _deliver(desk, {desk.baskets: '2'}, picks: await _pieces(desk, desk.baskets, [_basketA, _basketA])),
      _refused(DkCode.dkj10, 'twice'),
    );
    final basket = await _pieces(desk, desk.baskets, [_basketA]);
    await expectLater(_deliver(desk, one, picks: basket, place: back), _refused(DkCode.dkj10, 'elsewhere'));
    await expectLater(
      _deliver(desk, crate, picks: await _lot(desk, desk.apples, 'BASKET-1', '1')),
      _refused(DkCode.dkj10, 'other_item'),
    );
    await expectLater(
      _deliver(desk, crate, picks: await _lot(desk, desk.apples, 'APPLES-OLD', '1'), place: shelf),
      _refused(DkCode.dkj10, 'expired'),
    );
    await expectLater(
      _deliver(desk, one, picks: await _lot(desk, desk.baskets, 'BASKET-1', '1')),
      _refused(DkCode.dkj10, 'needs_piece'),
    );
    await expectLater(_deliver(desk, one, picks: basket, place: 'nowhere'), _refused(DkCode.dkj13));
    final day = facts.today!;
    await expectLater(
      _deliver(desk, one, picks: basket, day: DateTime(day.year, day.month, day.day + 1)),
      _refused(DkCode.dkj12, 'future'),
    );
    await expectLater(
      _deliver(desk, one, picks: basket, day: DateTime(day.year, day.month, day.day - 3)),
      _refused(DkCode.dkj12, 'before'),
    );
    expect(await desk.port.deliveries(demoFirstSpaceId, GoodsDeliverySource.order, desk.order), isEmpty);
    await _deliver(desk, one, picks: basket);
    await expectLater(_deliver(desk, one, picks: basket, request: 'r2'), _refused(DkCode.dkj10, 'gone'));
  });

  for (final width in const [390.0, 1280.0]) {
    testWidgets('at ${width.toInt()} px a person scans the baskets and the record shows their codes', (tester) async {
      final desk = await _open(tester, size: Size(width, 2400));
      desk.container.read(routerProvider).go('/money/orders/${desk.order}');
      await _frames(tester);
      await tester.ensureVisible(_key('goods-deliver'));
      await tester.tap(_key('goods-deliver'));
      await _frames(tester);
      await tester.enterText(_key('goods-deliver-${desk.apples}'), '0');
      await _frames(tester);
      for (final code in [_basketA, _basketB]) {
        await tester.enterText(_key('goods-deliver-scan'), code);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _frames(tester);
      }
      await tester.ensureVisible(_key('goods-deliver-submit'));
      await tester.tap(_key('goods-deliver-submit'));
      await _frames(tester);
      expect(_key('goods-deliver-submit'), findsNothing);
      expect(find.textContaining(_basketA), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
