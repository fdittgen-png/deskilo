// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366, #4373 -- the Demo till's tenders and drawer: a card asked, answered and reconciled; a sale completed from its
// card tenders; the offline sales synced into the drawer's session, each request once, a gap reported.
import '../../../codes/dk_code.dart';
import '../demo_promotions.dart' show demoTillPrice;
import '../demo_till_parts.dart';
import 'demo_till_domain.dart';
import 'demo_till_rules.dart';
import 'demo_till_sale.dart';
import 'demo_till_setup.dart';
import 'demo_till_store.dart';

class DemoTillTenders {
  DemoTillTenders(this._t, this._s, this._sale, this._line);

  final DemoTillSetup _t;
  final DemoTillStore _s;
  final DemoTillSale _sale;

  /// Throws while the Demo's connection is down.
  final void Function() _line;

  Future<TillCardAsked> requestCard(
    String workspaceId, {
    required String requestId,
    required String receiptId,
    required int amountMinor,
  }) async {
    final again = _s.replayed[requestId];
    if (again is TillCardAsked) return again;
    final rec = _s.book[receiptId];
    if (rec == null || rec.state != 'draft') {
      throw demoTillRefused(DkCode.dkl04, 'this receipt is not an open draft');
    }
    if (rec.tenders.any((t) => t.state == 'unknown')) {
      throw demoTillRefused(
        DkCode.dkl11,
        'an authorization of this sale is unknown',
      );
    }
    final held = rec.tenders
        .where((t) => t.state == 'requested' || t.state == 'accepted')
        .fold<int>(0, (a, t) => a + t.amountMinor);
    if (held + amountMinor > rec.totals.grossMinor) {
      throw demoTillRefused(DkCode.dkl06, 'tender_sum');
    }
    final tender = CounterBookTender(
      id: 'demo-tender-${++_s.tenderSeq}',
      part: rec.tenders.length + 1,
      kind: 'card',
      amountMinor: amountMinor,
      state: 'requested',
      providerKey: demoCardKey(_s.tenderSeq), // #4896: six symbols to key in, as the server makes them
    );
    rec.tenders.add(tender);
    _s.offered[tender.id] = rec.revision;
    return _s.replayed[requestId] = TillCardAsked(
      tenderId: tender.id,
      providerKey: tender.providerKey,
      amountMinor: amountMinor,
    );
  }

  Future<({String state, String? reconciliation})> resolveCard(
    String workspaceId, {
    required String requestId,
    required String tenderId,
    required String outcome,
    String providerRef = '',
  }) async {
    final again = _s.replayed[requestId];
    if (again is ({String state, String? reconciliation})) return again;
    final (:rec, :at) = _s.tender(tenderId);
    final t = rec.tenders[at];
    if (t.state != 'requested' && t.state != 'unknown') {
      throw demoTillRefused(
        DkCode.dkl11,
        'this authorization is already settled',
      );
    }
    if (t.state == 'unknown' && outcome == 'unknown') {
      throw demoTillRefused(
        DkCode.dkl11,
        'this authorization is already unknown',
      );
    }
    final moved =
        outcome == 'accepted' &&
        (rec.state != 'draft' || rec.revision != _s.offered[tenderId]);
    rec.tenders[at] = demoTenderWith(
      t,
      state: outcome,
      reconciliation: moved ? 'needed' : null,
      providerRef: providerRef,
    );
    final answer = (state: outcome, reconciliation: moved ? 'needed' : null);
    _s.replayed[requestId] = answer;
    return answer;
  }

  Future<void> reconcileTender(
    String workspaceId, {
    required String requestId,
    required String tenderId,
  }) async {
    if (_s.replayed.containsKey(requestId)) return;
    final (:rec, :at) = _s.tender(tenderId);
    if (!rec.tenders[at].needsReconciliation) {
      throw demoTillRefused(
        DkCode.dkl11,
        'this tender does not wait for a reconciliation',
      );
    }
    rec.tenders[at] = demoTenderWith(rec.tenders[at], reconciliation: 'done');
    _s.replayed[requestId] = true;
  }

  Future<String> complete(
    String workspaceId, {
    required String requestId,
    required String receiptId,
    required int expectedRevision,
    required List<String> tenderIds,
  }) async {
    final sold = await _sale.finalize(
      workspaceId,
      requestId: requestId,
      receiptId: receiptId,
      expectedRevision: expectedRevision,
      tenders: [
        for (final id in tenderIds)
          TillTender(kind: 'card', amountMinor: 0, tenderId: id),
      ],
    );
    return sold.number;
  }

  Future<OfflineSyncAnswer> sync(
    String workspaceId, {
    required String sessionId,
    required DateTime offlineSince,
    required List<OfflineSale> sales,
    required int minorDigits,
  }) async {
    _line();
    final rows = _s.offlineRows.putIfAbsent(sessionId, () => []);
    final results = <OfflineSaleResult>[];
    for (final sale in sales) {
      final again = _s.offlineByRequest[sale.requestId];
      if (again != null) {
        results.add(
          OfflineSaleResult(
            seq: again.seq,
            requestId: again.requestId,
            accepted: again.accepted,
            reason: again.reason,
            number: again.number,
            replayed: true,
          ),
        );
        continue;
      }
      // a session already closed takes no new sale, not even a refused one: its counted cash never moves
      if (_t.drawer != null && !_t.drawer!.sessionIsOpen(sessionId)) {
        throw demoTillRefused(DkCode.dkl12, 'open the till first');
      }
      final priced = [
        for (final l in sale.lines) demoTillPrice(l.itemId, demoTillUnstocked),
      ];
      final reason =
          [
            for (var i = 0; i < priced.length; i++)
              if (priced[i] == null)
                'item'
              else if (priced[i] != sale.lines[i].unitMinor)
                'price',
          ].firstOrNull ??
          '';
      final number = reason.isEmpty
          ? 'R-${(++_s.sales).toString().padLeft(5, '0')}'
          : '';
      final result = OfflineSaleResult(
        seq: sale.seq,
        requestId: sale.requestId,
        accepted: reason.isEmpty,
        reason: reason,
        number: number,
        replayed: false,
      );
      _s.offlineByRequest[sale.requestId] = result;
      results.add(result);
      _t.drawer?.recordOfflineSale(
        sessionId,
        cashMinor: reason.isEmpty
            ? sale.totalMinor
            : sale.cashGivenMinor - sale.changeMinor,
        accepted: reason.isEmpty,
        number: number,
      );
      rows.add(
        OfflineSaleRow(
          seq: sale.seq,
          accepted: reason.isEmpty,
          reason: reason,
          number: number,
          totalMinor: reason.isEmpty ? sale.totalMinor : null,
          cashGivenMinor: sale.cashGivenMinor,
          changeMinor: sale.changeMinor,
          occurredAt: sale.occurredAt,
        ),
      );
    }
    return OfflineSyncAnswer(results: results, gaps: demoOfflineGaps(rows));
  }

  Future<OfflineList> list(
    String workspaceId, {
    required String sessionId,
  }) async {
    _line();
    final rows = [...?_s.offlineRows[sessionId]]
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return OfflineList(sales: rows, gaps: demoOfflineGaps(rows));
  }
}
