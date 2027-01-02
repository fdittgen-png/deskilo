// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- a sale at the Demo's till: a draft priced line by line, its finalize (the tenders summed, the passes it
// sells written, the traced lines kept, the version-1 document frozen, the drawer told), and reading a sale back.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show LineTrack;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_stock_registry.dart';
import '../demo_till_parts.dart';
import 'demo_till_domain.dart';
import 'demo_till_finalize.dart';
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
      final unit = _t.price(sent.itemId);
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
      // #4819 -- each line at its own product's rate
      final rate = _t.rateFor(l.itemId);
      final lineTax = demoTillTax(amount, rate);
      gross += amount;
      tax += lineTax;
      priced.add(
        TillPricedLine(label: l.name, grossMinor: amount, quantity: l.quantity),
      );
      frozen.add(
        demoTillFrozenLine(
          l,
          amount,
          lineTax,
          vatPercent: rate,
          currency: _t.currency,
        ),
      );
      _s.lineRates['$id-line-${booked.length + 1}'] = rate;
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
              l.pieces.isNotEmpty ||
              // what the stock ledger serves is goods, whatever the seed's own list names
              (l.depositFor == null && (_goods?.call()?.sells(l.itemId) ?? false)),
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

  /// Whether [receiptId] could be issued now if a card paid [cardMinor] of it: throws the refusal its sale would give.
  /// Nothing is written.
  void check(String workspaceId, String receiptId, {int cardMinor = 0}) {
    final draft = _s.drafts[receiptId];
    final rec = _s.book[receiptId];
    final cards = rec == null ? const <CounterBookTender>[] : rec.tenders.where((t) => t.kind == 'card' && t.settles);
    final paid = cards.fold<int>(0, (a, t) => a + t.amountMinor);
    final rest = (draft?.totals.grossMinor ?? 0) - paid;
    _checked(
      workspaceId,
      receiptId: receiptId,
      expectedRevision: draft?.revision ?? 0,
      tenders: [if (rest > 0) TillTender(kind: 'other', amountMinor: rest)],
      asking: cardMinor > 0,
    );
    _passes.check(workspaceId, rec!.subjectId, receiptId, _s.lines[receiptId]);
  }

  /// A meal voucher is taken only where the business takes them; a sale a card already paid is finished as it was offered.
  void _requireVouchersTaken(DemoTillReceipt rec, List<TillTender> tenders) {
    if (!tenders.any((t) => t.tenderId == null && t.kind == TenderKind.mealVoucher.wire)) return;
    if (_t.mealVouchers?.call() ?? false) return;
    if (rec.tenders.any((t) => t.kind == 'card' && t.settles)) return;
    throw const PostgrestException(
      message: 'this tender is not taken here',
      code: DkCode.dkl06,
      details: 'meal_vouchers_off',
    );
  }

  /// Every check of a sale, before anything of it is written: the draft, its session, its tenders and its goods. A sale a
  /// card paid is not refused for its goods: what is not there is [short], to be counted. [asking]: a card is about to be
  /// asked, so an authorization still open is not in the way.
  ({TillDraft draft, DemoTillReceipt rec, List<DemoCounterGoodsLine> goods, List<DemoCounterGoodsLine> short}) _checked(
    String workspaceId, {
    required String receiptId,
    required int expectedRevision,
    required List<TillTender> tenders,
    bool asking = false,
  }) {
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
    if (draft.totals.grossMinor <= 0) {
      throw demoTillRefused(DkCode.dkl02, 'a receipt states an amount above zero', reason: 'total_not_positive');
    }
    final till = _s.tillOf[receiptId];
    if (till != null && _t.drawer != null && !_t.drawer!.hasOpenSession(till)) {
      throw demoTillRefused(DkCode.dkl12, 'open the till first', reason: 'closed');
    }
    if (!asking && rec.tenders.any((t) => t.open || t.needsReconciliation)) {
      throw demoTillRefused(DkCode.dkl06, 'tender_open');
    }
    _requireVouchersTaken(rec, tenders);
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
    // #4811 -- the goods leave the selling place with the sale: a line the store cannot serve refuses it all first, unless
    // a card already paid
    final lines = _s.lines[receiptId] ?? const <TillLine>[];
    final paid = rec.tenders.any((t) => t.kind == 'card' && t.settles);
    final (:goods, :short) = paid
        ? demoCounterGoodsPaid(_goods?.call(), workspaceId, lines)
        : (goods: demoCounterGoodsLines(_goods?.call(), workspaceId, lines), short: const <DemoCounterGoodsLine>[]);
    return (draft: draft, rec: rec, goods: goods, short: short);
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
    final (:draft, :rec, goods: goodsLines, :short) = _checked(
      workspaceId,
      receiptId: receiptId,
      expectedRevision: expectedRevision,
      tenders: tenders,
    );
    final goods = _goods?.call();
    _passes.sold(workspaceId, rec.subjectId, receiptId, _s.lines[receiptId]);
    for (final t in tenders) {
      if (t.tenderId == null) {
        rec.tenders.add(_accepted(t, rec.tenders.length + 1));
      }
    }
    final took = goods == null || goodsLines.isEmpty
        ? const <int, List<LineTrack>>{}
        : await goods.sellAtCounter(receiptId, goodsLines);
    final traced = demoTracedSold(_s.lines[receiptId] ?? const <TillLine>[], goodsLines, took);
    final sold = TillSold(
      receiptId: receiptId,
      number: _s.number(),
      totals: draft.totals,
      lines: traced,
    );
    await _s.keepShort(
      workspaceId,
      short,
      number: sold.number,
      at: demoTillStamp(_t.clock, 10, _s.sales),
      lines: _s.lines[receiptId] ?? const [],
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
    final lines = _s.frozenLines.remove(receiptId);
    final rates = demoTillRatesOf(lines ?? const []); // #4819 the tax by rate, as the lines carry it
    rec.number = sold.number;
    _s.finalize(
      _t,
      rec,
      at: demoTillStamp(_t.clock, 10, _s.sales), // the newest sale of the Demo's day
      lines: lines,
      signedAt: at,
    );
    _s.drafts.remove(receiptId);
    final till = _s.tillOf.remove(receiptId);
    if (till != null) {
      // #4867 -- the whole sale reaches the day: its cash into the drawer, the rest by card, and its tax by rate
      _s.soldOn[receiptId] = till;
      _recordByRate(till, rates, tenders, sold.number);
    }
    return _s.done[requestId] = sold;
  }

  /// #4819 -- the sale reaches [till]'s day by rate: the cash and then the vouchers are counted against the rates in turn,
  /// so the drawer's cash and the day's sales by rate both add up to the receipt.
  void _recordByRate(String till, Map<num, ({int gross, int tax})> rates, List<TillTender> tenders, String number) {
    int paid(TenderKind kind) => tenders.where((t) => t.kind == kind.wire).fold(0, (a, t) => a + t.amountMinor);
    var cash = paid(TenderKind.cash);
    var vouchers = paid(TenderKind.mealVoucher);
    var first = true;
    for (final e in rates.entries) {
      final inCash = cash < e.value.gross ? cash : e.value.gross;
      cash -= inCash;
      final left = e.value.gross - inCash;
      final inVouchers = vouchers < left ? vouchers : left;
      vouchers -= inVouchers;
      _t.drawer?.recordSale(
        till,
        grossMinor: e.value.gross,
        taxMinor: e.value.tax,
        vatPercent: e.key,
        paid: (cash: inCash, vouchers: inVouchers),
        number: first ? number : '',
      );
      first = false;
    }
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
      unit: 'piece',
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

  /// [t] taken as part [part] of a sale: accepted at once, with the cash handed over and the change (#4971).
  CounterBookTender _accepted(TillTender t, int part) {
    final given = t.cashGivenMinor;
    return CounterBookTender(
      id: 'demo-tender-${++_s.tenderSeq}',
      part: part,
      kind: t.kind,
      amountMinor: t.amountMinor,
      state: 'accepted',
      cashGivenMinor: given,
      changeMinor: given == null ? null : given - t.amountMinor,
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
      paid: _s.book[receiptId]?.tenders ?? const [],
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
