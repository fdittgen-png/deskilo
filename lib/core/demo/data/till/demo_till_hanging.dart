// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's paid sales without a receipt and the goods to be counted, by the server's rules: a sale whose card paid is
// finished or its card payment recorded as given back, and what the stock did not have waits until it is counted.
import 'package:deskilo/features/money/domain/counter_hanging.dart';
import 'package:deskilo/features/stock/domain/goods_to_count.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart' show StockPlaceConfig;

import '../../../codes/dk_code.dart';
import '../../../data/server_error.dart';
import '../../../failure/app_failure.dart' show Refusal;
import '../demo_till_parts.dart' show demoTillRefused;
import 'demo_till_domain.dart';
import 'demo_till_sale.dart';
import 'demo_till_setup.dart';
import 'demo_till_store.dart';

/// The two ways out of a paid sale at the Demo's till.
class DemoTillHanging implements CounterHangingPort {
  DemoTillHanging(this._t, this._s, this._sale);

  final DemoTillSetup _t;
  final DemoTillStore _s;
  final DemoTillSale _sale;

  /// The card payments of [rec] the terminal accepted and nobody has given back.
  static List<CounterBookTender> _paid(DemoTillReceipt rec) => [
    for (final t in rec.tenders)
      if (t.tenderKind == TenderKind.card && t.tenderState == TenderState.accepted) t,
  ];

  @override
  Future<List<HangingSale>> hanging(String workspaceId) async => [
    for (final rec in _s.book.values)
      if (rec.kind == 'sale' && rec.state == 'draft' && _paid(rec).isNotEmpty) _hanging(workspaceId, rec),
  ];

  HangingSale _hanging(String workspaceId, DemoTillReceipt rec) {
    final paid = _paid(rec).fold<int>(0, (a, t) => a + t.amountMinor);
    Refusal? no;
    try {
      _sale.check(workspaceId, rec.id);
    } on Object catch (e) {
      no = Refusal(code: serverErrorCode(e), message: serverErrorMessage(e), details: serverErrorDetails(e));
    }
    return HangingSale(
      receipt: rec.read(),
      paidMinor: paid,
      leftMinor: rec.totals.grossMinor - paid,
      paidAt: _s.paidAt[rec.id],
      finish: HangingWay(open: no == null, refusal: no),
      giveBack: const HangingWay(open: true),
    );
  }

  @override
  Future<int> giveBack(String workspaceId, {required String requestId, required String receiptId, required String reference, String? approvalId}) async {
    final again = _s.replayed[requestId];
    if (again is int) return again;
    final ref = reference.trim();
    if (ref.isEmpty || ref.length > counterSlipReferenceMaxLength) {
      throw demoTillRefused(DkCode.dkl02, 'the reference on the slip is needed', reason: 'give_back_reference');
    }
    final rec = _s.book[receiptId];
    if (rec == null || rec.state == 'finalized') {
      throw demoTillRefused(DkCode.dkl04, 'this receipt is issued or unknown', reason: 'not_hanging');
    }
    final paid = _paid(rec).fold<int>(0, (a, t) => a + t.amountMinor);
    if (rec.state != 'draft' || paid == 0) {
      throw demoTillRefused(DkCode.dkl11, 'nothing to give back', reason: 'nothing_to_give_back');
    }
    final second = _t.drawer?.second;
    if (second != null && second.wanted(TillSecondPersonAction.refund, paid)) {
      await second.check(
        workspaceId,
        TillSecondPersonAsk(requestId: requestId, action: TillSecondPersonAction.refund, subjectId: receiptId, amountMinor: paid),
        measuredMinor: paid,
        currency: rec.totals.currency,
        reference: ref,
        approvalId: approvalId,
      );
    }
    // an ended draft is no sale: it is neither priced nor finished any more
    rec.state = 'ended';
    _s.drafts.remove(receiptId);
    _s.lines.remove(receiptId);
    _s.tillOf.remove(receiptId);
    _s.replayed[requestId] = paid;
    return paid;
  }
}

/// The goods the Demo's paid sales could not take: each is answered by a count of its article at its place recorded
/// after the sale.
class DemoGoodsToCount implements GoodsToCountPort {
  const DemoGoodsToCount({required this.store, required this.place, required this.counts});

  /// The rows the till wrote down.
  final List<DemoShortGoods> Function() store;

  /// Where the till takes its goods from.
  final StockPlaceConfig? Function() place;

  /// The counts recorded so far, by their ids, for an article.
  final Future<Set<String>> Function(String workspaceId, String itemId) counts;

  @override
  Future<List<GoodsToCount>> goodsToCount(String workspaceId) async {
    final at = place();
    final out = <GoodsToCount>[];
    for (final (i, s) in store().indexed) {
      if ((await counts(workspaceId, s.itemId)).difference(s.countedBefore).isNotEmpty) continue;
      out.add(GoodsToCount(
        id: 'demo-short-$i',
        itemId: s.itemId,
        itemName: s.itemName,
        quantity: s.quantity,
        unit: s.unit,
        reason: at == null ? GoodsToCountReason.noPlace : GoodsToCountReason.notEnough,
        number: s.number,
        soldAt: s.soldAt,
        locationId: at?.id,
        locationName: at == null ? null : (at.name.isEmpty ? at.code : at.name),
      ));
    }
    return out;
  }
}
