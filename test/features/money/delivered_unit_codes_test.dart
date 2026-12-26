// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The record of a delivery says how many of the customer's codes left on a line, opens them, copies them together and prints
// a label for each; a delivery without any looks as before. The labels bear the item's name and the code, never a price.
import 'package:deskilo/features/money/presentation/delivered_unit_codes.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_section.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/stock/domain/item_labels.dart';
import 'package:deskilo/features/stock/domain/label_formats.dart';
import 'package:deskilo/features/stock/presentation/unit_labels_sheet.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// One delivery of two mugs and one cup, with [codes] on the mugs; a mug is still to deliver and asks for a code.
class _Port implements GoodsDeliveryPort {
  _Port(this.codes);

  final List<String> codes;

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => DeliveryFacts(
    unitCodes: {'mugs': UnitCodesAsked(codesPerUnit: _q('1'))},
    deliveredUnitCodes: {
      if (codes.isNotEmpty) 'mugs': [DeliveredUnitCodes(deliveryId: 'd-1', codes: codes)],
    },
  );

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async => [
    GoodsDelivery(id: 'd-1', deliveredAt: DateTime(2026, 12, 20), lines: {'mugs': _q('2'), 'cups': _q('1')}),
  ];

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) async => const DeliveryMade(deliveryId: 'd-2', replayed: false);

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await _frames(tester);
}

Future<void> _open(WidgetTester tester, List<String> codes, {Size size = const Size(1280, 1600), double text = 1}) async {
  SharedPreferences.setMockInitialValues(const {});
  await pumpApp(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: GoodsDeliverySection(
              workspaceId: 'ws-1',
              source: GoodsDeliverySource.order,
              sourceId: 'o-1',
              lines: [
                (lineId: 'mugs', label: 'Mugs', quantity: _q('3')),
                (lineId: 'cups', label: 'Cups', quantity: _q('1')),
              ],
              canDeliver: true,
            ),
          ),
        ),
      ),
    ),
    size: size,
    overrides: [...standardTestOverrides(), goodsDeliveryPortProvider.overrideWithValue(_Port(codes))],
  );
  await _frames(tester);
}

void main() {
  testWidgets('a delivered line with codes says how many, opens them and copies them together', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester, ['LUMI-2', 'LUMI-1']);
    expect(find.text('Mugs · 2 codes'), findsOneWidget);
    expect(_key('goods-delivery-codes-d-1-cups'), findsNothing);
    await _tap(tester, 'goods-delivery-codes-d-1-mugs');
    expect(find.byType(UnitCodesDialog), findsOneWidget);
    await _tap(tester, 'unit-codes-copy');
    expect(copied, 'LUMI-2\nLUMI-1');
  });

  testWidgets('a delivery without codes looks as before', (tester) async {
    await _open(tester, const []);
    expect(_key('goods-delivery-d-1'), findsOneWidget);
    expect(find.textContaining(' code'), findsNothing);
  });

  for (final width in const [390.0, 768.0, 1280.0]) {
    testWidgets('at ${width.toInt()} px the labels show name and barcode, and a code no barcode holds as text', (tester) async {
      final long = 'L' * 96;
      await _open(tester, ['LUMI-1', 'Tasse-Ä', long], size: Size(width, 1000), text: 1.3);
      await _tap(tester, 'goods-delivery-codes-d-1-mugs');
      await _tap(tester, 'unit-codes-print');
      expect(find.byType(UnitLabelsDialog), findsOneWidget);
      expect(find.text(_en.unitLabelsAsText(2, 'Tasse-Ä, $long')), findsOneWidget, reason: 'said before printing');
      await _tap(tester, 'unit-labels-preview');
      final preview = _key('label-preview-sheet');
      expect(find.descendant(of: preview, matching: find.text('Mugs')), findsNWidgets(3));
      expect(_key('label-bars-LUMI-1'), findsOneWidget);
      expect(_key('label-bars-Tasse-Ä'), findsNothing);
      expect(find.descendant(of: preview, matching: find.text('Tasse-Ä')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('after the delivery is made its labels can be printed from the notice', (tester) async {
    await _open(tester, const []);
    await _tap(tester, 'goods-deliver');
    await tester.enterText(_key('goods-deliver-codes-mugs'), 'NEW-1');
    await _tap(tester, 'goods-deliver-submit');
    await tester.tap(find.text(_en.printLabelsAction));
    await _frames(tester);
    await _tap(tester, 'unit-labels-preview');
    expect(_key('label-bars-NEW-1'), findsOneWidget);
  });

  test('what a barcode holds follows the characters and the size of the label', () {
    final [big, small, roll, _] = labelFormats;
    expect(holdsCode128(big, 'A' * 33), isTrue);
    expect(holdsCode128(big, 'A' * 34), isFalse);
    expect(holdsCode128(small, 'A' * 30), isFalse);
    expect(holdsCode128(roll, 'A' * 14), isTrue);
    expect(holdsCode128(roll, 'A' * 15), isFalse, reason: 'the printer would print no bars at all');
    expect(holdsCode128(big, 'é'), isFalse);
    final label = PrintedLabel.ofUnit(big, name: 'Mug', code: 'LUMI-1');
    expect((label.name, label.price, label.unitPrice, label.text, label.barcode?.data), ('Mug', '', '', '', 'LUMI-1'));
    expect(PrintedLabel.ofUnit(big, name: 'Mug', code: 'é').text, 'é');
  });
}
