// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'command_receipt.dart';
import 'credit_note_goods.dart';
import 'goods_with_customer.dart';

/// #2585 C2 — the two acts on an EXISTING invoice that answer no new id,
/// sent under the attempt's own request id (RPCs `request_invoice_void_v1`
/// and `request_refund_v1`, 0463). The server records a receipt in the same
/// transaction as the effect, so a lost answer is read back by the id
/// ([InvoiceQueries.invoiceCommandOutcome]) and the same id never acts twice.
///
/// Both return normally when applied and throw a pending-validation
/// exception when a policy holds the act.
abstract interface class InvoiceActionCommands {
  /// Tags [invoiceId] erroneous, the sole one-way change on an issued
  /// invoice. [goods] says for each line whose goods are out where they are;
  /// null says nothing, and all of them come back. [creditGoods] says the same
  /// of a credit note, whose goods lie here; null says nothing, and nothing
  /// moves. At most one of the two is given: the one of the document's kind.
  Future<void> voidInvoice(
    String invoiceId, {
    required String requestId,
    String reason = '',
    GoodsAnswers? goods,
    CreditGoodsAnswers? creditGoods,
  });

  /// Settles the NEGATIVE invoice [invoiceId] — a credit note the business
  /// pays — through the refund policy: [amountCents] of it (null: all that is
  /// still to be paid back) on the calendar day [day] (null: today), the way
  /// [way]. [RefundWay.credit] pays nothing out and keeps the part for the
  /// customer's next invoice.
  Future<void> settleCreditInvoice(
    String invoiceId, {
    required String requestId,
    String note = '',
    int? amountCents,
    DateTime? day,
    RefundWay? way,
  });

  /// The direct issue the invoicing wizard and the sweep use (RPC
  /// `create_invoice_receipted_v1`, 0464): no validation policy, as before,
  /// but one receipt per [InvoiceIssueCommand.requestId]. A constituent that
  /// already committed replays its original id instead of failing on "already
  /// invoiced". Returns the invoice id.
  Future<String> createInvoiceOnce(InvoiceIssueCommand command);

  /// The correction of an erroneous invoice (RPC
  /// `create_invoice_replacement_v1`, 0465): issues directly, voids the
  /// replaced one in the same step and records one receipt under
  /// [InvoiceIssueCommand.requestId]. [InvoiceIssueCommand.replacesId] is
  /// required. Returns the new invoice's id; the same id replays it.
  Future<String> replaceInvoiceOnce(InvoiceIssueCommand command);

  /// Regroups [invoiceIds] into ONE invoice the member pays (RPC
  /// `settle_invoices_v1`, 0464) under [requestId]. Returns the settlement's
  /// id; the same id with the same set answers the same settlement.
  Future<String> settleInvoicesOnce({
    required String workspaceId,
    required String memberId,
    required List<String> invoiceIds,
    required String requestId,
    String note = '',
  });
}
