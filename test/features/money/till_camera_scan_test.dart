// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4577 -- the till scans with the phone's camera through G11's reader, with a fake camera that emits codes: a code
// read rings the item up as a typed scan does, the same label in the next frame is one read, a repeat later adds one
// more, an unknown code is said under the camera, and a camera that cannot start is said in words.
import 'package:deskilo/app/routes/till_route.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/scan/goods_scan_widget.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart' show tillDrawerPortProvider;
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/stock/domain/stock_code_resolver.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// A clock the test moves on.
final class _Clock implements Clock {
  DateTime at = kTestNow;

  @override
  DateTime now() => at;
}

/// What the fake camera hands to the till: the callbacks it was built with.
class _Camera {
  ValueChanged<String>? onCode;
  bool failToStart = false;

  GoodsScanWidgetBuilder get builder => ({required onCode, required front, onError}) {
    this.onCode = onCode;
    if (failToStart) WidgetsBinding.instance.addPostFrameCallback((_) => onError?.call(Exception('permission denied')));
    return const SizedBox(key: ValueKey('fake-camera'));
  };
}

/// The codes of the Demo shop: a barcode names the item that carries it.
class _Codes implements StockCodeResolver {
  @override
  Future<StockCodeResolution> resolve(String workspaceId, String code) async => code == '3256540000032'
      ? StockCodeResolution(kind: ScannedKind.item, code: code, item: const ScannedItem(id: 'demo-item-milk', name: 'Oat milk', unit: 'l'))
      : StockCodeResolution.unknown(code);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<(_Camera, _Clock)> _open(WidgetTester tester, Size size, {bool failToStart = false}) async {
  final config = DemoStockConfigCommands('ws-1');
  final ledger = DemoStockLedger('ws-1', config);
  final camera = _Camera()..failToStart = failToStart;
  final clock = _Clock();
  await pumpApp(
    tester,
    const TillRoute(),
    size: size,
    overrides: [
      ...standardTestOverrides(clock: clock),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(ledger)),
      tillPortProvider.overrideWithValue(DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)),
      tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
      stockCodeResolverProvider.overrideWithValue(_Codes()),
      stockScanningProvider.overrideWithValue(true),
      goodsScanWidgetBuilderProvider.overrideWithValue(camera.builder),
    ],
  );
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('till-camera')));
  await _settle(tester);
  return (camera, clock);
}

void main() {
  for (final size in const [Size(390, 844), Size(1024, 768)]) {
    group('the till\'s camera at ${size.width.toInt()}', () {
      testWidgets('a code read rings the item up, the same label again is one read, a repeat adds one, an unknown code is said', (tester) async {
        final (camera, clock) = await _open(tester, size);
        expect(find.byKey(const ValueKey('till-camera-dialog')), findsOneWidget);
        camera.onCode!('3256540000032');
        await _settle(tester);
        camera.onCode!('3256540000032');
        await _settle(tester);
        expect(find.text(_en.stockCameraCount(1)), findsOneWidget, reason: 'the same label in the next frame is not a second read');
        expect(find.byKey(const ValueKey('till-line-demo-item-milk')), findsOneWidget);

        clock.at = clock.at.add(const Duration(minutes: 1));
        camera.onCode!('3256540000032');
        await _settle(tester);
        expect(find.text(_en.stockCameraCount(2)), findsOneWidget);
        expect(find.textContaining('2 l'), findsOneWidget);

        camera.onCode!('0000000000000');
        await _settle(tester);
        expect(tester.widget<Text>(find.byKey(const ValueKey('till-camera-problem'))).data, _en.tillScanUnknown('0000000000000'));

        await tester.tap(find.byKey(const ValueKey('till-camera-close')));
        await _settle(tester);
        expect(find.byKey(const ValueKey('till-camera-dialog')), findsNothing);
        expect(find.byKey(const ValueKey('till-line-demo-item-milk')), findsOneWidget);
      });

      testWidgets('a camera that cannot start is said in words', (tester) async {
        await _open(tester, size, failToStart: true);
        expect(find.text(_en.stockCameraDenied), findsOneWidget);
      });
    });
  }
}
