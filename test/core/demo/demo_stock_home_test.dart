// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5061 -- the Demo's mugs are homed where they are kept: their home place holds some of them, so the items list does
// not send a person to the depot's reserve while all the mugs are in the store.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_registry.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the mugs\' home place is shelf A of the store, which holds some of them', () async {
    final config = DemoStockConfigCommands('ws-1');
    final ledger = DemoStockLedger('ws-1', config);
    final rows = (await DemoStockRegistry('ws-1', ledger, config).page('ws-1')).rows;
    final mugs = rows.firstWhere((r) => r.itemId == 'demo-item-mugs');
    expect([mugs.homeCode, mugs.homeAddressPath], ['SHELF-A', contains('MAIN')]);
    expect(ledger.balance('demo-item-mugs', mugs.homeLocationId!) > ExactQuantity.zero, isTrue);
  });
}
