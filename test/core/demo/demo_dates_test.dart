// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4873 -- the Demo dates what it does on its own day: a sale at its till and the seeded receipts are stamped on the
// Demo's day, before its 10:00 when seeded, so a sale made now is the newest; the stock's seeded story and the load on
// its way are dated back from that day, never after it.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:flutter_test/flutter_test.dart';

final _day = DateTime.utc(2026, 5, 13, 8); // 10:00 in Paris on the Demo's day

void main() {
  test('the till stamps the seeded and the new receipts on the Demo day, the new one last', () async {
    final till = DemoTill(
      country: 'FR',
      currency: 'EUR',
      vatPercent: 20,
      clock: () => _day,
    )..seed();
    final made = await till.sellForCash(
      'ws-1',
      'now',
      itemId: 'demo-item-milk',
      name: 'Oat milk',
    );
    final issued = (await till.book('ws-1')).issued;
    for (final r in issued) {
      expect(
        (r.finalizedAt!.year, r.finalizedAt!.month, r.finalizedAt!.day),
        (2026, 5, 13),
        reason: r.number,
      );
    }
    final newest = issued.reduce(
      (a, b) => a.finalizedAt!.isAfter(b.finalizedAt!) ? a : b,
    );
    expect(newest.id, made);
  });

  test(
    'the stock story and the load on its way are dated back from the Demo day',
    () {
      final ledger = DemoStockLedger(
        demoFirstSpaceId,
        DemoStockConfigCommands(demoFirstSpaceId),
        () => _day,
      );
      for (final m in ledger.movements) {
        expect(
          m.occurredAt.isAfter(_day),
          isFalse,
          reason: '${m.itemId} ${m.reason} at ${m.occurredAt}',
        );
      }
      expect(ledger.openTransfers.single.loadedAt, _day);
    },
  );
}
