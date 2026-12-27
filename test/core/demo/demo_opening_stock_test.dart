// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo books the opening stock as the server does (pgTAP 1380): with a cost, with an unknown cost, the same request
// once, and its refusals.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_ids.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo/features/stock/domain/stock_trace.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  const ws = demoFirstSpaceId;
  late ProviderContainer container;
  StockOperations operations() => container.read(stockOperationsProvider);
  Future<StockValuation> value() => container.read(stockTraceReaderProvider).valuation(ws);
  Future<StockCommandResult> open(StockOpeningLine line, String request) =>
      operations().openStock(ws, [line], request, openingPlaceId: DemoStockPlace.opening);

  Future<void> start(DemoPersona persona) async {
    container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()..becomePersona(persona)))
      ..listen(currentWorkspaceProvider, (_, _) {})
      ..listen(myPermissionsProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    await pumpEventQueue();
  }

  test('goods with a cost are worth it, once, and are no longer offered', () async {
    await start(DemoPersona.owner);
    final item = (await operations().neverMoved(ws)).first.itemId;
    final before = (await value()).knownTotalMinor;
    final line = StockOpeningLine(itemId: item, quantity: '14', toLocationId: DemoStockPlace.main, totalCostMinor: 168000);
    await open(line, 'req-1');
    await open(line, 'req-1');
    expect((await value()).knownTotalMinor - before, 168000);
    expect((await operations().neverMoved(ws)).map((n) => n.itemId), isNot(contains(item)));
  });

  test('an item made of others has no stock of its own and is not offered', () async {
    await start(DemoPersona.owner);
    expect((await operations().neverMoved(ws)).map((n) => n.itemId), isNot(contains(DemoStockLedger.coffeeSetId)));
  });

  test('goods of unknown cost count, and are not valued at 0', () async {
    await start(DemoPersona.owner);
    final item = (await operations().neverMoved(ws)).first.itemId;
    final before = await value();
    await open(StockOpeningLine(itemId: item, quantity: '3', toLocationId: DemoStockPlace.main), 'req-1');
    final after = await value();
    expect(after.knownTotalMinor, before.knownTotalMinor);
    expect(after.lines.map((l) => l.itemId), isNot(contains(item)));
    expect(after.uncosted.singleWhere((u) => u.itemId == item).quantity.text, '3');
  });

  test('a place that holds no goods and a cost below zero are refused, and nothing moves', () async {
    await start(DemoPersona.owner);
    final item = (await operations().neverMoved(ws)).first.itemId;
    await expectLater(
      open(StockOpeningLine(itemId: item, quantity: '1', toLocationId: DemoStockPlace.loss), 'req-1'),
      throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.locationForeign)),
    );
    await expectLater(
      open(StockOpeningLine(itemId: item, quantity: '1', toLocationId: DemoStockPlace.main, totalCostMinor: -1), 'req-2'),
      throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.costInvalid)),
    );
    expect((await operations().neverMoved(ws)).map((n) => n.itemId), contains(item));
  });

  test('a member who may not approve adjustments makes no opening', () async {
    await start(DemoPersona.member);
    await expectLater(
      open(const StockOpeningLine(itemId: 'demo-item-mugs', quantity: '1', toLocationId: DemoStockPlace.main), 'req-1'),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01)),
    );
  });
}
