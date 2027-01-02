// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366, #4372, #4611 -- a correction at the Demo's till: a new receipt citing the sale, its lines credited up to
// what is left of the original, the passes it sold taken back, a German till's correction frozen with its TSE; its
// money refunded and its goods (and tagged pieces) taken back.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../codes/dk_code.dart';
import '../demo_till_parts.dart';
import 'demo_till_domain.dart';
import 'demo_till_finalize.dart';
import 'demo_till_goods.dart';
import 'demo_till_passes.dart';
import 'demo_till_rules.dart' show demoTillTax;
import 'demo_till_setup.dart';
import 'demo_till_store.dart';

class DemoTillCorrection {
  DemoTillCorrection(this._t, this._s, this._passes, this._goods);

  final DemoTillSetup _t;
  final DemoTillStore _s;
  final DemoTillPasses _passes;

  /// The business's stock ledger, which what comes back goes into; null where the business keeps none.
  final DemoCounterGoods? Function() _goods;

  /// #4611 -- the whole of the sale [receiptId] taken back, as the cashier corrects it.
  Future<String> takeBackWhole(
    String workspaceId,
    String id,
    String receiptId, {
    required String reason,
  }) => correct(
    workspaceId,
    requestId: id,
    originalId: receiptId,
    reason: reason,
    lines: [
      for (final l in _s.book[receiptId]!.lines)
        CounterBookQuantity(lineId: l.id, quantity: l.quantity),
    ],
  );

  Future<String> correct(
    String workspaceId, {
    required String requestId,
    required String originalId,
    required List<CounterBookQuantity> lines,
    required String reason,
  }) async {
    final again = _s.replayed[requestId];
    if (again is String) return again;
    final orig = _s.book[originalId];
    if (orig == null || orig.state != 'finalized' || orig.kind != 'sale') {
      throw demoTillRefused(DkCode.dkl04, 'only a finalized sale is corrected');
    }
    final view = CounterBook([for (final r in _s.book.values) r.read()]);
    final made = <CounterBookLine>[];
    var gross = 0;
    var tax = 0;
    for (final q in lines) {
      final line = orig.lines.where((l) => l.id == q.lineId).firstOrNull;
      if (line == null || made.any((m) => m.correctsLineId == line.id)) {
        throw demoTillRefused(DkCode.dkl08, '{"reason":"line_unknown"}');
      }
      final units = counterQuantityUnits(q.quantity);
      final left = counterQuantityUnits(view.leftOf(line));
      if (units <= 0) {
        throw demoTillRefused(DkCode.dkl08, '{"reason":"quantity"}');
      }
      if (units > left) {
        throw demoTillRefused(
          DkCode.dkl08,
          '{"reason":"beyond_original","left":"${counterQuantityText(left)}"}',
        );
      }
      final credited = _s.credited(line.id);
      final amount = units == left
          ? line.grossMinor - credited
          : (line.grossMinor * units / counterQuantityUnits(line.quantity))
                .round();
      // #4819 -- credited at the rate the line was sold at
      final rate = _s.lineRates[line.id] ?? _t.vatPercent;
      final madeId = 'demo-correction-${_s.book.length + 1}-line-${made.length + 1}';
      _s.lineRates[madeId] = rate;
      gross += amount;
      tax += demoTillTax(amount, rate);
      made.add(
        CounterBookLine(
          id: madeId,
          lineNo: made.length + 1,
          label: line.label,
          quantity: counterQuantityText(units),
          unit: line.unit,
          grossMinor: amount,
          goods: line.goods,
          correctsLineId: line.id,
        ),
      );
    }
    if (made.isEmpty || gross <= 0) {
      throw demoTillRefused(DkCode.dkl08, '{"reason":"empty"}');
    }
    _passes.corrected(made);
    final rec =
        DemoTillReceipt(
            id: 'demo-correction-${_s.book.length + 1}',
            kind: 'correction',
            lines: made,
            totals: TillTotals(
              netMinor: gross - tax,
              taxMinor: tax,
              grossMinor: gross,
              currency: orig.totals.currency,
            ),
            correctsId: orig.id,
            reason: reason,
          );
    _s.finalize(
      _t,
      rec,
      at: demoTillStamp(_t.clock, 10, _s.sales),
      corrects: orig,
    );
    _s.book[rec.id] = rec;
    // #4867 -- the correction is in the day of the till the sale was made on
    if (_s.soldOn[orig.id] case final till?) {
      _s.soldOn[rec.id] = till;
      _t.drawer?.recordCorrection(till, gross, number: rec.number);
    }
    return _s.replayed[requestId] = rec.number;
  }

  Future<void> refund(
    String workspaceId, {
    required String requestId,
    required String correctionId,
    required List<CounterRefundPart> parts,
    String? approvalId,
  }) async {
    if (_s.replayed.containsKey(requestId)) return;
    final rec = _s.correction(correctionId);
    final sum = parts.fold<int>(0, (a, p) => a + p.amountMinor);
    if (parts.any(
      (p) => p.amountMinor <= 0 || !const {'cash', 'meal_voucher', 'other'}.contains(p.kind),
    )) {
      throw demoTillRefused(DkCode.dkl06, 'refund_part');
    }
    if (rec.refunded + sum > rec.totals.grossMinor) {
      throw demoTillRefused(DkCode.dkl08, '{"reason":"refund_beyond"}');
    }
    final toVoucher = _requireVouchers(rec, parts);
    final second = _t.drawer?.second;
    final givenBack = _s.book.values
        .where((r) => r.correctsId == rec.correctsId)
        .fold(sum, (a, r) => a + r.refunded);
    if (second != null && second.wanted(TillSecondPersonAction.refund, givenBack)) {
      await second.check(
        workspaceId,
        TillSecondPersonAsk(
          requestId: requestId,
          action: TillSecondPersonAction.refund,
          subjectId: rec.id,
          amountMinor: sum,
        ),
        measuredMinor: givenBack,
        currency: _t.currency,
        reference: rec.number,
        approvalId: approvalId,
      );
    }
    rec
      ..refunded += sum
      ..refundedVoucher += toVoucher;
    // #4868 -- the money given back leaves that till: cash out of its drawer
    if (_s.soldOn[rec.id] case final till?) {
      for (final p in parts) {
        _t.drawer?.recordRefund(till, p.kind, p.amountMinor);
      }
    }
    _s.replayed[requestId] = true;
  }

  /// What of [parts] goes back to the vouchers of the sale [rec] corrects; refused where more goes back one way than was paid
  /// that way.
  int _requireVouchers(DemoTillReceipt rec, List<CounterRefundPart> parts) {
    final sale = _s.book[rec.correctsId];
    final paid = [
      for (final t in sale?.tenders ?? const <CounterBookTender>[])
        if (t.tenderKind == TenderKind.mealVoucher && t.settles) t.amountMinor,
    ].fold(0, (a, m) => a + m);
    final now = parts.where((p) => p.kind == TenderKind.mealVoucher.wire).fold(0, (a, p) => a + p.amountMinor);
    if (sale == null || (paid == 0 && now == 0)) return now;
    final all = _s.book.values.where((r) => r.correctsId == sale.id);
    final back = all.fold(0, (a, r) => a + r.refundedVoucher);
    final backOther = all.fold(0, (a, r) => a + r.refunded) - back;
    final nowOther = parts.fold(0, (a, p) => a + p.amountMinor) - now;
    if (back + now > paid) {
      throw demoTillRefused(DkCode.dkl08, 'more goes back to the vouchers than they paid', reason: 'refund_voucher');
    }
    if (backOther + nowOther > sale.totals.grossMinor - paid) {
      throw demoTillRefused(
        DkCode.dkl08,
        'what a voucher paid goes back to the voucher',
        reason: 'refund_voucher_first',
      );
    }
    return now;
  }

  Future<void> returnGoods(
    String workspaceId, {
    required String requestId,
    required String correctionId,
    required List<CounterBookQuantity> lines,
  }) async {
    if (_s.replayed.containsKey(requestId)) return;
    final rec = _s.correction(correctionId);
    final moves = <String, int>{};
    final back = <String>{};
    for (final q in lines) {
      final line = rec.lines
          .where((l) => l.id == q.lineId && l.goods)
          .firstOrNull;
      if (line == null || moves.containsKey(line.id)) {
        throw demoTillRefused(DkCode.dkl08, '{"reason":"line_unknown"}');
      }
      final units = counterQuantityUnits(q.quantity);
      if (units <= 0 ||
          units >
              counterQuantityUnits(line.quantity) -
                  (rec.returned[line.id] ?? 0)) {
        throw demoTillRefused(DkCode.dkl08, '{"reason":"return_beyond"}');
      }
      // #4372 -- a line that sold pieces takes back the pieces named: each one it sold and still out, as many as come
      // back
      final sale = _s.book[rec.correctsId]?.lines
          .where((o) => o.id == line.correctsLineId)
          .firstOrNull;
      final sold = sale?.pieces ?? const <String>[];
      if (sold.isNotEmpty && q.pieces.isEmpty) {
        throw demoTillRefused(DkCode.dkg25, 'name the pieces that come back');
      }
      for (final t in q.pieces) {
        if (!sold.contains(t) || _s.piecesBack.contains(t) || !back.add(t)) {
          throw demoTillRefused(DkCode.dkl08, '{"reason":"piece","tag":"$t"}');
        }
      }
      if (q.pieces.isNotEmpty &&
          counterQuantityUnits('${q.pieces.length}') != units) {
        throw demoTillRefused(DkCode.dkl08, '{"reason":"piece"}');
      }
      moves[line.id] = units;
    }
    for (final e in moves.entries) {
      rec.returned[e.key] = (rec.returned[e.key] ?? 0) + e.value;
    }
    // the stock gets back what the sale took, line by line
    final stock = _goods();
    for (final q in lines) {
      final line = rec.lines.firstWhere((l) => l.id == q.lineId);
      final sale = _s.book[rec.correctsId]?.lines.where((o) => o.id == line.correctsLineId).firstOrNull;
      if (stock == null || sale == null) continue;
      stock.takeBackAtCounter(rec.correctsId!, correctionId,
          line: sale.lineNo, quantity: ExactQuantity.parse(q.quantity), unit: sale.unit);
    }
    _s.piecesBack.addAll(back);
    _s.replayed[requestId] = true;
  }
}
