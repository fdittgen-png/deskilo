// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods to be counted above the stock counts: article, how much, place, receipt and reason, and the count opened on that
// article and place with its lot. Nothing to count shows nothing; a list that cannot be read says so.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart' show tillDrawerPortProvider;
import 'package:deskilo/features/stock/domain/goods_to_count.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/stock/presentation/goods_to_count_panel.dart';
import 'package:deskilo/features/stock/presentation/stock_counts_screen.dart';
import 'package:deskilo/features/stock/providers/goods_to_count_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The Demo's counts and, until one is recorded, one row of goods to be counted; [fails] refuses the reading.
class _World extends DemoStockReversals implements GoodsToCountPort {
  _World(this.ledger, this.goods, {this.fails = false}) : super(ledger);

  final DemoStockLedger ledger;
  final List<GoodsToCount> goods;
  final bool fails;
  StockCountDraft? last;

  @override
  Future<void> recordCount(String workspaceId, StockCountDraft draft) {
    last = draft;
    return super.recordCount(workspaceId, draft);
  }

  @override
  Future<List<GoodsToCount>> goodsToCount(String workspaceId) async => fails ? throw StateError('no connection') : (last == null ? goods : const []);
}

final _beans = GoodsToCount(
  id: 'g', itemId: 'demo-item-beans', itemName: 'Coffee beans', quantity: '0.35', unit: 'kg', reason: GoodsToCountReason.notEnough,
  number: 'R-00042', soldAt: DateTime.utc(2026, 12, 30, 10), lotId: 'lot-7', lotCode: 'L-7', locationId: 'demo-place-main', locationName: 'Main store',
);
const _noPlace = GoodsToCount(
  id: 'n', itemId: 'demo-item-milk', itemName: 'Oat milk', quantity: '1', unit: 'l', reason: GoodsToCountReason.noPlace, number: 'R-00043');

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The page of stock counts for somebody holding [held].
Future<_World> _open(WidgetTester tester, Size size, List<GoodsToCount> goods, {bool fails = false, Set<WorkspacePermission>? held}) async {
  final config = DemoStockConfigCommands('ws-1');
  final w = _World(DemoStockLedger('ws-1', config), goods, fails: fails);
  await pumpApp(tester, const StockCountsScreen(), size: size, overrides: [
    ...standardTestOverrides(),
    stockQueriesProvider.overrideWithValue(DemoStockQueries(w.ledger)),
    stockConfigCommandsProvider.overrideWithValue(config),
    stockReversalsProvider.overrideWithValue(w),
    goodsToCountPortProvider.overrideWithValue(w),
    myPermissionsProvider.overrideWithValue(held ?? const {WorkspacePermission.viewStock, WorkspacePermission.manageStock}),
    enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement, WorkspaceFeature.stockCounts}),
    tillDrawerPortProvider.overrideWithValue(DemoTillDrawer()),
  ]);
  await _settle(tester);
  return w;
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('goods to be counted are named with their receipt and counted there', (tester) async {
        final w = await _open(tester, size, [_beans]);
        expect(find.text(_en.goodsToCountTitle), findsOneWidget);
        expect(find.text('Coffee beans · L-7'), findsOneWidget);
        expect(find.text(_en.goodsToCountOut('0.35 kg', 'Main store')), findsOneWidget);
        expect(find.textContaining('R-00042'), findsOneWidget);
        expect(find.text(_en.goodsToCountNotEnough), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('goods-to-count-open-g')));
        await _settle(tester);
        await tester.enterText(find.byKey(const ValueKey('stock-count-observed')), '3');
        await tester.tap(find.byKey(const ValueKey('stock-count-submit')));
        await _settle(tester);
        expect((w.last?.itemId, w.last?.locationId, w.last?.lotId, w.last?.observed), ('demo-item-beans', 'demo-place-main', 'lot-7', '3'));
        expect(find.text(_en.goodsToCountTitle), findsNothing, reason: 'the list is read again after the count');
        expect(tester.takeException(), isNull);
      });

      testWidgets('without a place there is no count to open', (tester) async {
        await _open(tester, size, [_noPlace]);
        expect(find.text(_en.goodsToCountNoPlaceSet), findsOneWidget);
        expect(find.byKey(const ValueKey('goods-to-count-open-n')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('who only looks sees the list and has no count to open', (tester) async {
        await _open(tester, size, [_beans], held: const {WorkspacePermission.viewStock});
        expect(find.text(_en.goodsToCountTitle), findsOneWidget);
        expect(find.byKey(const ValueKey('goods-to-count-open-g')), findsNothing);
      });

      testWidgets('nothing to count shows nothing', (tester) async {
        await _open(tester, size, const []);
        expect(find.text(_en.goodsToCountTitle), findsNothing);
        expect(find.byKey(const ValueKey('goods-to-count-unread')), findsNothing);
      });

      testWidgets('a list that cannot be read says so', (tester) async {
        await _open(tester, size, const [], fails: true);
        expect(find.text(_en.goodsToCountUnread), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  test('every reason has its sentence; one of a later server is a refusal, never nothing', () {
    expect({for (final r in GoodsToCountReason.values) goodsToCountReasonText(_en, r)}, hasLength(GoodsToCountReason.values.length));
    expect(GoodsToCountReason.of('swallowed'), GoodsToCountReason.refused);
  });
}
