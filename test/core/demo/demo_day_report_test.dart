// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4867, #4868 -- a Demo day at the counter, as the walk did it: a cash sale, a card sale, a correction of the card
// sale given back in cash, a second cash sale. The money given back in cash leaves the drawer, so the expected cash is
// the float plus the cash sales less the refund; the day's report names every sale (its total is the sum of the
// receipts), the takings by tender with the card, the takings by tax rate, the correction and the refund.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/seed/demo_money_seed.dart' show demoFrenchVatRates;
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';
const _front = 'demo-till-front';

void main() {
  test('a cash sale, a card sale, its correction refunded in cash: the drawer and the day agree', () async {
    final drawer = DemoTillDrawer()..canSeeFinances = (() => true);
    final till = DemoTill(
      country: 'FR',
      currency: 'EUR',
      vatPercent: 20,
      drawer: drawer,
      // #4819 -- the business's reduced rates: food at the lowest
      reducedRates: () => [for (final r in demoFrenchVatRates) if (r.groupKey == 'reduced') r.percent],
    );
    final session = await drawer.openSession(
      _ws,
      requestId: 'open',
      tillId: _front,
      floatMinor: 10000,
    );

    Future<String> sell(String id, List<TillLine> lines, String kind) async {
      final d = await till.draft(
        _ws,
        requestId: '$id-draft',
        lines: lines,
        header: const TillDraftHeader(tillId: _front),
      );
      await till.finalize(
        _ws,
        requestId: '$id-paid',
        receiptId: d.receiptId,
        expectedRevision: d.revision,
        tenders: [TillTender(kind: kind, amountMinor: d.totals.grossMinor)],
      );
      return d.receiptId;
    }

    const milk = TillLine(
      itemId: 'demo-item-milk',
      name: 'Oat milk',
      quantity: '1',
      unit: 'l',
    );
    const mug = TillLine(
      itemId: 'demo-item-mugs',
      name: 'Mugs',
      quantity: '2',
      unit: 'piece',
    );
    await sell('cash', const [milk], 'cash');
    final card = await sell('card', const [mug], 'card');

    final book = await till.book(_ws);
    final sale = book.receipts.singleWhere((r) => r.id == card);
    final number = await till.correct(
      _ws,
      requestId: 'fix',
      originalId: card,
      lines: [CounterBookQuantity(lineId: sale.lines.single.id, quantity: '1')],
      reason: 'customer_return',
    );
    final correction = (await till.book(_ws)).receipts
        .singleWhere((r) => r.number == number);
    final mugPrice = sale.totalMinor ~/ 2;
    await till.refund(
      _ws,
      requestId: 'back',
      correctionId: correction.id,
      parts: [CounterRefundPart(kind: 'cash', amountMinor: mugPrice)],
    );
    await sell('cash-2', const [milk], 'cash');

    const cashSales = 2 * 210;
    final expected = (await drawer.expected(
      _ws,
      sessionId: session.sessionId,
    )).expectedMinor;
    expect(
      expected,
      10000 + cashSales - mugPrice,
      reason: '#4868: the cash given back left the drawer',
    );

    await drawer.closeSession(
      _ws,
      requestId: 'close',
      sessionId: session.sessionId,
      count: DrawerCount(countedMinor: expected, bankedMinor: 0),
    );
    final day = await drawer.closeDay(
      _ws,
      requestId: 'day',
      businessDate: '2026-05-13',
    );

    expect(
      day.salesTotalMinor,
      cashSales + sale.totalMinor,
      reason: 'every sale, the card one included',
    );
    expect(day.salesByTender, {'cash': cashSales, 'card': sale.totalMinor});
    expect(day.correctionsMinor, mugPrice);
    expect(day.refunds, {'cash': mugPrice});
    // #4819 -- the mug at the standard rate, the oat milk at the reduced rate for food, the highest first.
    expect([for (final r in day.salesByRate) r.percent], ['20', '5.5']);
    expect(day.salesByRate.first.grossMinor, sale.totalMinor);
    expect(day.salesByRate.last.grossMinor, cashSales);
    for (final r in day.salesByRate) {
      expect(r.netMinor + r.taxMinor, r.grossMinor, reason: r.percent);
    }
    expect(
      day.sessions.single.differenceMinor,
      0,
      reason: 'a cashier who counts right is not short by the refund',
    );
  });
}
