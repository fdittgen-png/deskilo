// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the Demo's till: the server's rules of the counter receipt, in memory. A draft prices each line from the
// reference business's shop catalogue (a price on the GROSS basis, half away from zero once per line, the totals the
// sums of the lines); a sale numbers the receipt from a counter of its own and answers the same sale again under the
// same request id. A country that is not ready is a Demo choice: [ready] false answers the server's `unavailable`.
//
// #4184 -- the readiness is the server's registry for the case the Demo's owners declared (no fiscal register
// obligation): France, Germany and Spain are supported with the specification each row rests on, Italy is
// unavailable, and a country the registry does not name has no operation at all. A sale freezes its version-1
// document, read back through the same versioned reader as the server's.
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../jurisdiction/installed_invoice_mentions.dart';
import 'demo_money.dart' show demoCarnetTenItem, demoDayPackItem, demoStudioPassTenId, demoStudioPassTrialId;
import 'demo_promotions.dart';
import 'demo_stock_registry.dart';
import 'demo_till_drawer.dart';
import 'demo_till_lots.dart';
import 'demo_till_parts.dart';
import 'demo_tse_signer.dart';
import 'money/demo_use_catalogue.dart' show DemoUseCatalogue;

/// The server's refusal: its SQLSTATE as the code, its words as the message.
PostgrestException _refused(String code, String message, {String? reason, int? max}) => demoTillRefused(code, message, reason: reason, max: max);


/// The Demo's bag of coffee beans, which the seeded book sells.
const _beansName = 'Coffee beans';

/// The prices, in cents, of Demo items the stock registry does not carry (the variants' T-shirt, the counter's day desk).
const _unstocked = <String, int>{'demo-item-shirt': 1900, 'demo-item-basket': 3900, 'demo-item-apples': 1800,
  demoDayDeskItem: 2500, demoStudioPassTenId: 12000, demoStudioPassTrialId: 1500, // #4578 the studio's passes
  demoCarnetTenItem: 15000, demoDayPackItem: 4000}; // #4718 P4 the space's passes

/// #4185 -- the service the Demo's counter sells: a day at a hot desk, no stock behind it.
@visibleForTesting
const demoDayDeskItem = 'demo-service-day-desk';

/// One registry row of the declared case `none`, as `counter_country_operations` carries it (0893).
typedef _Row = ({String specification, String version, String from, bool supported, String note});

const _supportedOps = ['issue_receipt', 'correct_receipt', 'reconcile_tender'];

const _evidence = {
  'issue_receipt': 'pgTAP 520 (finalize, number once, frozen original) and 521 (totals in 0, 2 and 3 decimals)',
  'correct_receipt': 'pgTAP 522 (a correction is a new receipt citing the original)',
  'reconcile_tender': 'pgTAP 523 (tender states and reconciliation)',
};

/// The rows by the module id of the installed add-on that states the country's law: a country with no installed add-on has
/// no row (the country is the one in the add-on's capability id, `invoice_mentions.IT`).
const _registry = <String, _Row>{
  'fr.invoice_mentions': (
    specification: 'Code général des impôts, annexe II, art. 242 nonies A (mentions des factures)',
    version: '2026-11',
    from: '2013-01-01',
    supported: true,
    note: '',
  ),
  'de.invoice_mentions': (
    specification: 'Umsatzsteuer-Durchführungsverordnung, § 33 (Rechnungen über Kleinbeträge)',
    version: '2026-11',
    from: '2017-01-01',
    supported: true,
    note: '',
  ),
  'es.invoice_mentions': (
    specification: 'Real Decreto 1619/2012, art. 4 y 7 (factura simplificada)',
    version: '2026-11',
    from: '2013-01-01',
    supported: true,
    note: '',
  ),
  'it.invoice_mentions': (
    specification: 'Decreto legislativo 127/2015, art. 2 (memorizzazione e trasmissione telematica dei corrispettivi)',
    version: 'D.Lgs. 127/2015',
    from: '2020-01-01',
    supported: false,
    note:
        "The retail sale in Italy is recorded through the telematic transmission of the day's takings; a receipt of this kind is not that, and no adapter transmits it.",
  ),
};


/// A receipt of the Demo's book, as the server holds it.
class _Rec {
  _Rec({required this.id, required this.kind, required this.lines, required this.totals, this.revision = 1, this.correctsId, this.reason = ''});

  final String id;
  final String kind;
  List<CounterBookLine> lines;
  TillTotals totals;
  int revision;
  String state = 'draft';
  String number = '';
  DateTime? finalizedAt;
  final String? correctsId;
  final String reason;
  String? tillId;

  /// #4583 -- the customer's note the receipt prints; empty for none.
  String note = '';
  String? subjectId; // #4583
  final List<CounterBookTender> tenders = [];
  int refunded = 0;
  final Map<String, int> returned = {};

  CounterBookReceipt read() => CounterBookReceipt(
    id: id,
    kind: kind,
    state: state,
    currency: totals.currency,
    totalMinor: totals.grossMinor,
    taxMinor: totals.taxMinor,
    revision: revision,
    lines: lines,
    tenders: List.unmodifiable(tenders),
    number: number,
    finalizedAt: finalizedAt,
    correctsId: correctsId,
    reason: reason,
    tillId: tillId,
    refundedMinor: refunded,
    returned: {for (final e in returned.entries) e.key: counterQuantityText(e.value)},
  );
}

/// #4436 -- one traced line a sale froze: its receipt, when, and the track IDs it took, as `counter_line_tracks` keeps them.
typedef DemoSoldLine = ({String lineId, String receiptId, String number, DateTime at, List<TillTrack> tracks});

/// #4576 -- a line of a seeded sale: its label, exact quantity and unit, its unit price (minor units) and whether it is goods.
typedef DemoSeededLine = ({String label, String quantity, String unit, int each, bool goods});

class DemoTill with DemoApprovals implements TillPort, TillOfflinePort, CounterBookPort, TillCopyPort, TillLotsSource {
  DemoTill({required this.country, required this.currency, required this.vatPercent, this.ready = true, this.minorDigits = 2,
    this.drawer, this.clock, this.pricing = const DemoTillPricing(), this.tse, this.passes});
  final DemoUseCatalogue Function()? passes; // #4718 P4 -- the passes a finalized sale writes, a correction takes back
  void _withPasses(void Function(DemoUseCatalogue c) f) => switch (passes) { final p? => f(p()), null => null };

  /// #4476 -- the Demo business's discount limit and its cashier's right to change a price.
  @override final DemoTillPricing pricing;

  final String country;

  /// #4369 -- the German till's TSE: it signs each sale, or fails while it is out; null where no TSE signs.
  final DemoTseSigner? tse;
  final String currency;
  final int vatPercent;

  /// False makes every operation unavailable, whatever the registry says.
  final bool ready;
  final int minorDigits;

  /// The cash drawer of this business: with its sessions on, a sale needs an open session on its till, and a cash sale
  /// goes into it.
  final DemoTillDrawer? drawer;
  final Map<String, String> _tillOf = {};

  /// The Demo's clock, stamping a sale; without it a sale is not kept for the trace.
  final DateTime Function()? clock;
  @override
  TillLotsPort get lotsPort => DemoTillLots(clock: clock); // #4366 -- the lots it sells from (demo_till_lots.dart)

  final List<DemoSoldLine> _soldLines = [];

  /// The traced lines sold so far, oldest first: what the trace finds from a track ID (#4436).
  List<DemoSoldLine> get soldLines => List.unmodifiable(_soldLines);

  /// #4373 -- the Demo's connection: while it is down every call to the server gets no answer at all, as when the line is lost.
  bool connected = true;

  void _line() {
    if (!connected) throw StateError('no connection');
  }

  int _revision = 0;
  int _sales = 0;
  int _tenderSeq = 0;
  final Map<String, TillDraft> _drafts = {};
  final Map<String, List<Map<String, Object?>>> _frozenLines = {};
  final Map<String, TillSold> _done = {};
  final Map<String, TillDraft> _answered = {};
  final Map<String, Map<String, Object?>> _frozen = {};

  _Row? get _row {
    for (final addOn in installedInvoiceMentions) {
      if (addOn.descriptor.capabilityId == 'invoice_mentions.$country') return _registry[addOn.descriptor.moduleId];
    }
    return null;
  }

  bool get _supported => ready && (_row?.supported ?? false);

  /// The basket each open draft priced: what its sale takes.
  final Map<String, List<TillLine>> _lines = {};
  final Map<String, Object?> _replayed = {};

  /// #4372 -- the tags of the pieces taken back at the counter: a piece comes back once.
  final Set<String> _piecesBack = {};
  final Map<String, _Rec> _book = {};

  @override
  Future<TillReadiness> readiness(String workspaceId) async {
    _line();
    final row = _row;
    if (row == null) return TillReadiness(country: country, fiscalObligation: 'none', ready: false, operations: const []);
    final ok = ready && row.supported;
    return TillReadiness(
      country: country,
      fiscalObligation: 'none',
      ready: ok,
      operations: [
        for (final op in _supportedOps)
          TillOperation(
            operation: op,
            outcome: ok ? 'supported' : 'unavailable',
            reason: ok ? '' : 'unavailable',
            note: row.note,
            specification: row.specification,
            specificationVersion: row.version,
            effectiveFrom: row.from,
            adapter: row.supported ? 'counter_receipt_v1' : '',
            evidence: row.supported ? _evidence[op]! : 'tests: pgTAP 519 (the registry says unavailable)',
          ),
      ],
    );
  }

  int _tax(int gross) => gross - (gross * 100 / (100 + vatPercent)).round();

  @override
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines, String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) async {
    final tillId = header.tillId;
    _line();
    final replay = _answered[requestId];
    if (replay != null) return replay;
    if (tillId != null && drawer != null && !drawer!.hasOpenSession(tillId)) {
      throw _refused(DkCode.dkl12, 'open the till first', reason: 'till_open_first');
    }
    final id = receiptId ?? 'demo-receipt-${_drafts.length + _book.length + _sales + 1}';
    final known = _drafts[id];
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
    final draft = TillDraft(receiptId: id, revision: demoDrafted(id, ++_revision), totals: totals, lines: priced, issueReceipt: _supported ? 'supported' : 'unavailable', note: header.note.trim());
    final rec = _book[id] ??= _Rec(id: id, kind: 'sale', lines: booked, totals: totals);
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
    _drafts[id] = draft;
    if (tillId != null) _tillOf[id] = tillId;
    _lines[id] = lines;
    _frozenLines[id] = frozen;
    _answered[requestId] = draft;
    return draft;
  }

  /// A line as the server freezes it: the `commercial` v1 facts, amounts as decimal strings of minor units.
  /// [unit] (minor units of one inventory unit) times [quantity] (an exact decimal text), half away from zero.
  int _times(int unit, String quantity) => (unit * counterQuantityUnits(quantity) / counterQuantityUnits('1')).round();


  ({_Rec rec, int at}) _tender(String tenderId) {
    for (final r in _book.values) {
      final at = r.tenders.indexWhere((t) => t.id == tenderId);
      if (at >= 0) return (rec: r, at: at);
    }
    throw _refused(DkCode.dkl04, 'not a card tender of this business');
  }

  String _number() => 'R-${(++_sales).toString().padLeft(5, '0')}';

  @override
  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<TillTender> tenders}) async {
    _line();
    final again = _done[requestId];
    if (again != null) return again;
    final draft = _drafts[receiptId];
    if (!_supported) throw _refused(DkCode.dkl01, 'the country operation is not supported');
    final rec = _book[receiptId];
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
    _withPasses((c) => c.soldAtTill(workspaceId, rec.subjectId, demoTillUnits(receiptId, _lines[receiptId])));
    for (final t in tenders) {
      if (t.tenderId == null) {
        rec.tenders.add(CounterBookTender(id: 'demo-tender-${++_tenderSeq}', part: rec.tenders.length + 1, kind: t.kind, amountMinor: t.amountMinor, state: 'accepted'));
      }
    }
    final traced = [
      for (final (i, l) in (_lines[receiptId] ?? const <TillLine>[]).indexed)
        if (l.lot?.code ?? demoTracedLots[l.itemId] case final lot?)
          TillSoldLine(
            lineNo: i + 1,
            tracks: [
              TillTrack(kind: 'lot', code: lot, quantity: l.quantity),
              for (final tag in [...l.pieces]..sort()) TillTrack(kind: 'piece', code: tag),
            ],
          ),
    ];
    final sold = TillSold(receiptId: receiptId, number: _number(), totals: draft.totals, lines: traced);
    final at = clock?.call();
    if (at != null) {
      for (final l in traced) {
        _soldLines.add((lineId: '$receiptId-line-${l.lineNo}', receiptId: receiptId, number: sold.number, at: at, tracks: l.tracks));
      }
    }
    _lines.remove(receiptId);
    final row = _row!;
    final t = draft.totals;
    _frozen[receiptId] = {
      'version': 1,
      'number': sold.number,
      'currency': currency,
      'price_basis': 'gross',
      'lines': _frozenLines.remove(receiptId),
      'totals': {'net_minor': '${t.netMinor}', 'tax_minor': '${t.taxMinor}', 'gross_minor': '${t.grossMinor}', 'currency': currency},
      'tax_breakdown': [
        {'percent': vatPercent, 'category': 'S', 'gross_minor': '${t.grossMinor}', 'net_minor': '${t.netMinor}', 'tax_minor': '${t.taxMinor}'},
      ],
      'source': {'kind': 'counter', 'ref': ''},
      'financial_subject_id': _book[receiptId]?.subjectId,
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
      ..finalizedAt = DateTime.utc(2026, 11, 23, 10, _sales);
    _drafts.remove(receiptId);
    final till = _tillOf.remove(receiptId);
    if (till != null) drawer?.recordCashSale(till, tenders.where((t) => t.kind == 'cash').fold(0, (a, t) => a + t.amountMinor), number: sold.number);
    return _done[requestId] = sold;
  }

  /// #4369 -- one piece of [itemId] sold for cash, drafted and finalized as a cashier does; the receipt's id.
  Future<String> sellForCash(String workspaceId, String id, {required String itemId, required String name}) async {
    final line = TillLine(itemId: itemId, name: name, quantity: '1', unit: 'pc');
    final d = await draft(workspaceId, requestId: id, lines: [line]);
    await finalize(workspaceId, requestId: '$id-paid', receiptId: d.receiptId, expectedRevision: d.revision,
        tenders: [TillTender(kind: 'cash', amountMinor: d.totals.grossMinor)]);
    return d.receiptId;
  }

  /// #4611 -- the whole of the sale [receiptId] taken back, as the cashier corrects it.
  Future<String> takeBackWhole(String workspaceId, String id, String receiptId, {required String reason}) =>
      correct(workspaceId, requestId: id, originalId: receiptId, reason: reason,
      lines: [for (final l in _book[receiptId]!.lines) CounterBookQuantity(lineId: l.id, quantity: l.quantity)]);

  /// What the till's TSE signed for a sale (#4369): null when the till has none, its outage when it is out of reach.
  Map<String, Object?>? _signedAtTse(String number, DateTime? at, int grossMinor) =>
      tse?.sign(number: number, at: at ?? DateTime.utc(2026, 11, 23, 10, _sales), grossMinor: grossMinor,
          currency: currency);

  // #4373 -- the offline sales: the server's rules in memory (cash only, an item's price as it is now, each request once, a gap reported).
  final Map<String, OfflineSaleResult> _offlineByRequest = {};
  final Map<String, List<OfflineSaleRow>> _offlineRows = {};

  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince, required List<OfflineSale> sales, required int minorDigits}) async {
    _line();
    final rows = _offlineRows.putIfAbsent(sessionId, () => []);
    final results = <OfflineSaleResult>[];
    for (final sale in sales) {
      final again = _offlineByRequest[sale.requestId];
      if (again != null) {
        results.add(OfflineSaleResult(seq: again.seq, requestId: again.requestId, accepted: again.accepted, reason: again.reason, number: again.number, replayed: true));
        continue;
      }
      // a session already closed takes no new sale, not even a refused one: its counted cash never moves
      if (drawer != null && !drawer!.sessionIsOpen(sessionId)) throw _refused(DkCode.dkl12, 'open the till first');
      final priced = [for (final l in sale.lines) demoTillPrice(l.itemId, _unstocked)];
      final reason = [for (var i = 0; i < priced.length; i++) if (priced[i] == null) 'item' else if (priced[i] != sale.lines[i].unitMinor) 'price'].firstOrNull ?? '';
      final number = reason.isEmpty ? 'R-${(++_sales).toString().padLeft(5, '0')}' : '';
      final result = OfflineSaleResult(seq: sale.seq, requestId: sale.requestId, accepted: reason.isEmpty, reason: reason, number: number, replayed: false);
      _offlineByRequest[sale.requestId] = result;
      results.add(result);
      drawer?.recordOfflineSale(sessionId, cashMinor: reason.isEmpty ? sale.totalMinor : sale.cashGivenMinor - sale.changeMinor, accepted: reason.isEmpty, number: number);
      rows.add(OfflineSaleRow(
        seq: sale.seq, accepted: reason.isEmpty, reason: reason, number: number, totalMinor: reason.isEmpty ? sale.totalMinor : null,
        cashGivenMinor: sale.cashGivenMinor, changeMinor: sale.changeMinor, occurredAt: sale.occurredAt,
      ));
    }
    return OfflineSyncAnswer(results: results, gaps: demoOfflineGaps(rows));
  }

  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async {
    _line();
    final rows = [...?_offlineRows[sessionId]]..sort((a, b) => a.seq.compareTo(b.seq));
    return OfflineList(sales: rows, gaps: demoOfflineGaps(rows));
  }

  final _copies = DemoTillCopies();

  @override
  Future<int> copy(String workspaceId, {required String requestId, required String receiptId}) async {
    _line();
    return _copies.copy(requestId, receiptId, finalized: _frozen.containsKey(receiptId));
  }

  @override
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId) async {
    _line();
    final frozen = _frozen[receiptId];
    if (frozen == null) throw _refused(DkCode.dkl04, 'this receipt is not finalized');
    return CounterReceiptDocument.decode(frozen, note: _book[receiptId]?.note ?? '');
  }

  @override
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId, required int amountMinor}) async {
    final again = _replayed[requestId];
    if (again is TillCardAsked) return again;
    final rec = _book[receiptId];
    if (rec == null || rec.state != 'draft') throw _refused(DkCode.dkl04, 'this receipt is not an open draft');
    if (rec.tenders.any((t) => t.state == 'unknown')) throw _refused(DkCode.dkl11, 'an authorization of this sale is unknown');
    final held = rec.tenders.where((t) => t.state == 'requested' || t.state == 'accepted').fold<int>(0, (a, t) => a + t.amountMinor);
    if (held + amountMinor > rec.totals.grossMinor) throw _refused(DkCode.dkl06, 'tender_sum');
    final tender = CounterBookTender(
      id: 'demo-tender-${++_tenderSeq}',
      part: rec.tenders.length + 1,
      kind: 'card',
      amountMinor: amountMinor,
      state: 'requested',
      providerKey: 'dk-$requestId',
    );
    rec.tenders.add(tender);
    _offered[tender.id] = rec.revision;
    return _replayed[requestId] = TillCardAsked(tenderId: tender.id, providerKey: tender.providerKey, amountMinor: amountMinor);
  }

  /// The revision each card authorization was asked for.
  final Map<String, int> _offered = {};

  @override
  Future<({String state, String? reconciliation})> resolveCard(String workspaceId, {required String requestId, required String tenderId, required String outcome, String providerRef = ''}) async {
    final again = _replayed[requestId];
    if (again is ({String state, String? reconciliation})) return again;
    final (:rec, :at) = _tender(tenderId);
    final t = rec.tenders[at];
    if (t.state != 'requested' && t.state != 'unknown') throw _refused(DkCode.dkl11, 'this authorization is already settled');
    if (t.state == 'unknown' && outcome == 'unknown') throw _refused(DkCode.dkl11, 'this authorization is already unknown');
    final moved = outcome == 'accepted' && (rec.state != 'draft' || rec.revision != _offered[tenderId]);
    rec.tenders[at] = demoTenderWith(t, state: outcome, reconciliation: moved ? 'needed' : null, providerRef: providerRef);
    final answer = (state: outcome, reconciliation: moved ? 'needed' : null);
    _replayed[requestId] = answer;
    return answer;
  }

  // ── the book ──

  @override
  Future<CounterBookReceipt?> openDraft(String workspaceId) async =>
      _book.values.where((r) => r.state == 'draft' && r.lines.isNotEmpty).lastOrNull?.read();

  @override
  Future<CounterBook> book(String workspaceId) async {
    final shown = [
      for (final r in _book.values)
        if (r.state == 'finalized' || r.tenders.any((t) => t.kind == 'card' && t.state != 'refused')) r.read(),
    ]..sort((a, b) => (b.finalizedAt ?? DateTime.utc(9999)).compareTo(a.finalizedAt ?? DateTime.utc(9999)));
    return CounterBook(shown);
  }

  @override
  Future<String> correct(String workspaceId, {required String requestId, required String originalId, required List<CounterBookQuantity> lines, required String reason}) async {
    final again = _replayed[requestId];
    if (again is String) return again;
    final orig = _book[originalId];
    if (orig == null || orig.state != 'finalized' || orig.kind != 'sale') throw _refused(DkCode.dkl04, 'only a finalized sale is corrected');
    final view = CounterBook([for (final r in _book.values) r.read()]);
    final made = <CounterBookLine>[];
    var gross = 0;
    var tax = 0;
    for (final q in lines) {
      final line = orig.lines.where((l) => l.id == q.lineId).firstOrNull;
      if (line == null || made.any((m) => m.correctsLineId == line.id)) throw _refused(DkCode.dkl08, '{"reason":"line_unknown"}');
      final units = counterQuantityUnits(q.quantity);
      final left = counterQuantityUnits(view.leftOf(line));
      if (units <= 0) throw _refused(DkCode.dkl08, '{"reason":"quantity"}');
      if (units > left) throw _refused(DkCode.dkl08, '{"reason":"beyond_original","left":"${counterQuantityText(left)}"}');
      final credited = _credited(line.id);
      final amount = units == left ? line.grossMinor - credited : (line.grossMinor * units / counterQuantityUnits(line.quantity)).round();
      gross += amount;
      tax += _tax(amount);
      made.add(CounterBookLine(
        id: 'demo-correction-${_book.length + 1}-line-${made.length + 1}',
        lineNo: made.length + 1,
        label: line.label,
        quantity: counterQuantityText(units),
        unit: line.unit,
        grossMinor: amount,
        goods: line.goods,
        correctsLineId: line.id,
      ));
    }
    if (made.isEmpty || gross <= 0) throw _refused(DkCode.dkl08, '{"reason":"empty"}');
    _withPasses((c) => c.correctedAtTill([
      for (final m in made) (lineId: m.correctsLineId!, itemId: '', units: demoTillWhole(m.quantity)),
    ]));
    final rec = _Rec(
      id: 'demo-correction-${_book.length + 1}',
      kind: 'correction',
      lines: made,
      totals: TillTotals(netMinor: gross - tax, taxMinor: tax, grossMinor: gross, currency: orig.totals.currency),
      correctsId: orig.id,
      reason: reason,
    )
      ..state = 'finalized'
      ..number = _number()
      ..finalizedAt = DateTime.utc(2026, 11, 23, 10, _sales);
    _book[rec.id] = rec;
    final sold = _frozen[orig.id];
    if (tse != null && sold != null) _frozen[rec.id] = _correctionFrozen(sold, orig, rec); // #4611
    return _replayed[requestId] = rec.number;
  }

  /// #4611 -- a German till's correction is frozen with what its TSE signed, the amounts it credits negative, as the
  /// server's correction is: the sale's document with the correction's lines, totals and the original it cites.
  Map<String, Object?> _correctionFrozen(Map<String, Object?> sold, _Rec orig, _Rec rec) {
    final t = rec.totals;
    final amounts = {'net_minor': '${t.netMinor}', 'tax_minor': '${t.taxMinor}', 'gross_minor': '${t.grossMinor}'};
    return {
      ...sold,
      'number': rec.number,
      'lines': [
        for (final l in rec.lines)
          demoTillFrozenLine(TillLine(itemId: '', name: l.label, quantity: l.quantity, unit: l.unit), l.grossMinor,
              _tax(l.grossMinor), vatPercent: vatPercent, currency: currency),
      ],
      'totals': {...amounts, 'currency': currency},
      'tax_breakdown': [
        {'percent': vatPercent, 'category': 'S', ...amounts},
      ],
      'corrects': {'receipt_id': orig.id, 'number': orig.number, 'reason': rec.reason},
      'tse': tse!.sign(number: rec.number, at: DateTime.utc(2026, 11, 23, 10, _sales), grossMinor: -t.grossMinor,
          currency: currency),
    };
  }

  /// What the finalized corrections of [lineId] already credit.
  int _credited(String lineId) => [
    for (final r in _book.values)
      if (r.kind == 'correction')
        for (final l in r.lines)
          if (l.correctsLineId == lineId) l.grossMinor,
  ].fold(0, (a, b) => a + b);

  _Rec _correction(String id) {
    final rec = _book[id];
    if (rec == null || rec.kind != 'correction' || rec.state != 'finalized') throw _refused(DkCode.dkl04, 'this follows a finalized correction');
    return rec;
  }

  @override
  Future<void> refund(String workspaceId, {required String requestId, required String correctionId, required List<CounterRefundPart> parts}) async {
    if (_replayed.containsKey(requestId)) return;
    final rec = _correction(correctionId);
    final sum = parts.fold<int>(0, (a, p) => a + p.amountMinor);
    if (parts.any((p) => p.amountMinor <= 0 || (p.kind != 'cash' && p.kind != 'other'))) throw _refused(DkCode.dkl06, 'refund_part');
    if (rec.refunded + sum > rec.totals.grossMinor) throw _refused(DkCode.dkl08, '{"reason":"refund_beyond"}');
    rec.refunded += sum;
    _replayed[requestId] = true;
  }

  @override
  Future<void> returnGoods(String workspaceId, {required String requestId, required String correctionId, required List<CounterBookQuantity> lines}) async {
    if (_replayed.containsKey(requestId)) return;
    final rec = _correction(correctionId);
    final moves = <String, int>{};
    final back = <String>{};
    for (final q in lines) {
      final line = rec.lines.where((l) => l.id == q.lineId && l.goods).firstOrNull;
      if (line == null || moves.containsKey(line.id)) throw _refused(DkCode.dkl08, '{"reason":"line_unknown"}');
      final units = counterQuantityUnits(q.quantity);
      if (units <= 0 || units > counterQuantityUnits(line.quantity) - (rec.returned[line.id] ?? 0)) {
        throw _refused(DkCode.dkl08, '{"reason":"return_beyond"}');
      }
      // #4372 -- a line that sold pieces takes back the pieces named: each one it sold and still out, as many as come
      // back
      final sale = _book[rec.correctsId]?.lines.where((o) => o.id == line.correctsLineId).firstOrNull;
      final sold = sale?.pieces ?? const <String>[];
      if (sold.isNotEmpty && q.pieces.isEmpty) throw _refused(DkCode.dkg25, 'name the pieces that come back');
      for (final t in q.pieces) {
        if (!sold.contains(t) || _piecesBack.contains(t) || !back.add(t)) {
          throw _refused(DkCode.dkl08, '{"reason":"piece","tag":"$t"}');
        }
      }
      if (q.pieces.isNotEmpty && counterQuantityUnits('${q.pieces.length}') != units) {
        throw _refused(DkCode.dkl08, '{"reason":"piece"}');
      }
      moves[line.id] = units;
    }
    for (final e in moves.entries) {
      rec.returned[e.key] = (rec.returned[e.key] ?? 0) + e.value;
    }
    _piecesBack.addAll(back);
    _replayed[requestId] = true;
  }

  @override
  Future<void> resolveTender(String workspaceId, {required String requestId, required String tenderId, required String outcome, required String providerRef}) =>
      resolveCard(workspaceId, requestId: requestId, tenderId: tenderId, outcome: outcome, providerRef: providerRef);

  @override
  Future<void> reconcileTender(String workspaceId, {required String requestId, required String tenderId}) async {
    if (_replayed.containsKey(requestId)) return;
    final (:rec, :at) = _tender(tenderId);
    if (!rec.tenders[at].needsReconciliation) throw _refused(DkCode.dkl11, 'this tender does not wait for a reconciliation');
    rec.tenders[at] = demoTenderWith(rec.tenders[at], reconciliation: 'done');
    _replayed[requestId] = true;
  }

  @override
  Future<String> complete(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<String> tenderIds}) async {
    final sold = await finalize(
      workspaceId,
      requestId: requestId,
      receiptId: receiptId,
      expectedRevision: expectedRevision,
      tenders: [for (final id in tenderIds) TillTender(kind: 'card', amountMinor: 0, tenderId: id)],
    );
    return sold.number;
  }

  /// #4367 -- a sale finalized on [tillId] at [at], in the book and the drawer's session (demo_till_saturday): paid in
  /// cash, or (#4576, [card]) by a card whose answer was lost and then read back from the terminal's journal. Each line is
  /// priced as a drafted one is: its unit price times its exact quantity.
  void seedSale(String id, String tillId, DateTime at, List<DemoSeededLine> sold, {bool card = false}) {
    final lines = [
      for (final (no, l) in sold.indexed)
        CounterBookLine(
          id: '$id-line-${no + 1}',
          lineNo: no + 1,
          label: l.label,
          quantity: l.quantity,
          unit: l.unit,
          grossMinor: _times(l.each, l.quantity),
          goods: l.goods,
        ),
    ];
    final gross = lines.fold(0, (a, l) => a + l.grossMinor);
    final tax = _tax(gross);
    final totals = TillTotals(netMinor: gross - tax, taxMinor: tax, grossMinor: gross, currency: currency);
    final sale = _Rec(id: id, kind: 'sale', lines: lines, totals: totals)..state = 'finalized'..number = _number()
      ..tillId = tillId..finalizedAt = at;
    final tender = 'demo-tender-${++_tenderSeq}';
    sale.tenders.add(card
        ? CounterBookTender(
            id: tender,
            part: 1,
            kind: 'card',
            amountMinor: gross,
            state: 'accepted',
            providerKey: 'dk-$tender',
            providerRef: 'journal-$tender',
          )
        : CounterBookTender(id: tender, part: 1, kind: 'cash', amountMinor: gross, state: 'accepted'));
    _book[id] = sale;
    (card ? drawer?.recordCardSale : drawer?.recordCashSale)?.call(tillId, gross, number: sale.number);
  }

  /// The Demo's book as a visitor finds it: two oat milks and a bag of beans sold for cash, and a bag of beans whose
  /// card answer was lost at the terminal, waiting for the terminal's journal to be read.
  /// Opens the book with one cash sale and one sale whose card answer was lost.
  void seed() {
    TillTotals totals(int gross) => TillTotals(netMinor: gross - _tax(gross), taxMinor: _tax(gross), grossMinor: gross, currency: currency);
    CounterBookLine line(String receipt, int no, String label, String quantity, String unit, int gross) =>
        CounterBookLine(id: '$receipt-line-$no', lineNo: no, label: label, quantity: quantity, unit: unit, grossMinor: gross, goods: true);
    final milk = DemoStockRegistry.catalogue['demo-item-milk']!.$2;
    final beans = DemoStockRegistry.catalogue['demo-item-beans']!.$2;
    const sold = 'demo-receipt-seed-1';
    final cash = _Rec(id: sold, kind: 'sale', lines: [line(sold, 1, 'Oat milk', '2', 'l', 2 * milk), line(sold, 2, _beansName, '1', 'kg', beans)], totals: totals(2 * milk + beans))
      ..state = 'finalized'
      ..number = _number()
      ..finalizedAt = DateTime.utc(2026, 11, 23, 9);
    cash.tenders.add(CounterBookTender(id: 'demo-tender-${++_tenderSeq}', part: 1, kind: 'cash', amountMinor: 2 * milk + beans, state: 'accepted'));
    _book[sold] = cash;
    const open = 'demo-receipt-seed-2';
    final waiting = _Rec(id: open, kind: 'sale', lines: [line(open, 1, _beansName, '1', 'kg', beans)], totals: totals(beans), revision: ++_revision);
    final card = CounterBookTender(
      id: 'demo-tender-${++_tenderSeq}',
      part: 1,
      kind: 'card',
      amountMinor: beans,
      state: 'unknown',
      providerKey: 'dk-demo-terminal-0001',
    );
    waiting.tenders.add(card);
    _offered[card.id] = waiting.revision;
    _book[open] = waiting;
    _drafts[open] = TillDraft(
      receiptId: open,
      revision: waiting.revision,
      totals: waiting.totals,
      lines: [TillPricedLine(label: _beansName, grossMinor: beans, quantity: '1')],
      issueReceipt: 'supported',
    );
  }

  /// #4372 -- the shop's tagged pieces at the counter: two gift baskets sold by their tags, one corrected and taken
  /// back by its tag; the other is still the customer's.
  void seedGiftBaskets() {
    final each = _unstocked['demo-item-basket']!;
    TillTotals totals(int gross) =>
        TillTotals(netMinor: gross - _tax(gross), taxMinor: _tax(gross), grossMinor: gross, currency: currency);
    CounterBookLine line(String id, String quantity, int gross, {List<String> pieces = const [], String? corrects}) =>
        CounterBookLine(id: id, lineNo: 1, label: _basketName, quantity: quantity, unit: 'piece', grossMinor: gross,
            goods: true, pieces: pieces, correctsLineId: corrects);
    const sold = 'demo-receipt-baskets';
    final sale = _Rec(id: sold, kind: 'sale', totals: totals(2 * each),
        lines: [line('$sold-line-1', '2', 2 * each, pieces: _giftBasketTags.take(2).toList())])
      ..state = 'finalized'
      ..number = _number()
      ..finalizedAt = DateTime.utc(2026, 11, 23, 11);
    final tender = ++_tenderSeq;
    sale.tenders.add(
        CounterBookTender(id: 'demo-tender-$tender', part: 1, kind: 'cash', amountMinor: 2 * each, state: 'accepted'));
    _book[sold] = sale;
    const back = 'demo-correction-baskets';
    final correction = _Rec(id: back, kind: 'correction', correctsId: sold, reason: 'Gift basket brought back',
        totals: totals(each), lines: [line('$back-line-1', '1', each, corrects: '$sold-line-1')])
      ..state = 'finalized'
      ..number = _number()
      ..finalizedAt = DateTime.utc(2026, 11, 23, 12);
    correction.returned['$back-line-1'] = counterQuantityUnits('1');
    _book[back] = correction;
    _piecesBack.add(_giftBasketTags.first);
  }
}

/// #4372 -- the Demo's gift basket and the tags of its pieces, as the stock binds them (`DemoStockTags`).
const _basketName = 'Gift basket';
const _giftBasketTags = [
  'E2801160600002054AF3E000',
  'E2801160600002054AF3E001',
  'E2801160600002054AF3E002',
];
