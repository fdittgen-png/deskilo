// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_action_commands.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../validation/pending_validation.dart';
import '../demo_money.dart';
import 'demo_credit_note_goods.dart' show demoVoidRefused;
import 'demo_credit_note_refund.dart';
import 'demo_deliveries_domain.dart' show CreditGoodsAnswers, GoodsAnswers;

/// #2585 C2 — void / refund under a request id for the demo and the tests:
/// the act runs on the fake repository once, and its receipt is read back by
/// the same id through [DemoMoney.invoiceCommandOutcome].
class FakeInvoiceActionCommands implements InvoiceActionCommands {
  FakeInvoiceActionCommands(this._repo);

  final DemoMoney _repo;

  Future<void> _once(
    String invoiceId,
    String requestId,
    Future<void> Function() act,
  ) async {
    final receipts = _repo.invoiceReceipts;
    final invoice = _repo.invoices.firstWhere(
      (i) => i.id == invoiceId,
      orElse: () => throw StateError('unknown invoice'),
    );
    final key = '${invoice.workspaceId}|$requestId';
    if (receipts.containsKey(key)) return;
    await act();
    receipts[key] = invoiceId;
  }

  @override
  Future<String> createInvoiceOnce(InvoiceIssueCommand c) async {
    final receipts = _repo.invoiceReceipts;
    final key = '${c.workspaceId}|${c.requestId}';
    final known = receipts[key];
    if (known != null) return known;
    final id = await _repo.invoiceCommands.createInvoice(
      workspaceId: c.workspaceId,
      memberId: c.memberId,
      period: c.period,
      kind: c.kind,
    );
    return receipts[key] = id;
  }

  @override
  Future<String> replaceInvoiceOnce(InvoiceIssueCommand c) async {
    final receipts = _repo.invoiceReceipts;
    final key = '${c.workspaceId}|${c.requestId}';
    final known = receipts[key];
    if (known != null) return known;
    final id = await _repo.invoiceCommands.createInvoice(
      workspaceId: c.workspaceId,
      memberId: c.memberId,
      period: c.period,
      replacesId: c.replacesId,
      detailed: c.detailed,
      kind: c.kind,
      buyerReference: c.buyerReference,
      purchaseOrder: c.purchaseOrder,
      correctionReason: c.correctionReason,
    );
    return receipts[key] = id;
  }

  @override
  Future<String> settleInvoicesOnce({
    required String workspaceId,
    required String memberId,
    required List<String> invoiceIds,
    required String requestId,
    String note = '',
  }) async {
    final receipts = _repo.invoiceReceipts;
    final key = '$workspaceId|$requestId';
    final known = receipts[key];
    if (known != null) return known;
    final id = await _repo.invoiceCommands.settleInvoices(
      workspaceId: workspaceId,
      memberId: memberId,
      invoiceIds: invoiceIds,
      note: note,
    );
    return receipts[key] = id;
  }

  @override
  Future<void> voidInvoice(
    String invoiceId, {
    required String requestId,
    String reason = '',
    GoodsAnswers? goods,
    CreditGoodsAnswers? creditGoods,
  }) => _once(invoiceId, requestId, () async {
    final note = _repo.invoices.any((i) => i.id == invoiceId && i.creditOfInvoiceId != null);
    // a credit note is answered in words of its own: those of the other kind of document answer nothing
    if ((note ? goods : creditGoods) != null) throw demoVoidRefused('goods_unanswered');
    final commands = _repo.standaloneInvoiceCommands;
    final move = note
        ? await commands.creditGoodsAtVoid(invoiceId, creditGoods)
        : await commands.goodsAtVoid(invoiceId, goods);
    await _repo.invoiceCommands.voidInvoice(invoiceId);
    await move();
  });

  @override
  Future<void> settleCreditInvoice(
    String invoiceId, {
    required String requestId,
    String note = '',
    int? amountCents,
    DateTime? day,
    RefundWay? way,
  }) async {
    final credit = _repo.invoices.firstWhere(
      (i) => i.id == invoiceId,
      orElse: () => throw StateError('unknown invoice'),
    );
    final key = '${credit.workspaceId}|$requestId';
    final content = (invoiceId, note, amountCents, day, way);
    // Under an id that holds another payout it is refused, before anything is looked at.
    _repo.refundRequests.answerTo(key, content);
    await _once(invoiceId, requestId, () async {
      // Asked again, a request that waits is the same request.
      final waits =
          _repo.pendingReceipts[key] ??
          demoRefundRequest(_repo, credit, text: note, amountCents: amountCents, day: day, way: way);
      _repo.refundRequests.keep(key, content, waits ?? invoiceId);
      if (waits != null) {
        _repo.pendingReceipts[key] = waits;
        throw PendingValidationException(waits);
      }
      demoRefundPay(_repo, credit, text: note, amountCents: amountCents, day: day, way: way);
    });
  }
}
