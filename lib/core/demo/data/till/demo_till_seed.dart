// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367, #4372, #4576 -- the Demo till's book as a visitor finds it: seeded sales paid in cash or by a card read back
// from the terminal's journal, the morning's open sale whose card answer was lost, and the gift baskets sold by tag.
import '../../demo_names.dart';
import '../demo_stock_registry.dart';
import 'demo_till_domain.dart';
import 'demo_till_rules.dart';
import 'demo_till_setup.dart';
import 'demo_till_store.dart';

class DemoTillSeed {
  DemoTillSeed(this._t, this._s);

  final DemoTillSetup _t;
  final DemoTillStore _s;

  /// #4367 -- a sale finalized on [tillId] at [at], in the book and the drawer's session (demo_till_saturday): paid in
  /// cash, or (#4576, [card]) by a card whose answer was lost and then read back from the terminal's journal. Each line is
  /// priced as a drafted one is: its unit price times its exact quantity.
  void seedSale(
    String id,
    String tillId,
    DateTime at,
    List<DemoSeededLine> sold, {
    bool card = false,
  }) {
    final lines = [
      for (final (no, l) in sold.indexed)
        CounterBookLine(
          id: '$id-line-${no + 1}',
          lineNo: no + 1,
          label: l.label,
          quantity: l.quantity,
          unit: l.unit,
          grossMinor: demoTillTimes(l.each, l.quantity),
          goods: l.goods,
        ),
    ];
    final gross = lines.fold(0, (a, l) => a + l.grossMinor);
    final tax = _t.tax(gross);
    final totals = TillTotals(
      netMinor: gross - tax,
      taxMinor: tax,
      grossMinor: gross,
      currency: _t.currency,
    );
    final sale =
        DemoTillReceipt(id: id, kind: 'sale', lines: lines, totals: totals)
          ..state = 'finalized'
          ..number = _s.number()
          ..tillId = tillId
          ..finalizedAt = at;
    final tender = 'demo-tender-${++_s.tenderSeq}';
    sale.tenders.add(
      card
          ? CounterBookTender(
              id: tender,
              part: 1,
              kind: 'card',
              amountMinor: gross,
              state: 'accepted',
              providerKey: demoCardKey(_s.tenderSeq),
              providerRef: 'journal-$tender',
            )
          : CounterBookTender(
              id: tender,
              part: 1,
              kind: 'cash',
              amountMinor: gross,
              state: 'accepted',
            ),
    );
    _s.book[id] = sale;
    (card ? _t.drawer?.recordCardSale : _t.drawer?.recordCashSale)?.call(
      tillId,
      gross,
      number: sale.number,
    );
  }

  /// The Demo's book as a visitor finds it: two oat milks and a bag of beans sold for cash, and a bag of beans whose
  /// card answer was lost at the terminal, waiting for the terminal's journal to be read.
  /// Opens the book with one cash sale and one sale whose card answer was lost.
  void seed() {
    TillTotals totals(int gross) => TillTotals(
      netMinor: gross - _t.tax(gross),
      taxMinor: _t.tax(gross),
      grossMinor: gross,
      currency: _t.currency,
    );
    CounterBookLine line(
      String receipt,
      int no,
      String label,
      String quantity,
      String unit,
      int gross,
    ) => CounterBookLine(
      id: '$receipt-line-$no',
      lineNo: no,
      label: label,
      quantity: quantity,
      unit: unit,
      grossMinor: gross,
      goods: true,
    );
    final milk = DemoStockRegistry.catalogue['demo-item-milk']!.$2;
    final beans = DemoStockRegistry.catalogue['demo-item-beans']!.$2;
    const sold = 'demo-receipt-seed-1';
    final cash =
        DemoTillReceipt(
            id: sold,
            kind: 'sale',
            lines: [
              line(sold, 1, DemoNames.of(DemoName.oatMilk), '2', 'l', 2 * milk),
              line(sold, 2, demoTillBeansName, '1', 'kg', beans),
            ],
            totals: totals(2 * milk + beans),
          )
          ..state = 'finalized'
          ..number = _s.number()
          // #4873: before the Demo's 10:00, so a sale made now is the newest
          ..finalizedAt = demoTillStamp(_t.clock, 8);
    cash.tenders.add(
      CounterBookTender(
        id: 'demo-tender-${++_s.tenderSeq}',
        part: 1,
        kind: 'cash',
        amountMinor: 2 * milk + beans,
        state: 'accepted',
      ),
    );
    _s.book[sold] = cash;
    const open = 'demo-receipt-seed-2';
    final waiting = DemoTillReceipt(
      id: open,
      kind: 'sale',
      lines: [line(open, 1, demoTillBeansName, '1', 'kg', beans)],
      totals: totals(beans),
      revision: ++_s.revision,
    );
    final card = CounterBookTender(
      id: 'demo-tender-${++_s.tenderSeq}',
      part: 1,
      kind: 'card',
      amountMinor: beans,
      state: 'unknown',
      providerKey: 'TRMNL2',
    );
    waiting.tenders.add(card);
    _s.offered[card.id] = waiting.revision;
    _s.book[open] = waiting;
    _s.drafts[open] = TillDraft(
      receiptId: open,
      revision: waiting.revision,
      totals: waiting.totals,
      lines: [
        TillPricedLine(
          label: demoTillBeansName,
          grossMinor: beans,
          quantity: '1',
        ),
      ],
      issueReceipt: 'supported',
    );
  }

  /// #4372 -- the shop's tagged pieces at the counter: two gift baskets sold by their tags, one corrected and taken
  /// back by its tag; the other is still the customer's.
  void seedGiftBaskets() {
    final each = demoTillUnstocked['demo-item-basket']!;
    TillTotals totals(int gross) => TillTotals(
      netMinor: gross - _t.tax(gross),
      taxMinor: _t.tax(gross),
      grossMinor: gross,
      currency: _t.currency,
    );
    CounterBookLine line(
      String id,
      String quantity,
      int gross, {
      List<String> pieces = const [],
      String? corrects,
    }) => CounterBookLine(
      id: id,
      lineNo: 1,
      label: demoTillBasketName,
      quantity: quantity,
      unit: 'piece',
      grossMinor: gross,
      goods: true,
      pieces: pieces,
      correctsLineId: corrects,
    );
    const sold = 'demo-receipt-baskets';
    final sale =
        DemoTillReceipt(
            id: sold,
            kind: 'sale',
            totals: totals(2 * each),
            lines: [
              line(
                '$sold-line-1',
                '2',
                2 * each,
                pieces: demoTillGiftBasketTags.take(2).toList(),
              ),
            ],
          )
          ..state = 'finalized'
          ..number = _s.number()
          ..finalizedAt = demoTillStamp(_t.clock, 9);
    final tender = ++_s.tenderSeq;
    sale.tenders.add(
      CounterBookTender(
        id: 'demo-tender-$tender',
        part: 1,
        kind: 'cash',
        amountMinor: 2 * each,
        state: 'accepted',
      ),
    );
    _s.book[sold] = sale;
    const back = 'demo-correction-baskets';
    final correction =
        DemoTillReceipt(
            id: back,
            kind: 'correction',
            correctsId: sold,
            reason: 'Gift basket brought back',
            totals: totals(each),
            lines: [line('$back-line-1', '1', each, corrects: '$sold-line-1')],
          )
          ..state = 'finalized'
          ..number = _s.number()
          ..finalizedAt = demoTillStamp(_t.clock, 9, 30);
    correction.returned['$back-line-1'] = counterQuantityUnits('1');
    _s.book[back] = correction;
    _s.piecesBack.add(demoTillGiftBasketTags.first);
  }
}
