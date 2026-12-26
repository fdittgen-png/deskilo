// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery sheet reads the customer's code of each unit: as many as units leave, in their order, each once; what is
// wrong is said before sending, and a refusal of the server stands at its line and keeps what was entered.
import 'dart:convert' show jsonEncode;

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
ExactQuantity _q(String text) => ExactQuantity.parse(text);

/// Asks for codes as [asked] says ([mugs] and [cups] by line), remembers what was sent and refuses once when told to.
class _Port implements GoodsDeliveryPort {
  _Port(this.asked, {this.tracked = const {}});

  final Map<String, String> asked;
  final Map<String, LineTracking> tracked;
  final sent = <Map<String, List<String>>>[];
  Map<String, Object?>? refuse;

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => DeliveryFacts(
    lines: tracked,
    unitCodes: {for (final e in asked.entries) e.key: UnitCodesAsked(codesPerUnit: _q(e.value), unit: 'piece')},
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
    if (refuse case final facts?) {
      refuse = null;
      throw PostgrestException(message: 'refused', code: DkCode.dkj10, details: jsonEncode(facts));
    }
    sent.add(extras.unitCodes);
    return const DeliveryMade(deliveryId: 'd-1', replayed: false);
  }

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Lets a sheet open, or an answer arrive and be shown.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the sheet over three mugs and two cups.
Future<void> _open(WidgetTester tester, _Port port, {Size size = const Size(1280, 1600), double text = 1}) async {
  final seams = [goodsLeaveFromApp, deliveryScannerFromStock, deliveryCodesFromStock];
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
                (lineId: 'cups', label: 'Cups', quantity: _q('2')),
              ],
              canDeliver: true,
            ),
          ),
        ),
      ),
    ),
    size: size,
    overrides: [
      for (final o in standardTestOverrides())
        if (!seams.any((s) => identical(s, o))) o,
      goodsLeaveFromProvider.overrideWith((ref) => 'MAIN'),
      goodsDeliveryPortProvider.overrideWithValue(port),
      deliveryScannerProvider.overrideWith(
        (ref) => (onGoods, {error}) => TextField(
          key: const ValueKey('scan'),
          onSubmitted: (code) => onGoods(ScannedGoods(kind: ScannedGoodsKind.piece, code: code, itemId: 'mug')),
        ),
      ),
      deliveryCodesReadableProvider.overrideWith((ref) => true),
    ],
  );
  await _frames(tester);
  await _tap(tester, 'goods-deliver');
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await _frames(tester);
}

/// Types [text] into the field [key], and presses Enter unless told not to.
Future<void> _type(WidgetTester tester, String key, String text, {bool enter = true}) async {
  await tester.ensureVisible(_key(key));
  await tester.enterText(_key(key), text);
  if (enter) await tester.testTextInput.receiveAction(TextInputAction.done);
  await _frames(tester);
}

/// Enters [codes] one after the other for [line].
Future<void> _codes(WidgetTester tester, String line, List<String> codes) async {
  for (final code in codes) {
    await _type(tester, 'goods-deliver-codes-$line', code);
  }
}

String _count(WidgetTester tester, String line) => tester.widget<Text>(_key('goods-deliver-codes-count-$line')).data!;

void main() {
  testWidgets('three units with two codes are not sent; with three they are, in their order', (tester) async {
    final port = _Port({'mugs': '1'});
    await _open(tester, port);
    expect(_key('goods-deliver-codes-cups'), findsNothing, reason: 'this line asks for none');
    await _codes(tester, 'mugs', ['C', 'A']);
    expect(_count(tester, 'mugs'), '2 of 3');
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent, isEmpty);
    expect(find.text(_en.goodsDeliverUnitCodesMissing(1)), findsOneWidget);
    // the last code is taken although Enter was not pressed after it
    await _type(tester, 'goods-deliver-codes-mugs', 'B', enter: false);
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent, [
      {'mugs': ['C', 'A', 'B']},
    ]);
  });

  testWidgets('a code twice is said at once, on one line and on two, and can be taken out', (tester) async {
    final port = _Port({'mugs': '1', 'cups': '1'});
    await _open(tester, port);
    await _codes(tester, 'mugs', ['A', 'B', 'A']);
    expect(find.text(_en.goodsDeliverUnitCodeTwice('A')), findsOneWidget);
    await _tap(tester, 'goods-deliver-code-drop-mugs-2');
    expect(find.text(_en.goodsDeliverUnitCodeTwice('A')), findsNothing);
    await _codes(tester, 'mugs', ['C']);
    await _codes(tester, 'cups', ['D', 'B']);
    expect(find.descendant(of: _key('goods-deliver-code-cups-1'), matching: find.text(_en.goodsDeliverUnitCodeTwice('B'))), findsOneWidget);
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent, isEmpty);
    // the cups stay for later: what was entered for them is no part of this delivery
    await _type(tester, 'goods-deliver-cups', '0', enter: false);
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent.single, {'mugs': ['A', 'B', 'C']});
  });

  testWidgets('a pasted list is several codes, and too many are said, not cut', (tester) async {
    final port = _Port({'mugs': '1'});
    await _open(tester, port);
    await _type(tester, 'goods-deliver-codes-mugs', 'A\nB\r\n\nC\nD', enter: false);
    expect(_count(tester, 'mugs'), '4 of 3 · ${_en.goodsDeliverUnitCodesTooMany(1)}');
    expect(_key('goods-deliver-code-mugs-3'), findsOneWidget);
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent, isEmpty);
    await _tap(tester, 'goods-deliver-code-drop-mugs-0');
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent.single, {'mugs': ['B', 'C', 'D']});
  });

  testWidgets('a box that counts its pieces needs one for each, and the number follows the quantity', (tester) async {
    final port = _Port({'mugs': '12', 'cups': '1'});
    await _open(tester, port);
    expect(_count(tester, 'mugs'), '0 of 36');
    expect(_count(tester, 'cups'), '0 of 2');
    await _codes(tester, 'mugs', ['A']);
    await _type(tester, 'goods-deliver-mugs', '0.5', enter: false);
    expect(_count(tester, 'mugs'), '1 of 6', reason: 'what was entered stays');
    await _type(tester, 'goods-deliver-cups', '0.5', enter: false);
    expect(_count(tester, 'cups'), _en.goodsDeliverUnitCodesPart);
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent, isEmpty);
    expect(find.text(_en.goodsDeliverUnitCodesPart), findsNWidgets(2), reason: 'also at the quantity');
  });

  testWidgets('a number that cannot be told here is left to the server', (tester) async {
    final port = _Port({'mugs': '0.333333'});
    await _open(tester, port);
    await _codes(tester, 'mugs', ['A']);
    expect(_count(tester, 'mugs'), _en.goodsUnitCodesCount(1));
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent.single, {'mugs': ['A']});
  });

  testWidgets('a line kept piece by piece shows both fields, each under its heading', (tester) async {
    final port = _Port({'mugs': '1'}, tracked: const {'mugs': LineTracking(itemId: 'mug', byPiece: true)});
    await _open(tester, port);
    expect(find.text(_en.goodsDeliverOwnGoodsHeading), findsOneWidget);
    expect(find.text(_en.goodsDeliverUnitCodesHeading), findsOneWidget);
    await _type(tester, 'scan', 'OUR-1');
    await _codes(tester, 'mugs', ['THEIR-1']);
    expect(_key('goods-deliver-drop-mugs-OUR-1'), findsOneWidget);
    expect(find.descendant(of: _key('goods-deliver-code-mugs-0'), matching: find.text('THEIR-1')), findsOneWidget);
  });

  for (final (reason, more, words, atCode) in [
    ('unit_codes_not_asked', const <String, Object?>{}, _en.goodsDeliverUnitCodesNotAsked, false),
    ('unit_codes_malformed', const <String, Object?>{}, _en.goodsDeliverUnitCodesUnread, false),
    ('unit_codes_not_whole', const {'needed': '2.5'}, _en.goodsDeliverUnitCodesPart, false),
    ('unit_codes_count', const {'named': '3', 'needed': '5'}, _en.goodsDeliverUnitCodesMissing(2), false),
    ('unit_code_empty', const <String, Object?>{}, _en.goodsDeliverUnitCodeEmpty('2'), true),
    ('unit_code_too_long', const <String, Object?>{}, _en.goodsDeliverUnitCodeLong('2', '96'), true),
    ('unit_code_twice', const {'code': 'B"\\'}, _en.goodsDeliverUnitCodeTwice('B"\\'), true),
  ]) {
    testWidgets('the server refuses with $reason: at its line, and what was entered stays', (tester) async {
      final port = _Port({'mugs': '1'})..refuse = {'line_id': 'mugs', 'pick': 2, 'reason': reason, ...more};
      await _open(tester, port);
      await _codes(tester, 'mugs', ['A', 'B"\\', 'C']);
      await _tap(tester, 'goods-deliver-submit');
      final place = _key(atCode ? 'goods-deliver-code-mugs-1' : 'goods-deliver-codes-mugs');
      expect(find.descendant(of: place, matching: find.text(words)), findsOneWidget);
      expect(find.text(_en.goodsDeliverPickAt('Mugs', words)), findsOneWidget);
      await _tap(tester, 'goods-deliver-submit');
      expect(port.sent.single, {'mugs': ['A', 'B"\\', 'C']});
    });
  }

  testWidgets('without a line that asks, the sheet is as before', (tester) async {
    final port = _Port(const {});
    await _open(tester, port);
    expect(find.text(_en.goodsDeliverUnitCodes), findsNothing);
    expect(find.text(_en.goodsDeliverOwnGoodsHeading), findsNothing);
    await _tap(tester, 'goods-deliver-submit');
    expect(port.sent, [isEmpty]);
  });

  for (final width in const [390.0, 768.0, 1280.0]) {
    testWidgets('at ${width.toInt()} px, larger text and a long code nothing overflows', (tester) async {
      await _open(tester, _Port({'mugs': '1'}), size: Size(width, 900), text: 1.3);
      await _codes(tester, 'mugs', ['L' * 96, 'L' * 96, 'x' * 120]);
      expect(tester.takeException(), isNull);
      expect(find.text(_en.goodsDeliverUnitCodeLong('3', '96')), findsOneWidget);
    });
  }
}
