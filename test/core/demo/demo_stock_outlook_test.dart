// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's Reorder page counts what its orders bring, as the server does: the beans of the reference business are low
// and an order that was sent covers them, the shop's own order does not cover its beans, and the draft made there
// stands among its purchase orders with the supplier's price. Goods promised to a customer raise the need.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_reorder.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/stock/domain/stock_reorder.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

const _beans = 'demo-item-beans';
ExactQuantity _q(String text) => ExactQuantity.parse(text);

void main() {
  late DemoFixture fixture;
  setUp(() => fixture = DemoFixture.build(now: DateTime(2026, 12, 16, 10)));

  DemoStockReorder reorderOf(DemoSpaceKey key, {String promised = '0', String unit = 'kg'}) {
    final config = DemoStockConfigCommands(key.id);
    return DemoStockReorder(
      key.id,
      DemoStockLedger(key.id, config),
      config,
      orders: fixture.stores.at(key).orders,
      promised: () async => [(itemId: _beans, unit: unit, left: _q(promised))],
    );
  }

  Future<StockLowRow> beansOf(DemoStockReorder reorder, DemoSpaceKey key) async =>
      (await reorder.low(key.id)).firstWhere((r) => r.itemId == _beans);

  test('the reference business: a sent order brings the beans, so they are on their way and not ordered again', () async {
    final reorder = reorderOf(DemoSpaceKey.home);
    final row = await beansOf(reorder, DemoSpaceKey.home);
    expect(row.outlook.onOrder > ExactQuantity.zero, isTrue);
    expect(row.proposed, ExactQuantity.zero);
    final list = await reorder.replenishment(DemoSpaceKey.home.id);
    expect(list.onItsWay.map((w) => w.pointId), [row.pointId]);
    expect(list.groups, isEmpty);
  });

  test('goods promised to a customer raise the need again; a line in an unknown unit is counted as unread', () async {
    final promised = await beansOf(reorderOf(DemoSpaceKey.home, promised: '20'), DemoSpaceKey.home);
    expect(promised.outlook.promised, _q('20'));
    expect(promised.proposed! > ExactQuantity.zero, isTrue);
    final unread = await beansOf(reorderOf(DemoSpaceKey.home, promised: '20', unit: 'pallet'), DemoSpaceKey.home);
    expect((unread.outlook.promised, unread.outlook.unread), (ExactQuantity.zero, 1));
  });

  test("the shop's draft stands among its orders at the article's price, once per request, and is shown as drafted", () async {
    const key = DemoSpaceKey.shop;
    final reorder = reorderOf(key);
    final orders = fixture.stores.at(key).orders;
    final before = orders.orders.length;
    final group = (await reorder.replenishment(key.id)).groups.single;
    Future<ReplenishmentDraft> make() =>
        reorder.createDraft(key.id, supplierId: group.supplierId, lines: group.lines, requestId: 'req-1');
    final draft = await make();
    expect(await make(), draft);
    expect(orders.orders, hasLength(before + 1));
    final saved = orders.orders.firstWhere((o) => o.id == draft.orderId);
    expect(saved.state, PurchaseOrderState.draft);
    expect(saved.expectedOn, isNotNull);
    expect(saved.lines.single.unitPriceCents, orders.currency == 'EUR' ? greaterThan(0) : 0);
    expect(draft.withoutPrice, orders.currency == 'EUR' ? 0 : 1);
    expect((await beansOf(reorder, key)).outlook.inDrafts, saved.lines.single.ordered);
  });
}
