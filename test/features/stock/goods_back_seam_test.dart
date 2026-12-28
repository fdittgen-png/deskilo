// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods of a delivery are taken back from the page of its order with the stock's own form: only what is still with the
// customer is offered, one item is chosen when there are several, and nobody is offered it without the right or the function.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/stock/presentation/goods_back_seam_impl.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _sale = 'demo-stock-movement-9';
const _receipt = 'demo-stock-movement-3';

/// Lets the reads answer and what they open follow.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late DemoStockLedger ledger;
  late DemoStockReversals reversals;
  setUp(() {
    ledger = DemoStockLedger('ws-1', DemoStockConfigCommands('ws-1'));
    reversals = DemoStockReversals(ledger);
  });

  /// A page with one button that takes the goods of [movements] back, where [held] and [on] allow it.
  Future<void> pump(WidgetTester tester, List<String> movements, {Set<WorkspacePermission> held = const {WorkspacePermission.manageStock}, bool on = true}) => pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) => const StockGoodsBackSeam().offered(ref)
            ? TextButton(
                key: const ValueKey('take'),
                onPressed: () => const StockGoodsBackSeam().takeBack(context, ref, workspaceId: 'ws-1', movementIds: movements),
                child: const Text('take'),
              )
            : const Text('not offered'),
      ),
    ),
    size: const Size(390, 844),
    overrides: [
      ...standardTestOverrides(),
      stockQueriesProvider.overrideWithValue(DemoStockQueries(ledger)),
      stockConfigCommandsProvider.overrideWithValue(DemoStockConfigCommands('ws-1')),
      stockReversalsProvider.overrideWithValue(reversals),
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement, if (on) WorkspaceFeature.stockReturns}),
    ],
  );

  testWidgets('one item still with the customer opens its form at once', (tester) async {
    await pump(tester, const [_receipt, _sale]);
    await tester.tap(find.byKey(const ValueKey('take')));
    await _settle(tester);
    expect(find.byType(GoodsBackChoice), findsNothing);
    expect(find.text(_en.stockReversalCustomerTitle), findsOneWidget);
  });

  testWidgets('when all of it is back that is said, and no form opens', (tester) async {
    await reversals.makeReturn('ws-1', 'r', StockReturnKind.customer, const [
      (lineId: 'l', sourceMovementId: _sale, quantity: '2', locationId: 'demo-place-shelf', note: '', again: null),
    ], 'q');
    await pump(tester, const [_sale]);
    await tester.tap(find.byKey(const ValueKey('take')));
    await _settle(tester);
    expect(find.text(_en.goodsBackNothing), findsOneWidget);
  });

  testWidgets('several items: one is chosen first', (tester) async {
    final rows = ledger.movements.take(2).toList();
    String? chosen;
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => chosen = await showDialog<String>(context: context, builder: (_) => GoodsBackChoice(rows: rows)),
            child: const Text('ask'),
          ),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.tap(find.text('ask'));
    await _settle(tester);
    expect(find.text(_en.goodsBackWhich), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('goods-back-item-${rows.last.id}')));
    await _settle(tester);
    expect(chosen, rows.last.id);
  });

  testWidgets('it is not offered without the right to work with the stock, nor with returns off', (tester) async {
    await pump(tester, const [_sale], held: const {WorkspacePermission.viewStock});
    expect(find.text('not offered'), findsOneWidget);
    await pump(tester, const [_sale], on: false);
    await _settle(tester);
    expect(find.text('not offered'), findsOneWidget);
  });
}
