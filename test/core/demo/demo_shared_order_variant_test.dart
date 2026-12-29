// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's linked pair keeps the variant from the order to the shelf: the Atelier orders beans in red bags, Kessler Conseil reads
// that on its order and delivers them, and the Atelier's put-away starts from red, also after the two agreed on another quantity.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_shared_order.dart';

const _beans = 'demo-item-beans', _words = 'Coffee beans · Bag: Red';

/// The Atelier's stock with its beans in red and in blue bags.
Future<DemoStockConfigCommands> _stock() async {
  final config = DemoStockConfigCommands(demoFirstSpaceId);
  await config.saveDimension(
    demoFirstSpaceId,
    dimension: const StockDimension(
      id: '',
      revision: 0,
      name: 'Bag',
      active: true,
      values: [StockDimensionValue(id: 'red', label: 'Red', active: true), StockDimensionValue(id: 'blue', label: 'Blue', active: true)],
    ),
    requestId: 'dimension',
  );
  final dimension = (await config.dimensions(demoFirstSpaceId)).firstWhere((d) => d.name == 'Bag').id;
  await config.saveVariants(
    demoFirstSpaceId,
    _beans,
    variants: [
      for (final v in ['red', 'blue']) StockVariant(id: 'v-$v', values: {dimension: v}, priceCents: null, active: true, label: ''),
    ],
    expectedRevision: (await config.item(demoFirstSpaceId, _beans))!.revision,
    requestId: 'variants',
  );
  return config;
}

void main() {
  test('red ordered, red shipped, red on the shelf', () async {
    final config = await _stock();
    final o = await SharedOrderDrive.make(
      SharedOrderUntil.accepted,
      5,
      const PurchaseOrderLineDraft(
        serviceId: _beans,
        variantId: 'v-red',
        saysVariant: true,
        description: 'Coffee beans',
        quantity: 2,
        unit: 'kg',
        unitPriceCents: 900,
      ),
      (o) => o.purchases.variantsOf = (_, item) async => [
        for (final v in await config.variants(demoFirstSpaceId, item)) (id: v.id!, label: v.label, active: v.active),
      ],
    );
    final drafted = (await o.sale()).draft!.lines;
    expect(drafted.first.description, _words, reason: 'the seller reads which one is wanted');
    List<StandaloneLine> goods(String quantity) => [
      drafted.first.withGoods((itemId: 'kessler-beans', tags: const [])).copyWith(quantity: quantity),
      ...drafted.skip(1),
    ];
    await o.sells(goods('2'));
    await o.sells(goods('3'));
    o.buyer();
    final ask = (await o.at(sharedOrderBuyer)).sync!.toAnswer!;
    await o.shared.acceptChange(sharedOrderBuyer, ask, requestId: o.request);
    expect((o.purchase.lines.first.quantity, o.purchase.lines.first.variantId), (3.0, 'v-red'), reason: 'an agreed change keeps it');
    await o.delivers({_words: 3});
    await o.arrive(1, 3);
    final receiving = DemoStockReceivingCommands(demoFirstSpaceId, o.purchases, config, DemoStockLedger(demoFirstSpaceId, config));
    final receipt = o.purchases.receipts.last;
    await receiving.putAway(
      demoFirstSpaceId,
      receipt.id,
      const [PutAwayAllocation(lineNo: 1, quantity: '3', locationId: 'demo-place-main')],
      'put-away',
    );
    expect((await receiving.allocations(demoFirstSpaceId, receipt.id)).single.variantId, 'v-red');
  });
}
