// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366, #4372, #4611 -- a correction at the Demo's till: a new receipt citing the sale, its lines credited up to
// what is left of the original, the passes it sold taken back, a German till's correction frozen with its TSE; its
// money refunded and its goods (and tagged pieces) taken back.
import '../../../codes/dk_code.dart';
import '../demo_till_parts.dart';
import 'demo_till_domain.dart';
import 'demo_till_passes.dart';
import 'demo_till_rules.dart' show demoTillTax;
import 'demo_till_setup.dart';
import 'demo_till_store.dart';

class DemoTillCorrection {
  DemoTillCorrection(this._t, this._s, this._passes);

  final DemoTillSetup _t;
  final DemoTillStore _s;
  final DemoTillPasses _passes;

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
          )
          ..state = 'finalized'
          ..number = _s.number()
          ..finalizedAt = demoTillStamp(_t.clock, 10, _s.sales); // #4873
    _s.book[rec.id] = rec;
    // #4867 -- the correction is in the day of the till the sale was made on
    if (_s.soldOn[orig.id] case final till?) {
      _s.soldOn[rec.id] = till;
      _t.drawer?.recordCorrection(till, gross, number: rec.number);
    }
    final sold = _s.frozen[orig.id];
    if (_t.tse != null && sold != null) {
      _s.frozen[rec.id] = _correctionFrozen(sold, orig, rec); // #4611
    }
    return _s.replayed[requestId] = rec.number;
  }

  /// #4611 -- a German till's correction is frozen with what its TSE signed, the amounts it credits negative, as the
  /// server's correction is: the sale's document with the correction's lines, totals and the original it cites.
  Map<String, Object?> _correctionFrozen(
    Map<String, Object?> sold,
    DemoTillReceipt orig,
    DemoTillReceipt rec,
  ) {
    final t = rec.totals;
    final amounts = {
      'net_minor': '${t.netMinor}',
      'tax_minor': '${t.taxMinor}',
      'gross_minor': '${t.grossMinor}',
    };
    final lines = [
      for (final l in rec.lines)
        demoTillFrozenLine(
          TillLine(
            itemId: '',
            name: l.label,
            quantity: l.quantity,
            unit: l.unit,
          ),
          l.grossMinor,
          demoTillTax(l.grossMinor, _s.lineRates[l.id] ?? _t.vatPercent),
          vatPercent: _s.lineRates[l.id] ?? _t.vatPercent,
          currency: _t.currency,
        ),
    ];
    return {
      ...sold,
      'number': rec.number,
      'lines': lines,
      'totals': {...amounts, 'currency': _t.currency},
      'tax_breakdown': [
        for (final e in demoTillRatesOf(lines).entries) // #4819 by the rates the lines were sold at
          {'percent': e.key, 'category': 'S', 'gross_minor': '${e.value.gross}', 'net_minor': '${e.value.gross - e.value.tax}', 'tax_minor': '${e.value.tax}'},
      ],
      'corrects': {
        'receipt_id': orig.id,
        'number': orig.number,
        'reason': rec.reason,
      },
      'tse': _t.tse!.sign(
        number: rec.number,
        at: demoTillStamp(_t.clock, 10, _s.sales),
        grossMinor: -t.grossMinor,
        currency: _t.currency,
      ),
    };
  }

  Future<void> refund(
    String workspaceId, {
    required String requestId,
    required String correctionId,
    required List<CounterRefundPart> parts,
  }) async {
    if (_s.replayed.containsKey(requestId)) return;
    final rec = _s.correction(correctionId);
    final sum = parts.fold<int>(0, (a, p) => a + p.amountMinor);
    if (parts.any(
      (p) => p.amountMinor <= 0 || (p.kind != 'cash' && p.kind != 'other'),
    )) {
      throw demoTillRefused(DkCode.dkl06, 'refund_part');
    }
    if (rec.refunded + sum > rec.totals.grossMinor) {
      throw demoTillRefused(DkCode.dkl08, '{"reason":"refund_beyond"}');
    }
    rec.refunded += sum;
    // #4868 -- the money given back leaves that till: cash out of its drawer
    if (_s.soldOn[rec.id] case final till?) {
      for (final p in parts) {
        _t.drawer?.recordRefund(till, p.kind, p.amountMinor);
      }
    }
    _s.replayed[requestId] = true;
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
    _s.piecesBack.addAll(back);
    _s.replayed[requestId] = true;
  }
}
