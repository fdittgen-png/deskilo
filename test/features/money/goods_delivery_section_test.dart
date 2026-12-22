// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 C2 -- "To deliver" on a document: each goods line says what is left; Deliver opens a sheet with a quantity per
// line still to deliver; a quantity above what is left is said under its field and nothing is sent; a delivery within
// it is sent once and the section reads again; a line delivered in full says so; the server's refusal is worded. At 390
// and 1440.
import 'package:deskilo/features/money/domain/goods_delivery_refusal.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_section.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;
import 'package:flutter/material.dart';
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
  }) async {
    if (refuse != null) {
      throw PostgrestException(message: 'refused', code: refuse);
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
      ),
    ),
  ),
  size: size,
  overrides: [
    ...standardTestOverrides(),
    goodsDeliveryPortProvider.overrideWithValue(port),
  ],
);

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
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
