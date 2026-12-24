// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's reorder proposals as the server's: an article that is not used any more is not ordered from.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_reorder.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a stopped article is not proposed and not ordered from, and is proposed again once it is used again', () async {
    final config = DemoStockConfigCommands('ws-1');
    final reorder = DemoStockReorder('ws-1', DemoStockLedger('ws-1', config), config);
    final before = (await reorder.replenishment('ws-1')).groups.single;
    expect(before.lines.single.itemId, 'demo-item-beans');

    /// Stops the beans' article, or uses it again.
    Future<void> use({required bool active}) async {
      final beans = (await config.mappings('ws-1')).singleWhere((m) => m.itemId == 'demo-item-beans');
      await config.saveMapping(
        'ws-1',
        mapping: SupplierMappingDraft.use(active: active),
        requestId: 'use-$active',
        mappingId: beans.id,
        expectedRevision: beans.revision,
      );
    }

    await use(active: false);
    final stopped = await reorder.replenishment('ws-1');
    expect(stopped.groups, isEmpty);
    expect(stopped.noSupplier.map((g) => g.itemId), contains('demo-item-beans'));
    await expectLater(
      reorder.createDraft('ws-1', supplierId: before.supplierId, lines: before.lines, requestId: 'draft'),
      throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.mappingUnknown)),
    );

    await use(active: true);
    expect((await reorder.replenishment('ws-1')).groups.single.lines.single.itemId, 'demo-item-beans');
  });
}
