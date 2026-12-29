// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question the Demo asks when a credit note is cancelled, and what follows from its answers, as credit_note_goods_v1
// and credit_note_goods_settle do: goods that went out again are booked back to the customer, goods that stay here are open
// on their delivery again, and a closed order opens for them.
import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show CommercialLineV1, Invoice;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_money.dart';
import '../demo_stock_ledger.dart';
import '../demo_stock_reversals.dart';
import 'demo_credit_returns.dart';
import 'demo_deliveries_domain.dart';
import 'demo_goods_going_again.dart';

/// The closed sales orders of the Demo business, as the cancellation of a credit note reads and opens them.
abstract interface class DemoClosedOrders {
  /// The number of the order [orderId] when its rest is closed; null for every other order.
  String? closedNumber(String orderId);

  /// Opens the closed order [orderId] again, because the credit note [credit] was cancelled.
  Future<void> openAgain(String orderId, Invoice credit);
}

/// The refusal of a cancellation for [reason], with the [facts] it names.
PostgrestException demoVoidRefused(String reason, [Map<String, Object?> facts = const {}]) =>
    PostgrestException(message: reason, code: DkCode.dki04, details: jsonEncode({'reason': reason, ...facts}));

/// What one line of a credit note brought in and still lies here, with the movements that brought it.
typedef _Here = ({GoodsOfCreditNote goods, Set<String> movements, Set<String> orders});

class DemoCreditNoteGoods implements CreditNoteGoodsPort {
  /// Answers for the credit notes of [_money], whose goods came back into [_ledger] and leave it through [_returns].
  /// [_going] says what goes again, [_orders] keeps the orders that may be closed.
  DemoCreditNoteGoods(this._money, this._ledger, this._returns, this._going, this._orders) {
    _money.standaloneInvoiceCommands.creditGoodsAtVoid = _atVoid;
    _ledger.credits.counts = (id) => !(_noteOf(id)?.isVoided ?? false);
  }

  final DemoMoney _money;
  final DemoStockLedger _ledger;
  final DemoStockReversals _returns;
  final DemoGoodsGoingAgain _going;
  final DemoClosedOrders _orders;

  Invoice? _noteOf(String id) => _money.invoices.where((i) => i.id == id).firstOrNull;

  @override
  Future<List<GoodsOfCreditNote>?> ofCreditNote(String workspaceId, String creditNoteId) async =>
      _ledger.mine(workspaceId) ? [for (final h in _hereOf(creditNoteId)) h.goods] : const [];

  /// The lines of the credit note [id] whose goods lie here; none once it is cancelled.
  List<_Here> _hereOf(String id) {
    final note = _noteOf(id);
    if (note == null || note.isVoided) return const [];
    final back = _ledger.credits.backOf(id);
    return [
      for (final lineId in {for (final b in back) b.lineId})
        _lineOf(note, lineId, [for (final b in back) if (b.lineId == lineId) b]),
    ];
  }

  /// The line [lineId] of [note], of which [back] lies here.
  _Here _lineOf(Invoice note, String lineId, List<DemoCreditedBack> back) {
    final (:soldOn, :goods) = _ledger.credits.lineOf(note.id, lineId)!;
    final lines = note.lines.map((l) => l.commercial).whereType<CommercialLineV1>();
    final line = lines.firstWhere((l) => l.lineId == lineId);
    final sold = _ledger.credits.soldOf(soldOn, goods.itemId);
    final here = <(String, String?), ExactQuantity>{}, first = <String, ExactQuantity>{};
    for (final b in back) {
      final m = _ledger.core.movement(b.movementId)!;
      here[(m.itemId, m.variantId)] = (here[(m.itemId, m.variantId)] ?? ExactQuantity.zero) + b.still;
      final sale = _ledger.returns.firstLeft(b.sourceId);
      first[sale] = (first[sale] ?? ExactQuantity.zero) + b.still;
    }
    final parts = DemoCreditReturns.partsOf(sold);
    final gone = sold.fold(ExactQuantity.zero, (sum, s) => sum + s.quantity);
    // of an item made of others, as much lies here as of the part of which least does; in the unit of the line
    final quantity = [
      for (final MapEntry(:key, :value) in here.entries)
        _inLine(gone, value, parts[key]!.fold(ExactQuantity.zero, (sum, m) => sum + m.quantity),
            ExactQuantity.parse(line.quantity.text), goods.asked),
    ].reduce((a, b) => a < b ? a : b);
    final again = _money.standaloneInvoiceCommands.goodsOnDelivery() && _going.mayOpen(first);
    final closed = {
      if (again)
        for (final sale in first.keys)
          if (_going.documentOf(sale) case final order? when _orders.closedNumber(order) != null) order,
    };
    final places = {
      for (final b in back)
        if (_ledger.core.places[_ledger.core.movement(b.movementId)!.toLocationId] case final p?)
          if (p.name.isEmpty) p.code else p.name,
    };
    return (
      goods: GoodsOfCreditNote(
        lineId: lineId,
        name: _ledger.itemOf(goods.itemId)?.name ?? '',
        quantity: quantity.text,
        unit: line.unit.label,
        place: (places.toList()..sort()).join(', '),
        mayGoAgain: again,
        closedOrder: closed.isEmpty ? null : _orders.closedNumber(closed.first),
      ),
      movements: {for (final b in back) b.movementId},
      orders: closed,
    );
  }

  /// The part of [gone] that [here] is of [sold], counted as the line counts: [line] of it is [stock] in the store.
  static ExactQuantity _inLine(
    ExactQuantity gone,
    ExactQuantity here,
    ExactQuantity sold,
    ExactQuantity line,
    ExactQuantity stock,
  ) {
    final whole = sold.micro * stock.micro;
    return ExactQuantity.fromMicro((gone.micro * here.micro * line.micro * BigInt.two + whole) ~/ (whole * BigInt.two));
  }

  /// Checks what was answered for the goods of the credit note [id], and gives back what carries it out once the note is
  /// cancelled. Goods that are not at their place any more are refused here, so that nothing is cancelled. Without an answer
  /// they stay where they lie.
  Future<Future<void> Function()> _atVoid(String id, CreditGoodsAnswers? answers) async {
    final lines = _hereOf(id);
    if (answers == null || lines.isEmpty) return () async {};
    if (lines.any((l) => !answers.containsKey(l.goods.lineId))) throw demoVoidRefused('goods_unanswered');
    List<_Here> said(CreditGoodsWhere where) => [for (final l in lines) if (answers[l.goods.lineId] == where) l];
    final gone = {for (final l in said(CreditGoodsWhere.gone)) l.goods.lineId};
    final stay = [for (final l in said(CreditGoodsWhere.here)) if (l.goods.mayGoAgain) l];
    PostgrestException missing(DemoCreditedBack b) {
      final goods = lines.firstWhere((l) => l.goods.lineId == b.lineId).goods;
      return demoVoidRefused('goods_not_there', {'goods': goods.name, 'place': goods.place});
    }

    _returns.checkBack(id, gone, missing: missing);
    final note = _noteOf(id)!;
    return () async {
      _returns.putBack(id, gone);
      _ledger.returns.goAgain({for (final l in stay) ...l.movements});
      for (final order in {for (final l in stay) ...l.orders}) {
        await _orders.openAgain(order, note);
      }
      await _ledger.onBack?.call();
    };
  }
}
