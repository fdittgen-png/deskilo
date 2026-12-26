// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4874 -- the Demo shop's goods are rows of its catalogue, as on the server (one services table), at the prices its
// registry keeps: the till prices its keys from them, so each key shows its price and a weighed item (the coffee
// beans) may be sold by the amount asked.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_promotions.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_registry.dart';
import 'package:deskilo/core/demo/data/till/demo_till_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    "every item the shop sells is in the catalogue at its registry's price",
    () {
      final services = {for (final s in DemoMoney().services) s.id: s};
      for (final item in DemoStockLedger.items) {
        final price = DemoStockRegistry.catalogue[item.id]?.$2;
        if (price == null) continue;
        expect(services[item.id]?.priceCents, price, reason: item.name);
        expect(services[item.id]?.active, isTrue, reason: item.name);
      }
      expect(
        services['demo-item-beans']?.priceCents,
        2400,
        reason: 'the weighed beans have their price per kilo',
      );
    },
  );

  test('every item the shop sells can be rung up at its till', () async {
    final settings = DemoStockConfigCommands('ws-1');
    for (final item in DemoStockLedger.items) {
      if ((await settings.item('ws-1', item.id))?.sellable == false) continue;
      expect(demoTillPrice(item.id, demoTillUnstocked), isNotNull, reason: '${item.name} has a key at the till and no price');
    }
  });
}
