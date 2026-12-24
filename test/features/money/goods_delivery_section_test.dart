// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 C2 -- "To deliver" on a document: each goods line says what is left; Deliver opens a sheet with a quantity per
// line still to deliver; a quantity above what is left is said under its field and nothing is sent; a delivery within
// it is sent once and the section reads again; a line delivered in full says so; the server's refusal is worded. At 390
// and 1440.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/settings/settings.dart' show SettingsSet;
import 'package:deskilo/features/money/domain/customer_address.dart' show CustomerAddressDraft;
import 'package:deskilo/features/money/domain/document_handover.dart' show HandoverAddress;
import 'package:deskilo/features/money/domain/goods_delivery_refusal.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_section.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/workspace/domain/setting_place.dart';
import 'package:deskilo/features/workspace/providers/setting_places_provider.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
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
    ...standardTestOverrides(),
    goodsDeliveryPortProvider.overrideWithValue(port),
    goodsLeaveFromProvider.overrideWith((ref, _) => place),
  ],
);

/// Lets a sheet open, or an answer arrive and be shown.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The place the goods leave from when the business sells from [setting] and has [places].
Future<String?> _leaveFrom(String setting, List<SettingPlace> places) async {
  final container = ProviderContainer(
    overrides: [
      settingPlacesProvider.overrideWith((ref, _) async => places),
      currentSettingsProvider.overrideWith((ref) async => SettingsSet(const {}, {settingKeyInvoiceSalePlace: setting})),
    ],
  );
  addTearDown(container.dispose);
  container.listen(goodsLeaveFromProvider('ws-1'), (_, _) {});
  await container.read(settingPlacesProvider('ws-1').future);
  await container.read(currentSettingsProvider.future);
  return container.read(goodsLeaveFromProvider('ws-1'));
}

void main() {
  test('goods leave from the one place the business sells from; which of two is not guessed', () async {
    const shop = SettingPlace(id: 'p-1', code: 'MAIN', path: 'Site B › Shop');
    const other = SettingPlace(id: 'p-2', code: 'MAIN', path: 'Site A › Store');
    expect(await _leaveFrom('MAIN', const [shop]), 'Site B › Shop');
    expect(await _leaveFrom('', const [shop]), 'Site B › Shop', reason: 'without a word it is MAIN, as the server reads it');
    expect(await _leaveFrom('MAIN', const [shop, other]), isNull);
    expect(await _leaveFrom('BACK', const [shop, other]), isNull);
  });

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
