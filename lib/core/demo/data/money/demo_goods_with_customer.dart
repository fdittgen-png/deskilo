// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's customers have of invoiced goods, as goods_with_customer_v1 lists it (1503): the question of a cancellation, the
// list "Delivered, not invoiced", and the draft that invoices what was kept again. The goods themselves move on the Demo's one
// ledger, each return through its book of returns.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_money.dart';
import '../demo_sold_parts.dart';
import '../demo_stock_ids.dart' show DemoStockPlace;
import '../demo_stock_ledger.dart';
import '../demo_stock_reversals.dart';
import 'demo_deliveries_domain.dart';
import 'standalone/demo_standalone_domain.dart';

/// The goods of a line that are out: how much of the line, and the movements that brought them.
typedef _OutLine = ({StandaloneLine line, ExactQuantity quantity, List<DemoGoodsOut> parts, bool onDelivery});

class DemoGoodsWithCustomer implements GoodsWithCustomerPort {
  /// Answers for the invoices of [_money], whose goods left [_ledger] and come back through [_returns].
  DemoGoodsWithCustomer(this._money, this._ledger, this._returns) {
    _money.standaloneInvoiceCommands
      ..goodsAtVoid = _atVoid
      ..goodsAgain = _intoInvoice;
  }

  final DemoMoney _money;
  final DemoStockLedger _ledger;
  final DemoStockReversals _returns;

  /// The cancelled invoice whose goods each draft invoices again.
  final Map<String, String> _draftOf = {};

  /// The lines of [invoiceId] whose goods are with the customer.
  List<_OutLine> _outOf(String invoiceId) {
    final issued = _money.standaloneInvoiceCommands.drafts.values.where((d) => d.invoiceId == invoiceId).firstOrNull;
    final apart = _money.standaloneInvoiceCommands.onDelivery.contains(invoiceId);
    final claimed = <DemoSoldGoods>{};
    final out = <_OutLine>[];
    for (final line in issued?.draft.lines ?? const <StandaloneLine>[]) {
      final item = line.itemId;
      if (item == null || line.supply != 'goods') continue;
      final open = [
        for (final document in {invoiceId, ..._ledger.deliveriesOf(invoiceId)})
          for (final s in _ledger.sold.of(document, itemId: item))
            if (!claimed.contains(s)) s,
      ];
      // what left with the invoice left line by line; of an item delivered apart, its first line has all of it
      final sold = apart ? open : open.take(1);
      claimed.addAll(sold);
      final moved = [for (final s in sold) ...s.movements];
      final parts = [for (final m in moved) ..._returns.stillOut(m.movementId, other: m.back)];
      if (parts.isEmpty) continue;
      final all = moved.fold(ExactQuantity.zero, (a, m) => a + m.quantity);
      final left = parts.fold(ExactQuantity.zero, (a, p) => a + p.left);
      // a line that is out whole keeps its own quantity and unit; of one that is out in part the goods are counted
      final quantity = left == all && !apart ? ExactQuantity.parse(line.quantity) : left;
      out.add((line: line, quantity: quantity, parts: parts, onDelivery: apart));
    }
    return out;
  }

  /// The lines of [invoiceId] that are out, as a person reads them.
  List<GoodsWithCustomer> _listed(String invoiceId) {
    final invoice = _money.invoices.firstWhere((i) => i.id == invoiceId);
    return [
      for (final o in _outOf(invoiceId))
        GoodsWithCustomer(
          invoiceId: invoiceId,
          number: invoice.number,
          lineId: o.line.lineId!,
          name: _ledger.itemOf(o.line.itemId!)?.name ?? o.line.description,
          quantity: o.quantity.text,
          unit: o.line.unitLabel,
          onDelivery: o.onDelivery,
          since: o.parts.map((p) => p.at).reduce((a, b) => a.isBefore(b) ? a : b),
          movements: [for (final p in o.parts) p.movementId],
        ),
    ];
  }

  @override
  Future<List<GoodsWithCustomer>?> ofInvoice(String workspaceId, String invoiceId) async =>
      _ledger.mine(workspaceId) ? _listed(invoiceId) : const [];

  @override
  Future<List<GoodsWithCustomer>?> ofCustomer(String workspaceId, String memberId) async => [
    if (_ledger.mine(workspaceId))
      for (final i in _money.invoices.reversed.toList())
        if (i.isVoided && i.memberId == memberId && i.creditOfInvoiceId == null) ..._listed(i.id),
  ];

  /// A refusal as the server gives it, for [reason].
  PostgrestException _refused(String reason) =>
      PostgrestException(message: reason, code: DkCode.dki04, details: jsonEncode({'reason': reason}));

  /// Checks what was answered for the goods of [invoiceId], and gives back what moves them once the invoice is cancelled.
  /// Without an answer all of them come back.
  Future<Future<void> Function()> _atVoid(String invoiceId, GoodsAnswers? answers) async {
    final out = _outOf(invoiceId);
    final lines = {for (final o in out) o.line.lineId!};
    if (answers != null && (answers.length != lines.length || !lines.containsAll(answers.keys))) {
      throw _refused('goods_unanswered');
    }
    final back = [
      for (final o in out)
        if (answers?[o.line.lineId] != GoodsWhere.out) ...o.parts,
    ];
    return () => _returns.bringBack(invoiceId, 'goods-void-$invoiceId', back);
  }

  @override
  Future<Map<String, Object?>> draftAgain(String workspaceId, String invoiceId) async {
    final commands = _money.standaloneInvoiceCommands;
    final out = {for (final o in _outOf(invoiceId)) o.line.lineId: o};
    final invoice = _money.invoices.where((i) => i.id == invoiceId && i.isVoided).firstOrNull;
    if (out.isEmpty || invoice == null) throw _refused('goods_not_out');
    final before = _draftOf.entries
        .where((e) => e.value == invoiceId && commands.drafts[e.key]?.invoiceId == null)
        .firstOrNull;
    var id = before?.key;
    if (id == null) {
      final old = commands.drafts.values.firstWhere((d) => d.invoiceId == invoiceId).draft;
      final today = DateTime(_money.clock().year, _money.clock().month, _money.clock().day);
      final due = old.dueOn.difference(old.serviceDate);
      final saved = await commands.saveDraft(
        workspaceId: workspaceId,
        draft: StandaloneDraft(
          subjectMemberId: old.subjectMemberId,
          serviceDate: today,
          dueOn: due.isNegative ? today : today.add(due),
          buyerReference: old.buyerReference,
          purchaseOrder: old.purchaseOrder,
          lines: [
            for (final l in old.lines)
              if (out[l.lineId] case final o?) l.copyWith(quantity: o.quantity.text),
          ],
        ),
      );
      id = saved.draftId;
      _draftOf[id] = invoiceId;
    }
    final kept = commands.drafts[id]!;
    return {
      'draft_id': id,
      'revision': kept.revision,
      'lines': [for (final l in kept.draft.lines) l.toWire()],
      'customer': kept.draft.subjectMemberId,
      'day': kept.draft.serviceDate.toIso8601String().substring(0, 10),
      'due': kept.draft.dueOn.toIso8601String().substring(0, 10),
      'reference': kept.draft.buyerReference,
      'order': kept.draft.purchaseOrder,
    };
  }

  /// Takes the goods the draft [draftId] invoices again into its invoice: they come to the main store, from where the invoice
  /// sells them at once, so no shelf changes. Null for any other draft; one whose goods are no longer there as its lines say
  /// is refused.
  Future<void> Function()? _intoInvoice(String draftId) => switch (_draftOf[draftId]) {
    final invoiceId? => () => _toStore(draftId, invoiceId),
    null => null,
  };

  /// Brings what [draftId] invoices again of [invoiceId] to the main store.
  Future<void> _toStore(String draftId, String invoiceId) async {
    final commands = _money.standaloneInvoiceCommands;
    final out = {for (final o in _outOf(invoiceId)) o.line.lineId: o};
    final parts = <DemoGoodsOut>[];
    for (final (i, l) in commands.drafts[draftId]!.draft.lines.indexed) {
      if (l.supply != 'goods') continue;
      final o = out[l.lineId];
      if (o == null || l.itemId != o.line.itemId || ExactQuantity.parse(l.quantity) != o.quantity) {
        throw commands.refused('line_${i + 1}_goods_out');
      }
      parts.addAll(o.parts);
    }
    await _returns.bringBack(invoiceId, 'goods-again-$draftId', parts, to: DemoStockPlace.main);
  }
}
