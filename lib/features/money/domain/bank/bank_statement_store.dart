// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one door to the bank statements a space keeps: reading them, importing
// one, and every decision a person takes on a movement. The server checks the
// flag and every right; the Demo keeps its own by the same rules. Pure Dart.
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show MatchResolution;

import 'bank_records.dart';
import 'bank_statement.dart';

/// The statements of a space, the movements of one, and the person's
/// decisions on them. The server checks the flag and every right.
abstract interface class BankStatementRepository {
  Future<List<StoredBankStatement>> fetchStatements(String workspaceId);

  Future<List<StoredBankLine>> fetchLines(String statementId);

  /// #2380 — keeps the file's [bytes] as the original of the statement
  /// read from it, under its digest [sourceSha256]. Keeping the same file
  /// again is not an error: the bytes are the same.
  Future<void> storeOriginal(
    String workspaceId, {
    required String sourceSha256,
    required List<int> bytes,
  });

  /// #2380 — the original file of a statement, as it was imported.
  Future<Uint8List> fetchOriginal(String workspaceId, String sourceSha256);

  /// Imports [statement] read from a file whose bytes digest to
  /// [sourceSha256]; the same digest imports nothing a second time.
  /// #4496 -- into the bank account [bankAccountId]: its earlier movements are
  /// found whichever name their files gave the account. Null: the account the
  /// statement's own name names.
  Future<BankImportResult> importStatement(
    String workspaceId, {
    required BankStatement statement,
    required String sourceSha256,
    required String fileName,
    String? bankAccountId,
  });

  /// The writes below answer the line's status after them; null when the
  /// write was done but its status is one this build does not know (#3913):
  /// the write is not refused, and the list is read again.
  ///
  /// Confirms money in against [invoiceId] with the resolution its amount
  /// demands.
  Future<BankLineStatus?> matchLine(
    String lineId, {
    required String invoiceId,
    required MatchResolution resolution,
    required String note,
  });

  /// A movement that resembled another statement's: a duplicate, or a
  /// second genuine movement.
  Future<BankLineStatus?> reviewLine(String lineId, {required bool duplicate});

  /// Money out confirmed against a payment reported as made.
  Future<BankLineStatus?> reconcileOut(
    String lineId, {
    required String outgoingPaymentId,
  });

  /// Undoes the reconciliation of money out, once, for [reason]: the
  /// movement is open again and its payment reported again; the undoing is
  /// kept on record. The same [requestId] again changes nothing. #5202 --
  /// [paymentId] names the payment to unlink of a movement that carries
  /// several; null is its only one.
  Future<BankLineStatus?> unreconcileOut(
    String lineId, {
    required String reason,
    required String requestId,
    String? paymentId,
  });

  /// Undoes the match of money in to an invoice, once, for [reason] (0650):
  /// the invoice is open again, the movement keeps its payment and reads
  /// [BankLineStatus.recorded], and the undoing is kept on record. Only the
  /// exact, single-payment, open-period match is undone: the server refuses
  /// the others with a known code. The same [requestId] again changes
  /// nothing.
  Future<BankLineStatus?> unmatchIn(
    String lineId, {
    required String reason,
    required String requestId,
  });

  /// Splits what is free of money in over [parts], all of them or none; what
  /// no part takes stays its credit. The same [requestId] with the same parts
  /// answers its first answer.
  Future<BankLineStatus?> allocateLine(
    String lineId, {
    required List<BankSplitPart> parts,
    required String note,
    required String requestId,
  });

  /// Undoes what money in paid on [invoiceId] for [reason]; its other parts
  /// stand and the money is free again. The same [requestId] again changes
  /// nothing.
  Future<BankLineStatus?> unallocateLine(
    String lineId, {
    required String invoiceId,
    required String reason,
    required String requestId,
  });

  /// #5136 L3 -- money in becomes [memberId]'s payment with no invoice yet:
  /// it reads [BankLineStatus.recorded] and waits in /invoices "To do". Its
  /// undo is [unmatchIn], which reverses the payment and opens the line again.
  /// The same [requestId] again changes nothing.
  Future<BankLineStatus?> takeAsPayment(
    String lineId, {
    required String memberId,
    required String requestId,
  });

  /// #5136 L5 -- money out pays the supplier's bill [bill]: the payment is
  /// reported on the line's value day and reconciled with it in one act.
  /// #5202 -- for the least of what is left of the line and what remains
  /// of the bill. What credit notes took off a bill offered with it
  /// ([BillCandidate.creditedCents]) is paid too, and the supplier owes it.
  /// The same [requestId] again changes nothing.
  Future<BankLineStatus?> payBill(
    String lineId, {
    required BillCandidate bill,
    required String requestId,
  });

  /// #5136 L5 -- undoes a movement out that pays a bill AND reverses that
  /// payment, for [reason]: the movement is open again and the bill too.
  /// [unreconcileOut] undoes the link alone and leaves the bill paid.
  /// #5202 -- [paymentId] as for [unreconcileOut].
  Future<BankLineStatus?> reverseBillPayment(
    String lineId, {
    required String reason,
    required String requestId,
    String? paymentId,
  });

  /// #5136 L6 -- money in still open is the arrival of the provider's payout
  /// [payoutId]: the line names it and nothing is posted (the provider's report
  /// posts the payout). The same [requestId] again changes nothing.
  Future<BankLineStatus?> linkPayout(
    String lineId, {
    required String payoutId,
    required String requestId,
  });

  /// #5136 L8 -- a line still open is set aside as [kind] with [note]: it needs
  /// no match. No expense is recorded and no transfer balanced. The same
  /// [requestId] again changes nothing.
  Future<BankLineStatus?> setAside(
    String lineId, {
    required BankSetAsideKind kind,
    required String note,
    required String requestId,
  });

  /// Books what is left of a movement without a bill: a cost filed under
  /// [categoryId], with the rate [vatRateId] or none, for money out; an income
  /// for money in. With [feeCents], for money in alone, that much is the fee the
  /// bank kept, and the invoices may take it beside the movement. The same
  /// [requestId] again changes nothing.
  Future<BankLineStatus?> bookLine(
    String lineId, {
    required String note,
    required String requestId,
    String? categoryId,
    String? vatRateId,
    int? feeCents,
  });

  /// Books what is left of a movement as the owner's own money: put in with
  /// money in, taken out with money out, no income and no cost. A movement set
  /// aside as private may become that too. The same [requestId] again changes
  /// nothing.
  Future<BankLineStatus?> bookOwnMoney(String lineId, {required String note, required String requestId});

  /// The account the books keep the owner's own money of the movement on.
  Future<BankOwnAccount> fetchOwnMoneyAccount(String lineId);

  /// Takes the entry [entryId] (null: the only one) back for [reason]. The same
  /// [requestId] again changes nothing.
  Future<BankLineStatus?> unbookLine(
    String lineId, {
    required String reason,
    required String requestId,
    String? entryId,
  });

  /// What equal movements ended as last time, by the open movement of
  /// [statementId] each is proposed for.
  Future<Map<String, BankLastTime>> fetchLastTime(String statementId);

  /// #5136 L9 -- a line set aside or a payout's arrival is opened again, for
  /// [reason]; the record stays. The same [requestId] again changes nothing.
  Future<BankLineStatus?> reopen(
    String lineId, {
    required String reason,
    required String requestId,
  });

  /// #5285 -- [lineId] and [otherLineId], a debit and a credit of two accounts
  /// of the business of one amount, are the two sides of a transfer between
  /// own accounts: both are set aside as one and name each other; nothing is
  /// booked. [reopen] of either frees both. The same [requestId] again changes
  /// nothing.
  Future<BankLineStatus?> pairLines(
    String lineId, {
    required String otherLineId,
    required String requestId,
  });

  /// #5286 -- [lineId], a payment out, came back as [returnLineId], a later
  /// credit of its account of its amount: each payment [lineId] carries is
  /// unlinked and a payable's payment it made reversed, for [reason]; both
  /// lines are set aside as a payment that came back and name each other.
  /// [reopen] of either frees both. The same [requestId] again changes nothing.
  Future<BankLineStatus?> returnLine(
    String lineId, {
    required String returnLineId,
    required String reason,
    required String requestId,
  });

  /// BK1 (#5213) -- money in still open is attached to the payment a customer
  /// declared and the business confirmed, [paymentLedgerId], of its amount: no
  /// second credit, the invoices stay settled as they were. Its undo is
  /// [unmatchIn], which detaches the line and leaves the payment as it is.
  /// The same [requestId] again changes nothing.
  Future<BankLineStatus?> attachDeclared(
    String lineId, {
    required String paymentLedgerId,
    required String requestId,
  });

  /// BK1 (#5204) -- money out still open is the refund paid on the credit
  /// note [invoiceId], refunded for its amount: the line names it and no
  /// payment out is written. [refundId] names the recorded part it paid; null
  /// for a refund recorded without one. The same [requestId] again changes
  /// nothing.
  Future<BankLineStatus?> reconcileRefund(
    String lineId, {
    required String invoiceId,
    String? refundId,
    required String requestId,
  });

  /// #5201 -- the line the purchase [purchaseId] was recorded from and the
  /// lines that carry a payment of it; empty for who does not read the bank
  /// statements.
  Future<PurchaseBankLines> fetchPurchaseLines(String workspaceId, String purchaseId);

  /// Money in pays back what a supplier owes on [creditId]: the smaller of what
  /// is left of the movement and of the credit. The same [requestId] again
  /// changes nothing.
  Future<BankLineStatus?> matchSupplierCredit(
    String lineId, {
    required String creditId,
    required String requestId,
  });

  /// Undoes every refund of a supplier that money in carries, for [reason]: the
  /// movement is open again and the credits are owed again. The same
  /// [requestId] again changes nothing.
  Future<BankLineStatus?> unmatchSupplierCredit(
    String lineId, {
    required String reason,
    required String requestId,
  });

  /// Money in is the cash the closing [sessionId] of a till sent to the bank: the smaller of what is left of the
  /// movement and of that cash. The same [requestId] again changes nothing.
  Future<BankLineStatus?> matchTillDeposit(String lineId, {required String sessionId, required String requestId});

  /// Undoes every deposit of a till that money in carries, for [reason]: the movement is open again and the cash is on
  /// its way again. The same [requestId] again changes nothing.
  Future<BankLineStatus?> unmatchTillDeposit(String lineId, {required String reason, required String requestId});

  /// Money in paid the card sales of [days]: they are closed together. What the movement brought less is the charge of
  /// the bank ([feeCents]) or, with [restOpen], still to come; the server refuses a difference nobody explained. The
  /// same [requestId] again changes nothing.
  Future<BankLineStatus?> matchTillCards(
    String lineId, {
    required List<TillCardDay> days,
    required bool restOpen,
    required String requestId,
    int? feeCents,
  });

  /// Takes back every day of card sales that money in paid, with the charge, for [reason]. The same [requestId] again
  /// changes nothing.
  Future<BankLineStatus?> unmatchTillCards(String lineId, {required String reason, required String requestId});

  /// Money in is what a payment service paid out of the payments [paymentIds], recorded by hand and each whole. What it
  /// brought less is the fee of the service: [feeCents] books it, [feeBillId] names the bill it stands in already; the
  /// server refuses any other difference. The same [requestId] again changes nothing.
  Future<BankLineStatus?> matchRecordedPayments(
    String lineId, {
    required List<String> paymentIds,
    required String requestId,
    int? feeCents,
    String? feeBillId,
  });

  /// Takes back the payments a payout holds, with the fee booked with them, for [reason]; a bill stays as it is. The same
  /// [requestId] again changes nothing.
  Future<BankLineStatus?> unmatchRecordedPayments(String lineId, {required String reason, required String requestId});

  /// BK1 (#5204) -- undoes [reconcileRefund] for [reason]: the movement is open
  /// again and the refund stays recorded. The same [requestId] again changes
  /// nothing.
  Future<BankLineStatus?> unreconcileRefund(
    String lineId, {
    required String reason,
    required String requestId,
  });
}
