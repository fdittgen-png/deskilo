// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's choice of what is on sale follows the server's rules (pgTAP 1487): all or none, each item at the revision that
// was read, an item without a price refused, and the same request once.
import 'package:deskilo/core/demo/data/demo_items_on_sale.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';
const _mugs = 'demo-item-mugs';
const _cloths = 'demo-item-cloths';
const _apples = 'demo-item-apples';

void main() {
  late DemoStockLedger ledger;
  late DemoItemsOnSale onSale;

  setUp(() {
    final config = DemoStockConfigCommands(_ws);
    ledger = DemoStockLedger(_ws, config);
    onSale = DemoItemsOnSale(ledger, config, () async => {_mugs: 900, _cloths: 0, _apples: 1200});
  });

  /// The item [id] as it stands.
  Future<SaleItem> item(String id) async => (await onSale.items(_ws)).firstWhere((i) => i.id == id);

  test('the changes are saved together, and the till reads them', () async {
    final (mugs, apples) = (await item(_mugs), await item(_apples));
    expect((mugs.sellable, apples.sellable), (true, true));
    final changes = [(itemId: _mugs, revision: mugs.revision, sellable: false), (itemId: _apples, revision: apples.revision, sellable: false)];
    await onSale.save(_ws, changes, 'r1');
    final read = {for (final i in await DemoStockQueries(ledger).items(_ws)) i.id: i.sellable};
    expect((read[_mugs], read[_apples]), (false, false));
    await onSale.save(_ws, changes, 'r1');
    expect((await item(_mugs)).revision, mugs.revision + 1, reason: 'the same request changes nothing twice');
  });

  test('one refused item refuses them all', () async {
    final (mugs, cloths, apples) = (await item(_mugs), await item(_cloths), await item(_apples));
    expect((cloths.sellable, cloths.offered), (false, false));
    final off = (itemId: _mugs, revision: mugs.revision, sellable: false);
    await expectLater(onSale.save(_ws, [off, (itemId: _apples, revision: apples.revision + 1, sellable: false)], 'r1'), throwsA(isA<StockConfigStale>()));
    await expectLater(
      onSale.save(_ws, [off, (itemId: _cloths, revision: cloths.revision, sellable: true)], 'r2'),
      throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', StockRefusal.priceMissing)),
    );
    await expectLater(onSale.save(_ws, [off, (itemId: 'elsewhere', revision: 1, sellable: true)], 'r3'), throwsA(isA<StockConfigRefused>()));
    expect((await item(_mugs)).sellable, isTrue);
  });
}
