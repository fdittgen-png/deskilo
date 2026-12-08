// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- a sale at the Demo's till: a draft priced line by line, its finalize (the tenders summed, the passes it
// sells written, the traced lines kept, the version-1 document frozen, the drawer told), and reading a sale back.
part of '../demo_till.dart';

extension _DemoTillSale on DemoTill {
  Future<TillDraft> _draft(String workspaceId, {required String requestId, required List<TillLine> lines, String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) async {
    final tillId = header.tillId;
    _line();
    final replay = _s.answered[requestId];
    if (replay != null) return replay;
    if (tillId != null && drawer != null && !drawer!.hasOpenSession(tillId)) {
      throw _refused(DkCode.dkl12, 'open the till first', reason: 'till_open_first');
    }
    final id = receiptId ?? 'demo-receipt-${_s.drafts.length + _s.book.length + _s.sales + 1}';
    final known = _s.drafts[id];
    if (receiptId != null && (known == null || known.revision != expectedRevision)) {
      throw _refused(DkCode.dkl10, 'this receipt changed meanwhile');
    }
    var gross = 0;
    var tax = 0;
    final priced = <TillPricedLine>[];
    final frozen = <Map<String, Object?>>[];
    final booked = <CounterBookLine>[];
    for (final sent in lines) {
      final unit = demoTillPrice(sent.itemId, _unstocked);
      if (unit == null) throw _refused(DkCode.dkl02, 'line_${priced.length + 1}_unit_price');
      final l = demoTillAskedLine(sent, unit);
      final amount = demoTillLineAmount(l, unit, _times(l.returned ? unit : demoTillUnitPrice(l, unit, pricing, minorDigits: minorDigits, approved: pricing.mayApproveDiscounts || demoApprovalCovers(l, id)), l.quantity), pricing, index: priced.length + 1);
      gross += amount;
      tax += _tax(amount);
      priced.add(TillPricedLine(label: l.name, grossMinor: amount, quantity: l.quantity));
      frozen.add(demoTillFrozenLine(l, amount, _tax(amount), vatPercent: vatPercent, currency: currency));
      booked.add(CounterBookLine(
        id: '$id-line-${booked.length + 1}',
        lineNo: booked.length + 1,
        label: l.name,
        quantity: l.quantity,
        unit: l.unit,
        grossMinor: amount,
        goods: DemoStockRegistry.catalogue.containsKey(l.itemId) || l.pieces.isNotEmpty,
        pieces: l.pieces,
      ));
    }
    final totals = TillTotals(netMinor: gross - tax, taxMinor: tax, grossMinor: gross, currency: currency);
    final draft = TillDraft(receiptId: id, revision: demoDrafted(id, ++_s.revision), totals: totals, lines: priced, issueReceipt: _supported ? 'supported' : 'unavailable', note: header.note.trim());
    final rec = _s.book[id] ??= _Rec(id: id, kind: 'sale', lines: booked, totals: totals);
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
      if (t.kind == 'card' && t.state == 'accepted' && t.reconciliation == null) rec.tenders[i] = demoTenderWith(t, reconciliation: 'needed');
    }
    _s.drafts[id] = draft;
    if (tillId != null) _s.tillOf[id] = tillId;
    _s.lines[id] = lines;
    _s.frozenLines[id] = frozen;
    _s.answered[requestId] = draft;
    return draft;
  }

  Future<TillSold> _finalize(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<TillTender> tenders}) async {
    _line();
    final again = _s.done[requestId];
    if (again != null) return again;
    final draft = _s.drafts[receiptId];
    if (!_supported) throw _refused(DkCode.dkl01, 'the country operation is not supported');
    final rec = _s.book[receiptId];
    if (draft == null || rec == null || rec.state != 'draft') throw _refused(DkCode.dkl04, 'this receipt is not an open draft');
    if (draft.revision != expectedRevision) throw _refused(DkCode.dkl10, 'this receipt changed meanwhile');
    if (rec.tenders.any((t) => t.open)) throw _refused(DkCode.dkl06, 'tender_open');
    var sum = 0;
    for (final t in tenders) {
      if (t.tenderId == null) {
        sum += t.amountMinor;
        continue;
      }
      final named = rec.tenders.where((x) => x.id == t.tenderId);
      if (named.isEmpty || !named.first.settles) throw _refused(DkCode.dkl06, 'tender_state');
    }
    // every accepted card tender of the sale is money taken: it counts, named or not
    sum += rec.tenders.where((t) => t.kind == 'card' && t.settles).fold<int>(0, (a, t) => a + t.amountMinor);
    if (sum != draft.totals.grossMinor) throw _refused(DkCode.dkl06, 'tender_sum');
    _passesSold(workspaceId, rec.subjectId, receiptId, _s.lines[receiptId]);
    for (final t in tenders) {
      if (t.tenderId == null) {
        rec.tenders.add(CounterBookTender(id: 'demo-tender-${++_s.tenderSeq}', part: rec.tenders.length + 1, kind: t.kind, amountMinor: t.amountMinor, state: 'accepted'));
      }
    }
    final traced = [
      for (final (i, l) in (_s.lines[receiptId] ?? const <TillLine>[]).indexed)
        if (l.lot?.code ?? demoTracedLots[l.itemId] case final lot?)
          TillSoldLine(
            lineNo: i + 1,
            tracks: [
              TillTrack(kind: 'lot', code: lot, quantity: l.quantity),
              for (final tag in [...l.pieces]..sort()) TillTrack(kind: 'piece', code: tag),
            ],
          ),
    ];
    final sold = TillSold(receiptId: receiptId, number: _s.number(), totals: draft.totals, lines: traced);
    final at = clock?.call();
    if (at != null) {
      for (final l in traced) {
        _s.soldLines.add((lineId: '$receiptId-line-${l.lineNo}', receiptId: receiptId, number: sold.number, at: at, tracks: l.tracks));
      }
    }
    _s.lines.remove(receiptId);
    final row = _rowFor(country)!;
    final t = draft.totals;
    _s.frozen[receiptId] = {
      'version': 1,
      'number': sold.number,
      'currency': currency,
      'price_basis': 'gross',
      'lines': _s.frozenLines.remove(receiptId),
      'totals': {'net_minor': '${t.netMinor}', 'tax_minor': '${t.taxMinor}', 'gross_minor': '${t.grossMinor}', 'currency': currency},
      'tax_breakdown': [
        {'percent': vatPercent, 'category': 'S', 'gross_minor': '${t.grossMinor}', 'net_minor': '${t.netMinor}', 'tax_minor': '${t.taxMinor}'},
      ],
      'source': {'kind': 'counter', 'ref': ''},
      'financial_subject_id': _s.book[receiptId]?.subjectId,
      'operation': {
        'country': country,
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
    if (till != null) drawer?.recordCashSale(till, tenders.where((t) => t.kind == 'cash').fold(0, (a, t) => a + t.amountMinor), number: sold.number);
    return _s.done[requestId] = sold;
  }

  /// #4369 -- one piece of [itemId] sold for cash, drafted and finalized as a cashier does; the receipt's id.
  Future<String> _sellForCash(String workspaceId, String id, {required String itemId, required String name}) async {
    final line = TillLine(itemId: itemId, name: name, quantity: '1', unit: 'pc');
    final d = await draft(workspaceId, requestId: id, lines: [line]);
    await finalize(workspaceId, requestId: '$id-paid', receiptId: d.receiptId, expectedRevision: d.revision,
        tenders: [TillTender(kind: 'cash', amountMinor: d.totals.grossMinor)]);
    return d.receiptId;
  }

  /// What the till's TSE signed for a sale (#4369): null when the till has none, its outage when it is out of reach.
  Map<String, Object?>? _signedAtTse(String number, DateTime? at, int grossMinor) =>
      tse?.sign(number: number, at: at ?? DateTime.utc(2026, 11, 23, 10, _s.sales), grossMinor: grossMinor,
          currency: currency);

  Future<int> _copy(String workspaceId, {required String requestId, required String receiptId}) async {
    _line();
    return _s.copies.copy(requestId, receiptId, finalized: _s.frozen.containsKey(receiptId));
  }

  Future<CounterReceiptDocument> _receipt(String workspaceId, String receiptId) async {
    _line();
    final frozen = _s.frozen[receiptId];
    if (frozen == null) throw _refused(DkCode.dkl04, 'this receipt is not finalized');
    return CounterReceiptDocument.decode(frozen, note: _s.book[receiptId]?.note ?? '');
  }

  Future<CounterBookReceipt?> _openDraft(String workspaceId) async =>
      _s.book.values.where((r) => r.state == 'draft' && r.lines.isNotEmpty).lastOrNull?.read();

  Future<CounterBook> _readBook(String workspaceId) async {
    final shown = [
      for (final r in _s.book.values)
        if (r.state == 'finalized' || r.tenders.any((t) => t.kind == 'card' && t.state != 'refused')) r.read(),
    ]..sort((a, b) => (b.finalizedAt ?? DateTime.utc(9999)).compareTo(a.finalizedAt ?? DateTime.utc(9999)));
    return CounterBook(shown);
  }
}
