// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4871 -- "Stock may go below zero" (stock.allow_negative, 0847): off, a place gives no more than it holds and the
// whole command is refused; on, it gives more of an untracked item and shows a negative quantity until goods arrive.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_operations.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

Future<({DemoStockLedger ledger, DemoStockOperations ops, String main})>
_shop() async {
  final config = DemoStockConfigCommands(demoFirstSpaceId);
  final ledger = DemoStockLedger(demoFirstSpaceId, config);
  final main = (await config.places(demoFirstSpaceId))
      .firstWhere((p) => p.code == 'MAIN')
      .id;
  return (ledger: ledger, ops: DemoStockOperations(ledger, config: config, tags: DemoStockTags(), mayOpen: () => true), main: main);
}

Future<void> _takeOut(
  DemoStockOperations ops,
  String place,
  String quantity,
  String id,
) => ops.takeOut(
  demoFirstSpaceId,
  StockTakeOutReason.loss,
  [
    StockLineDraft(
      itemId: 'demo-item-milk',
      quantity: quantity,
      fromLocationId: place,
    ),
  ],
  id,
  loss: const StockLoss(cause: StockLossCause.damaged),
);

void main() {
  test('off: more than the place holds is refused and nothing moves', () async {
    final s = await _shop();
    final before = s.ledger.balance('demo-item-milk', s.main);
    await expectLater(
      _takeOut(s.ops, s.main, '30', 'off'),
      throwsA(isA<StockNotEnough>()),
    );
    expect(s.ledger.balance('demo-item-milk', s.main).text, before.text);
  });

  test(
    'on: the move is recorded and the place shows a negative quantity',
    () async {
      final s = await _shop();
      s.ledger.core.allowNegative = () => true;
      final before = s.ledger.balance('demo-item-milk', s.main);
      await _takeOut(s.ops, s.main, '30', 'on');
      final after = s.ledger.balance('demo-item-milk', s.main);
      expect(after.text, (before - ExactQuantity.parse('30')).text);
      expect(
        after < ExactQuantity.zero,
        isTrue,
        reason: '${before.text} l held, 30 l taken out',
      );
    },
  );
}
