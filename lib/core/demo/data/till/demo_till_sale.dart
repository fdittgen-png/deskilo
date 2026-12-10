// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- a sale at the Demo's till: a draft priced line by line, its finalize (the tenders summed, the passes it
// sells written, the traced lines kept, the version-1 document frozen, the drawer told), and reading a sale back.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show LineTrack;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../codes/dk_code.dart';
import '../demo_promotions.dart' show demoTillPrice;
import '../demo_stock_registry.dart';
import '../demo_till_lots.dart' show demoTracedLots;
import '../demo_till_parts.dart';
import 'demo_till_domain.dart';
import 'demo_till_goods.dart';
import 'demo_till_passes.dart';
import 'demo_till_rules.dart';
import 'demo_till_setup.dart';
import 'demo_till_store.dart';

class DemoTillSale {
  DemoTillSale(this._t, this._s, this._approvals, this._passes, this._line, [this._goods]);

  final DemoTillSetup _t;
  final DemoTillStore _s;
  final DemoApprovals _approvals;
  final DemoTillPasses _passes;

  /// Throws while the Demo's connection is down.
  final void Function() _line;

  /// #4811 -- the business's stock ledger a sale's goods leave; null where the Demo keeps no stock.
  final DemoCounterGoods? Function()? _goods;

  Future<TillDraft> draft(
    String workspaceId, {
    required String requestId,
    required List<TillLine> lines,
    String? receiptId,
    int? expectedRevision,
    TillDraftHeader header = const TillDraftHeader(),
  }) async {
    final tillId = header.tillId;
    _line();
    final replay = _s.answered[requestId];
    if (replay != null) return replay;
    if (tillId != null &&
        _t.drawer != null &&
        !_t.drawer!.hasOpenSession(tillId)) {
      throw demoTillRefused(
        DkCode.dkl12,
        'open the till first',
        reason: 'till_open_first',
      );
    }
    final id =
        receiptId ??
        'demo-receipt-${_s.drafts.length + _s.book.length + _s.sales + 1}';
    final known = _s.drafts[id];
    if (receiptId != null &&
        (known == null || known.revision != expectedRevision)) {
      throw demoTillRefused(DkCode.dkl10, 'this receipt changed meanwhile');
    }
    var gross = 0;
    var tax = 0;
    final priced = <TillPricedLine>[];
    final frozen = <Map<String, Object?>>[];
    final booked = <CounterBookLine>[];
    for (final sent in lines) {
      final unit = demoTillPrice(sent.itemId, demoTillUnstocked);
      if (unit == null) {
        throw demoTillRefused(
          DkCode.dkl02,
          'line_${priced.length + 1}_unit_price',
        );
      }
      final l = demoTillAskedLine(sent, unit);
      final amount = demoTillLineAmount(
        l,
        unit,
        demoTillTimes(
          l.returned
              ? unit
              : demoTillUnitPrice(
                  l,
                  unit,
                  _t.pricing,
                  minorDigits: _t.minorDigits,
                  approved:
                      _t.pricing.mayApproveDiscounts ||
                      _approvals.demoApprovalCovers(l, id),
                ),
          l.quantity,
        ),
        _t.pricing,
        index: priced.length + 1,
      );
      gross += amount;
      tax += _t.tax(amount);
      priced.add(
        TillPricedLine(label: l.name, grossMinor: amount, quantity: l.quantity),
      );
      frozen.add(
        demoTillFrozenLine(
          l,
          amount,
          _t.tax(amount),
          vatPercent: _t.vatPercent,
          currency: _t.currency,
        ),
      );
      booked.add(
        CounterBookLine(
          id: '$id-line-${booked.length + 1}',
          lineNo: booked.length + 1,
          label: l.name,
          quantity: l.quantity,
          unit: l.unit,
          grossMinor: amount,
          goods:
              DemoStockRegistry.catalogue.containsKey(l.itemId) ||
              l.pieces.isNotEmpty,
          pieces: l.pieces,
        ),
      );
    }
    final totals = TillTotals(
      netMinor: gross - tax,
      taxMinor: tax,
      grossMinor: gross,
      currency: _t.currency,
    );
    final draft = TillDraft(
      receiptId: id,
      revision: _approvals.demoDrafted(id, ++_s.revision),
      totals: totals,
      lines: priced,
      issueReceipt: _t.supported ? 'supported' : 'unavailable',
      note: header.note.trim(),
    );
    final rec = _s.book[id] ??= DemoTillReceipt(
      id: id,
      kind: 'sale',
      lines: booked,
      totals: totals,
    );
    rec
      ..lines = booked
      ..totals = totals
      ..revision = draft.revision
      ..tillId = tillId ?? rec.tillId
      ..note = draft.note
      ..subjectId = header.customerId;
    // money accepted for the offer as it was waits for an explicit reconciliation
    for (var i = 0; i < rec.tenders.length; i++) {
      final t = rec.tenders[i];
      if (t.kind == 'card' &&
          t.state == 'accepted' &&
          t.reconciliation == null) {
        rec.tenders[i] = demoTenderWith(t, reconciliation: 'needed');
      }
    }
    _s.drafts[id] = draft;
    if (tillId != null) _s.tillOf[id] = tillId;
    _s.lines[id] = lines;
    _s.frozenLines[id] = frozen;
    _s.answered[requestId] = draft;
    return draft;
  }

  Future<TillSold> finalize(
    String workspaceId, {
    required String requestId,
    required String receiptId,
    required int expectedRevision,
    required List<TillTender> tenders,
  }) async {
    _line();
    final again = _s.done[requestId];
    if (again != null) return again;
    final draft = _s.drafts[receiptId];
    if (!_t.supported) {
      throw demoTillRefused(
        DkCode.dkl01,
        'the country operation is not supported',
      );
    }
    final rec = _s.book[receiptId];
    if (draft == null || rec == null || rec.state != 'draft') {
      throw demoTillRefused(DkCode.dkl04, 'this receipt is not an open draft');
    }
    if (draft.revision != expectedRevision) {
      throw demoTillRefused(DkCode.dkl10, 'this receipt changed meanwhile');
    }
    if (rec.tenders.any((t) => t.open)) {
      throw demoTillRefused(DkCode.dkl06, 'tender_open');
    }
    var sum = 0;
    for (final t in tenders) {
      if (t.tenderId == null) {
        sum += t.amountMinor;
        continue;
      }
      final named = rec.tenders.where((x) => x.id == t.tenderId);
      if (named.isEmpty || !named.first.settles) {
        throw demoTillRefused(DkCode.dkl06, 'tender_state');
      }
    }
    // every accepted card tender of the sale is money taken: it counts, named or not
    sum += rec.tenders
        .where((t) => t.kind == 'card' && t.settles)
        .fold<int>(0, (a, t) => a + t.amountMinor);
    if (sum != draft.totals.grossMinor) {
      throw demoTillRefused(DkCode.dkl06, 'tender_sum');
    }
    // #4811 -- the goods leave the selling place with the sale: a line the store cannot serve refuses the whole sale
    // before anything of it is written, as the server rolls it back (DKL07)
    final goods = _goods?.call();
    final goodsLines = <DemoCounterGoodsLine>[
      if (goods != null && goods.mine(workspaceId))
        for (final (i, l) in (_s.lines[receiptId] ?? const <TillLine>[]).indexed)
          // a deposit line is the container's charge: the Demo keeps no stock of its deposit bottles
          if (!l.returned && l.depositFor == null && goods.sells(l.itemId))
            (
              n: i + 1,
              itemId: l.itemId,
              quantity:
                  goods.inInventoryUnit(l.itemId, l.unit, ExactQuantity.parse(l.quantity)) ??
                  ExactQuantity.parse(l.quantity),
            ),
    ];
    if (goods != null &&
        goodsLines.isNotEmpty &&
        goods.shortLine([for (final g in goodsLines) (itemId: g.itemId, quantity: g.quantity)]) != null) {
      throw demoTillRefused(DkCode.dkl07, 'not enough at the selling place', reason: 'not_enough');
    }
    _passes.sold(workspaceId, rec.subjectId, receiptId, _s.lines[receiptId]);
    for (final t in tenders) {
      if (t.tenderId == null) {
        rec.tenders.add(
          CounterBookTender(
            id: 'demo-tender-${++_s.tenderSeq}',
            part: rec.tenders.length + 1,
            kind: t.kind,
            amountMinor: t.amountMinor,
            state: 'accepted',
          ),
        );
      }
    }
    final took = goods == null || goodsLines.isEmpty
        ? const <int, List<LineTrack>>{}
        : await goods.sellAtCounter(receiptId, goodsLines);
    final fromStock = {for (final g in goodsLines) g.n};
    final traced = [
      // #4811 -- a line the ledger served names the lots it took (none for loose stock)
      for (final (i, l) in (_s.lines[receiptId] ?? const <TillLine>[]).indexed)
        if (fromStock.contains(i + 1))
          ...[
            if ((took[i + 1] ?? const <LineTrack>[]).isNotEmpty || l.pieces.isNotEmpty)
              TillSoldLine(
                lineNo: i + 1,
                tracks: [
                  for (final t in took[i + 1] ?? const <LineTrack>[])
                    TillTrack(kind: 'lot', code: t.code, quantity: t.quantity),
                  for (final tag in [...l.pieces]..sort())
                    TillTrack(kind: 'piece', code: tag),
                ],
              ),
          ]
        else if (l.lot?.code ?? demoTracedLots[l.itemId] case final lot?)
          TillSoldLine(
            lineNo: i + 1,
            tracks: [
              TillTrack(kind: 'lot', code: lot, quantity: l.quantity),
              for (final tag in [...l.pieces]..sort())
                TillTrack(kind: 'piece', code: tag),
            ],
          ),
    ];
    final sold = TillSold(
      receiptId: receiptId,
      number: _s.number(),
      totals: draft.totals,
      lines: traced,
    );
    final at = _t.clock?.call();
    if (at != null) {
      for (final l in traced) {
        _s.soldLines.add((
          lineId: '$receiptId-line-${l.lineNo}',
          receiptId: receiptId,
          number: sold.number,
          at: at,
          tracks: l.tracks,
        ));
      }
    }
    _s.lines.remove(receiptId);
    final row = demoTillRowFor(_t.country)!;
    final t = draft.totals;
    _s.frozen[receiptId] = {
      'version': 1,
      'number': sold.number,
      'currency': _t.currency,
      'price_basis': 'gross',
      'lines': _s.frozenLines.remove(receiptId),
      'totals': {
        'net_minor': '${t.netMinor}',
        'tax_minor': '${t.taxMinor}',
        'gross_minor': '${t.grossMinor}',
        'currency': _t.currency,
      },
      'tax_breakdown': [
        {
          'percent': _t.vatPercent,
          'category': 'S',
          'gross_minor': '${t.grossMinor}',
          'net_minor': '${t.netMinor}',
          'tax_minor': '${t.taxMinor}',
        },
      ],
      'source': {'kind': 'counter', 'ref': ''},
      'financial_subject_id': _s.book[receiptId]?.subjectId,
      'operation': {
        'country': _t.country,
        'operation': 'issue_receipt',
        'regime': 'none',
        'specification': row.specification,
        'specification_version': row.version,
        'effective_from': row.from,
        'adapter': 'counter_receipt_v1',
        'confirmed': false,
      },
      'corrects': null,
      'tse': _signedAtTse(sold.number, at, t.grossMinor),
    };
    rec
      ..state = 'finalized'
      ..number = sold.number
      ..finalizedAt = DateTime.utc(2026, 11, 23, 10, _s.sales);
    _s.drafts.remove(receiptId);
    final till = _s.tillOf.remove(receiptId);
    if (till != null) {
      _t.drawer?.recordCashSale(
        till,
        tenders
            .where((t) => t.kind == 'cash')
            .fold(0, (a, t) => a + t.amountMinor),
        number: sold.number,
      );
    }
    return _s.done[requestId] = sold;
  }

  /// #4369 -- one piece of [itemId] sold for cash, drafted and finalized as a cashier does; the receipt's id.
  Future<String> sellForCash(
    String workspaceId,
    String id, {
    required String itemId,
    required String name,
  }) async {
    final line = TillLine(
      itemId: itemId,
      name: name,
      quantity: '1',
      unit: 'pc',
    );
    final d = await draft(workspaceId, requestId: id, lines: [line]);
    await finalize(
      workspaceId,
      requestId: '$id-paid',
      receiptId: d.receiptId,
      expectedRevision: d.revision,
      tenders: [TillTender(kind: 'cash', amountMinor: d.totals.grossMinor)],
    );
    return d.receiptId;
  }

  /// What the till's TSE signed for a sale (#4369): null when the till has none, its outage when it is out of reach.
  Map<String, Object?>? _signedAtTse(
    String number,
    DateTime? at,
    int grossMinor,
  ) => _t.tse?.sign(
    number: number,
    at: at ?? DateTime.utc(2026, 11, 23, 10, _s.sales),
    grossMinor: grossMinor,
    currency: _t.currency,
  );

  Future<int> copy(
    String workspaceId, {
    required String requestId,
    required String receiptId,
  }) async {
    _line();
    return _s.copies.copy(
      requestId,
      receiptId,
      finalized: _s.frozen.containsKey(receiptId),
    );
  }

  Future<CounterReceiptDocument> receipt(
    String workspaceId,
    String receiptId,
  ) async {
    _line();
    final frozen = _s.frozen[receiptId];
    if (frozen == null) {
      throw demoTillRefused(DkCode.dkl04, 'this receipt is not finalized');
    }
    return CounterReceiptDocument.decode(
      frozen,
      note: _s.book[receiptId]?.note ?? '',
    );
  }

  Future<CounterBookReceipt?> openDraft(String workspaceId) async => _s
      .book
      .values
      .where((r) => r.state == 'draft' && r.lines.isNotEmpty)
      .lastOrNull
      ?.read();

  Future<CounterBook> book(String workspaceId) async {
    final shown =
        [
          for (final r in _s.book.values)
            if (r.state == 'finalized' ||
                r.tenders.any((t) => t.kind == 'card' && t.state != 'refused'))
              r.read(),
        ]..sort(
          (a, b) => (b.finalizedAt ?? DateTime.utc(9999)).compareTo(
            a.finalizedAt ?? DateTime.utc(9999),
          ),
        );
    return CounterBook(shown);
  }
}
