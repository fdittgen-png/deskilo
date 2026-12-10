// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4811 -- a sale at the Demo's till takes its goods out of the business's stock, as the server's
// counter_receipt_finalize does (1084): each goods line leaves the main store for the customer, linked to the receipt,
// in the item's inventory unit; a line the store cannot serve refuses the whole sale and moves nothing; the receipt
// names the lots the stock gave (none for loose stock), not a lot the stock does not hold.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _beans = 'demo-item-beans';
const _milk = 'demo-item-milk';
const _main = 'demo-place-main';

DemoStockLedger _ledger() => DemoStockLedger(
  demoFirstSpaceId,
  DemoStockConfigCommands(demoFirstSpaceId),
  null,
  null,
  DemoUnitConversions(),
);

DemoTill _till(DemoStockLedger ledger) =>
    DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)
      ..goods = (() => ledger);

/// [lines] sold for cash in [workspaceId]; the draft's receipt id and what the till answered.
Future<(String, TillSold)> _sell(
  DemoTill till,
  List<TillLine> lines, {
  String workspaceId = demoFirstSpaceId,
  String id = 's',
}) async {
  final d = await till.draft(workspaceId, requestId: '$id-draft', lines: lines);
  final sold = await till.finalize(
    workspaceId,
    requestId: '$id-paid',
    receiptId: d.receiptId,
    expectedRevision: d.revision,
    tenders: [TillTender(kind: 'cash', amountMinor: d.totals.grossMinor)],
  );
  return (d.receiptId, sold);
}

void main() {
  test('the goods of a till sale leave the main store, linked to the receipt', () async {
    final ledger = _ledger();
    final till = _till(ledger);
    final beans = ledger.balance(_beans, _main);
    final milk = ledger.balance(_milk, _main);

    final (receipt, sold) = await _sell(till, const [
      TillLine(
        itemId: _beans,
        name: 'Coffee beans',
        quantity: '0.35',
        unit: 'kg',
      ),
      TillLine(itemId: _milk, name: 'Oat milk', quantity: '1', unit: 'l'),
    ]);

    expect(
      ledger.balance(_beans, _main).text,
      (beans - ExactQuantity.parse('0.35')).text,
    );
    expect(
      ledger.balance(_milk, _main).text,
      (milk - ExactQuantity.parse('1')).text,
    );
    final moved = ledger.movements
        .where((m) => m.causes['counter_receipt'] == receipt)
        .toList();
    expect(
      {
        for (final m in moved)
          (m.itemId, m.quantity.text, m.reason, m.fromLocationId),
      },
      {(_beans, '0.35', 'sale', _main), (_milk, '1', 'sale', _main)},
      reason:
          'one sale per goods line, from the main store, in the inventory unit',
    );
    final named = {
      for (final l in sold.lines)
        for (final t in l.tracks) t.code,
    };
    final held = {
      for (final m in moved)
        if (m.lotCode != null) m.lotCode!,
    };
    expect(
      named,
      held,
      reason: 'the receipt names the lots the stock gave, and no other',
    );
  });

  test('a unit item, a part of a litre and its deposit line: the goods leave, the deposit moves nothing', () async {
    final ledger = _ledger();
    final till = _till(ledger);
    final mugs = ledger.balance('demo-item-mugs', _main);
    final syrup = ledger.balance('demo-item-syrup', _main);
    final bottles = ledger.balance('demo-item-bottle', _main);

    final (receipt, _) = await _sell(till, const [
      TillLine(
        itemId: 'demo-item-mugs',
        name: 'Mugs',
        quantity: '2',
        unit: 'piece',
      ),
      TillLine(
        itemId: 'demo-item-syrup',
        name: 'Syrup',
        quantity: '0.5',
        unit: 'l',
      ),
      TillLine(
        itemId: 'demo-item-bottle',
        name: 'Bottle deposit',
        quantity: '1',
        unit: 'piece',
        depositFor: 'demo-item-syrup',
      ),
    ], id: 'deposit');

    expect(
      ledger.balance('demo-item-mugs', _main).text,
      (mugs - ExactQuantity.parse('2')).text,
    );
    expect(
      ledger.balance('demo-item-syrup', _main).text,
      (syrup - ExactQuantity.parse('0.5')).text,
    );
    expect(
      ledger.balance('demo-item-bottle', _main).text,
      bottles.text,
      reason: 'the deposit is a charge',
    );
    expect(
      {
        for (final m in ledger.movements)
          if (m.causes['counter_receipt'] == receipt) m.itemId,
      },
      {'demo-item-mugs', 'demo-item-syrup'},
    );
  });

  test(
    'a line the main store cannot serve refuses the sale and moves nothing',
    () async {
      final ledger = _ledger();
      final till = _till(ledger);
      final beans = ledger.balance(_beans, _main);
      final before = ledger.movements.length;
      final d = await till.draft(
        demoFirstSpaceId,
        requestId: 'big-draft',
        lines: const [
          TillLine(
            itemId: _beans,
            name: 'Coffee beans',
            quantity: '100000',
            unit: 'kg',
          ),
        ],
      );

      await expectLater(
        till.finalize(
          demoFirstSpaceId,
          requestId: 'big-paid',
          receiptId: d.receiptId,
          expectedRevision: d.revision,
          tenders: [TillTender(kind: 'cash', amountMinor: d.totals.grossMinor)],
        ),
        throwsA(
          isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkl07),
        ),
      );
      expect(ledger.movements.length, before, reason: 'nothing moved');
      expect(ledger.balance(_beans, _main).text, beans.text);
      final book = await till.book(demoFirstSpaceId);
      expect(
        book.receipts.where(
          (r) => r.id == d.receiptId && r.state == 'finalized',
        ),
        isEmpty,
        reason: 'the sale is not taken',
      );
    },
  );

  test(
    'another business, or an item the stock does not keep, moves nothing',
    () async {
      final ledger = _ledger();
      final till = _till(ledger);
      final before = ledger.movements.length;

      await _sell(
        till,
        const [
          TillLine(
            itemId: _beans,
            name: 'Coffee beans',
            quantity: '1',
            unit: 'kg',
          ),
        ],
        workspaceId: 'ws-elsewhere',
        id: 'other',
      );
      await _sell(till, const [
        TillLine(
          itemId: demoDayDeskItem,
          name: 'A day at a hot desk',
          quantity: '1',
          unit: 'piece',
        ),
      ], id: 'service');

      expect(ledger.movements.length, before);
    },
  );
}
