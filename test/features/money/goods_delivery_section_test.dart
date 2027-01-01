// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 C2 -- "To deliver" on a document: each goods line says what is left; Deliver opens a sheet with a quantity per
// line still to deliver; a quantity above what is left is said under its field and nothing is sent; a delivery within
// it is sent once and the section reads again; a line delivered in full says so; the server's refusal is worded. At 390
// and 1440.
import 'package:deskilo/app/feature_sheets_wiring.dart' show goodsBackFromStock;
import 'package:deskilo/app/goods_leave_from.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/domain/customer_address.dart' show CustomerAddressDraft;
import 'package:deskilo/features/money/domain/document_handover.dart' show HandoverAddress;
import 'package:deskilo/features/money/domain/goods_delivery_refusal.dart';
import 'package:deskilo/features/money/presentation/goods_back_seam.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_section.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
ExactQuantity q(String t) => ExactQuantity.parse(t);

class _FakePort implements GoodsDeliveryPort {
  final made = <GoodsDelivery>[];
  final sent = <(Map<String, String>, String)>[];
  String? refuse;

  /// What was credited before it left, by line (#5910).
  Map<String, ExactQuantity> credited = const {};

  /// How many deliveries are made before the server stops the next one; null for all.
  int? stopsAfter;

  @override
  Future<List<GoodsDelivery>> deliveries(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId,
  ) async => [...made];

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) async {
    if (refuse != null) {
      throw PostgrestException(message: 'refused', code: refuse);
    }
    if (stopsAfter != null && made.length >= stopsAfter!) {
      throw const PostgrestException(message: 'stopped', code: PgCode.queryCanceled);
    }
    sent.add(({for (final e in lines.entries) e.key: e.value.text}, requestId));
    made.add(
      GoodsDelivery(
        id: 'd${made.length + 1}',
        deliveredAt: DateTime(2026, 12, 3),
        lines: lines,
      ),
    );
    return DeliveryMade(deliveryId: 'd${made.length}', replayed: false);
  }

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => DeliveryFacts(credited: credited);

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

final _lines = [
  (lineId: 'l1', label: 'Beans 1 kg', quantity: q('5')),
  (lineId: 'l2', label: 'Cups', quantity: q('2')),
];

Future<void> _pump(
  WidgetTester tester,
  _FakePort port,
  Size size, {
  bool canDeliver = true,
  Map<String, HandoverAddress> destinations = const {},
  String? place,
  GoodsBackSeam? back,
}) => pumpApp(
  tester,
  Scaffold(
    body: SingleChildScrollView(
      child: GoodsDeliverySection(
        workspaceId: 'ws-1',
        source: GoodsDeliverySource.invoice,
        sourceId: 'inv-1',
        lines: _lines,
        canDeliver: canDeliver,
        destinations: destinations,
      ),
    ),
  ),
  size: size,
  overrides: [
    // the test says the place itself
    for (final o in standardTestOverrides())
      if (!identical(o, goodsLeaveFromApp) && !identical(o, goodsBackFromStock)) o,
    goodsDeliveryPortProvider.overrideWithValue(port),
    goodsLeaveFromProvider.overrideWithValue(place),
    goodsBackSeamProvider.overrideWithValue(back),
  ],
);

/// Lets a sheet open, or an answer arrive and be shown.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets the reads answer and the page follow.
Future<void> _settled(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The stock's side in a test: says whether it is offered, and what comes back is open again.
class _FakeBack implements GoodsBackSeam {
  _FakeBack(this.port, {this.on = true});
  final _FakePort port;
  final bool on;
  final asked = <List<String>>[];

  @override
  bool offered(WidgetRef ref) => on;

  @override
  Future<bool> takeBack(BuildContext context, WidgetRef ref, {required String workspaceId, required List<String> movementIds}) async {
    asked.add(movementIds);
    port.made[0] = GoodsDelivery(id: 'd1', deliveredAt: DateTime(2026, 12, 3), lines: port.made[0].lines, movements: const ['mv-1'], again: {'l1': q('3')});
    return true;
  }
}

void main() {
  for (final on in [true, false]) {
    testWidgets('refused goods taken back to be sent again are open on the order again (offered: $on)', (tester) async {
      final port = _FakePort()
        ..made.add(GoodsDelivery(id: 'd1', deliveredAt: DateTime(2026, 12, 3), lines: {'l1': q('5'), 'l2': q('2')}, movements: const ['mv-1']));
      final back = _FakeBack(port, on: on);
      await _pump(tester, port, const Size(390, 844), back: back);
      await _settled(tester);
      expect(find.byKey(const ValueKey('goods-deliver')), findsNothing, reason: 'all of it was delivered');
      final way = find.byKey(const ValueKey('goods-delivery-back-d1'));
      expect(way, on ? findsOneWidget : findsNothing);
      if (!on) return;
      await tester.tap(way);
      await _settled(tester);
      expect(back.asked, [['mv-1']]);
      expect(find.text('${_en.goodsLineLeft('3', '5')}\n${_en.goodsLineAgain('3')}'), findsOneWidget, reason: 'each on a line of its own');
      expect(find.byKey(const ValueKey('goods-deliver')), findsOneWidget, reason: 'the 3 can be delivered');
    });
  }

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
      for (final (place, said) in const [('Site B › Shop', 'Today · from Site B › Shop'), (null, 'Today')]) {
        testWidgets('the sheet starts with the day and the place the goods leave from: $place', (tester) async {
          await _pump(tester, _FakePort(), size, place: place);
          await _frames(tester);
          await tester.tap(find.byKey(const ValueKey('goods-deliver')));
          await _frames(tester);
          expect(tester.widget<Text>(find.byKey(const ValueKey('goods-deliver-when-where'))).data, said);
        });
      }

      testWidgets('what was credited before it left is said, and is no more to deliver', (tester) async {
        final port = _FakePort()..credited = {'l1': q('3'), 'l2': q('2')};
        await _pump(tester, port, size);
        await _frames(tester);
        expect(find.textContaining(_en.goodsLineCredited('3')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('goods-deliver')));
        await _frames(tester);
        await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
        await _frames(tester);
        expect(port.sent.single.$1, {'l1': '2'}, reason: 'the cups were credited whole, two of the beans are left');
      });

      testWidgets('with nothing left the section is called Delivered', (tester) async {
        final port = _FakePort();
        await _pump(tester, port, size);
        await _frames(tester);
        expect(find.text(_en.goodsToDeliverTitle), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('goods-deliver')));
        await _frames(tester);
        await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
        await _frames(tester);
        expect(find.text('Delivered'), findsOneWidget);
        expect(find.text(_en.goodsToDeliverTitle), findsNothing);
      });

      testWidgets('to two addresses, the second delivery stopped: never that nothing was saved', (tester) async {
        final port = _FakePort()..stopsAfter = 1;
        await _pump(tester, port, size, destinations: const {
          'l1': HandoverAddress(addressId: 'a-1', draft: CustomerAddressDraft(street: 'Harbour 1', city: 'Porto')),
          'l2': HandoverAddress(addressId: 'a-2', draft: CustomerAddressDraft(street: 'Mill 2', city: 'Porto')),
        });
        await _frames(tester);
        await tester.tap(find.byKey(const ValueKey('goods-deliver')));
        await _frames(tester);
        await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
        await _frames(tester);
        expect(port.sent, hasLength(1));
        expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
        expect(find.text(_en.failureServerTooSlow), findsNothing);
      });

      testWidgets('each field starts with what is left, selected; a line cleared stays', (tester) async {
        final port = _FakePort();
        await _pump(tester, port, size);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('goods-deliver')));
        await tester.pumpAndSettle();
        TextEditingController field(String id) => tester
            .widget<EditableText>(
              find.descendant(of: find.byKey(ValueKey('goods-deliver-$id')), matching: find.byType(EditableText)),
            )
            .controller;
        expect((field('l1').text, field('l2').text), ('5', '2'));

        await tester.tap(find.byKey(const ValueKey('goods-deliver-l1')));
        await tester.pump();
        expect(field('l1').selection, const TextSelection(baseOffset: 0, extentOffset: 1), reason: 'typing replaces it');

        await tester.enterText(
          find.descendant(of: find.byKey(const ValueKey('goods-deliver-l2')), matching: find.byType(EditableText)),
          '',
        );
        await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
        await tester.pumpAndSettle();
        expect(port.sent.single.$1, {'l1': '5'});
      });

      testWidgets(
        'what is left, a quantity above it refused under its field, a delivery within it sent once',
        (tester) async {
          final port = _FakePort();
          await _pump(tester, port, size);
          await tester.pumpAndSettle();
          expect(find.text(_en.goodsLineLeft('5', '5')), findsOneWidget);
          expect(find.text(_en.goodsLineLeft('2', '2')), findsOneWidget);

          await tester.tap(find.byKey(const ValueKey('goods-deliver')));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.descendant(
              of: find.byKey(const ValueKey('goods-deliver-l1')),
              matching: find.byType(EditableText),
            ),
            '6',
          );
          await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
          await tester.pumpAndSettle();
          expect(find.text(_en.goodsDeliverMoreThanLeft('5')), findsOneWidget);
          expect(port.sent, isEmpty);

          await tester.enterText(
            find.descendant(
              of: find.byKey(const ValueKey('goods-deliver-l1')),
              matching: find.byType(EditableText),
            ),
            '2',
          );
          await tester.enterText(
            find.descendant(
              of: find.byKey(const ValueKey('goods-deliver-l2')),
              matching: find.byType(EditableText),
            ),
            '2',
          );
          await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
          await tester.pumpAndSettle();
          expect(port.sent.single.$1, {'l1': '2', 'l2': '2'});
          expect(find.text(_en.goodsLineLeft('3', '5')), findsOneWidget);
          expect(find.text(_en.goodsLineDone), findsOneWidget);
          expect(
            find.byKey(const ValueKey('goods-delivery-d1')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'nothing typed is said above the buttons; a refusal of the server is worded',
        (tester) async {
          final port = _FakePort()
            ..refuse = GoodsDeliveryRefusal.moreThanLeft.code;
          await _pump(tester, port, size);
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('goods-deliver')));
          await tester.pumpAndSettle();
          for (final id in ['l1', 'l2']) {
            await tester.enterText(
              find.descendant(of: find.byKey(ValueKey('goods-deliver-$id')), matching: find.byType(EditableText)),
              '',
            );
          }
          await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
          await tester.pumpAndSettle();
          expect(find.text(_en.goodsDeliverNothing), findsOneWidget);
          await tester.enterText(
            find.descendant(
              of: find.byKey(const ValueKey('goods-deliver-l1')),
              matching: find.byType(EditableText),
            ),
            '1',
          );
          await tester.tap(find.byKey(const ValueKey('goods-deliver-submit')));
          await tester.pumpAndSettle();
          expect(
            find.text(_en.goodsDeliveryRefusalMoreThanLeft),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'without the right to deliver, the lines are read and nothing is offered',
        (tester) async {
          await _pump(tester, _FakePort(), size, canDeliver: false);
          await tester.pumpAndSettle();
          expect(find.text(_en.goodsLineLeft('5', '5')), findsOneWidget);
          expect(find.byKey(const ValueKey('goods-deliver')), findsNothing);
        },
      );
    });
  }
}
