// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's till between the basket and the receipt, by the server's rules: a sale the stock cannot serve asks for no card;
// once the card paid, the receipt comes even when the goods left meanwhile, and what was missing waits to be counted.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/till/demo_till_hanging.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/stock/domain/goods_to_count.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = demoFirstSpaceId;
const _milk = 'demo-item-milk';
const _main = 'demo-place-main';

/// The till over one stock, and the goods to be counted as the Demo's routing joins them.
({DemoTill till, DemoStockLedger ledger, DemoStockReversals counts, DemoGoodsToCount goods}) _demo() {
  final ledger = DemoStockLedger(_ws, DemoStockConfigCommands(_ws));
  final counts = DemoStockReversals(ledger);
  Future<Set<String>> ids(String ws, String item) async => {
    for (final c in await counts.counts(ws))
      if (c.itemId == item) c.countId,
  };
  final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)
    ..goods = (() => ledger)
    ..countsFrom(ids);
  return (
    till: till,
    ledger: ledger,
    counts: counts,
    goods: DemoGoodsToCount(store: () => till.shortGoods, place: () => ledger.tillPlace, counts: ids),
  );
}

/// A basket of [litres] of oat milk under the names of [id].
Future<TillDraft> _basket(DemoTill till, String litres, String id) =>
    till.draft(_ws, requestId: '$id-draft', lines: [TillLine(itemId: _milk, name: 'Oat milk', quantity: litres, unit: 'l')]);

/// Pays [d] in cash.
Future<TillSold> _cash(DemoTill till, TillDraft d, String id) => till.finalize(_ws,
    requestId: '$id-paid', receiptId: d.receiptId, expectedRevision: d.revision, tenders: [TillTender(kind: 'cash', amountMinor: d.totals.grossMinor)]);

void main() {
  test('a sale the stock cannot serve asks for no card and stays a basket', () async {
    final x = _demo();
    final d = await _basket(x.till, (x.ledger.balance(_milk, _main) + ExactQuantity.parse('1')).text, 'a');
    await expectLater(
      x.till.requestCard(_ws, requestId: 'card', receiptId: d.receiptId, amountMinor: d.totals.grossMinor),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkl07)),
    );
    expect((await x.till.book(_ws)).byId(d.receiptId)?.tenders ?? const [], isEmpty);
    expect(await x.till.hanging.hanging(_ws), isEmpty);
  });

  test('a sale with nothing to pay gets no receipt', () async {
    final x = _demo();
    final d = await x.till.draft(_ws, requestId: 'free-draft', lines: const [
      TillLine(itemId: _milk, name: 'Oat milk', quantity: '1', unit: 'l', price: '0', priceReason: 'a gift'),
    ]);
    expect(d.totals.grossMinor, 0);
    await expectLater(
      x.till.finalize(_ws, requestId: 'free-paid', receiptId: d.receiptId, expectedRevision: d.revision, tenders: const []),
      throwsA(isA<PostgrestException>().having((e) => '${e.code} ${e.details}', 'refusal', contains('total_not_positive'))),
    );
    expect((await x.till.book(_ws)).issued, isEmpty);
  });

  test('goods sold elsewhere after the card paid: the receipt comes, the missing goods wait for a count', () async {
    final x = _demo();
    final all = x.ledger.balance(_milk, _main);
    final d = await _basket(x.till, all.text, 'a');
    final asked = await x.till.requestCard(_ws, requestId: 'card', receiptId: d.receiptId, amountMinor: d.totals.grossMinor);
    await x.till.resolveCard(_ws, requestId: 'yes', tenderId: asked.tenderId, outcome: 'accepted');
    await _cash(x.till, await _basket(x.till, '1', 'b'), 'b');

    final waiting = (await x.till.hanging.hanging(_ws)).single;
    expect((waiting.receipt.id, waiting.paidMinor, waiting.leftMinor, waiting.finish.open), (d.receiptId, d.totals.grossMinor, 0, true));
    Future<TillSold> finish() => x.till.finalize(_ws, requestId: 'paid', receiptId: d.receiptId, expectedRevision: d.revision,
        tenders: [TillTender(kind: 'card', amountMinor: d.totals.grossMinor, tenderId: asked.tenderId)]);
    final sold = await finish();
    expect((await finish()).number, sold.number, reason: 'the same request twice is one receipt');
    expect(await x.till.hanging.hanging(_ws), isEmpty);

    final short = (await x.goods.goodsToCount(_ws)).single;
    expect((short.itemId, short.quantity, short.number, short.reason, short.locationId), (_milk, '1', sold.number, GoodsToCountReason.notEnough, _main));
    await x.counts.recordCount(_ws, (
      countId: 'c', itemId: _milk, locationId: _main, observed: '0', requestId: 'count', variantId: null, lotId: null, reason: '', reasonCode: null,
    ));
    expect(await x.goods.goodsToCount(_ws), isEmpty);
  });
}
