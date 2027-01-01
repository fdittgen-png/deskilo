// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one door for the bank statements: reading a file the bank produced
// (refused whole, with its reason, or sent whole), and the person's
// decisions on its movements. The server checks the flag, the rights, the
// line count and every match again; this refuses only what cannot be
// right, before anything is sent.
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show MatchResolution;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show supportedCurrencies;

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/bank/bank_file.dart';
import '../domain/bank/bank_import_settings.dart';
import '../domain/bank/bank_match.dart';
import '../domain/bank/bank_records.dart';
import '../domain/bank/bank_statement.dart';
import '../domain/bank/bank_statement_fit.dart';
import '../domain/bank/csv_statement.dart';
import 'bank_own_money_commands.dart';
import 'bank_request_ids.dart';
import 'bank_till_deposit_commands.dart';

/// What reading and importing one file came to: the server's answer, or
/// the reason the file was refused before anything was sent.
/// #4496 -- where a file goes: the bank account it is imported into (null: the one its statement's name names), and
/// for a CSV how it is read.
typedef BankImportInto = ({String? bankAccountId, BankCsvMapping? csv, BankQifReading? qif});

/// What importing one file came to. #5136 -- [originalLost]: the statement is imported and its file could not be
/// kept; importing the same file again keeps it.
typedef BankImportOutcome = ({
  BankImportResult? result,
  BankFileException? refused,
  BankAccountRefused? accountRefused,
  bool originalLost,
});

String _cut(String s, int width) => s.length <= width ? s : s.substring(0, width);

/// Whether [error] says that an invoice of a split owes another amount than the person saw.
bool bankDueChanged(Object error) => serverErrorCode(error) == DkCode.dk409;

/// Whether [error] says that a second person must approve what was to be booked.
bool bankNeedsSecondPerson(Object error) => serverErrorCode(error) == DkCode.dkx11;

/// Whether [error], met while an entry is undone, says that something of the movement still needs it.
bool bankEntryIsNeeded(Object error) => serverErrorCode(error) == DkCode.dkb04;

class BankImportCommands {
  BankImportCommands(this._repository, {BankRequestIds? requests, this._shownRefusal = _asAnswered})
    : _requests = requests ?? BankRequestIds();

  final BankStatementRepository _repository;

  /// A refusal as the page may show it: while the app is filmed, without the real name of a customer in it.
  final Object Function(Object refusal) _shownRefusal;

  static Object _asAnswered(Object refusal) => refusal;

  /// The ids of the splits and undoings sent and not answered yet.
  final BankRequestIds _requests;

  /// Reads [bytes] as [format] under [settings]' bounds, keeps the file as
  /// the statement's original and imports the statement; a file that
  /// cannot be read is refused whole and nothing is sent.
  Future<BankImportOutcome> importFile(
    String workspaceId, {
    required List<int> bytes,
    required String fileName,
    required BankFileFormat format,
    required BankImportSettings settings,
    BankImportInto into = const (bankAccountId: null, csv: null, qif: null),
  }) async {
    final (:bankAccountId, :csv, :qif) = into;
    final BankStatement statement;
    try {
      statement = fitBankStatement(
        parseBankFile(bytes, format: format, limits: settings.limits, csv: csv, qif: qif),
      );
    } on BankFileException catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'bank file refused: $e',
        error: e,
        stackTrace: st,
      );
      return (result: null, refused: e, accountRefused: null, originalLost: false);
    }
    final digest = sha256.convert(bytes).toString();
    final BankImportResult result;
    try {
      result = await _repository.importStatement(
        workspaceId,
        statement: statement,
        sourceSha256: digest,
        fileName: _cut(fileName, BankColumnWidths.fileName),
        bankAccountId: bankAccountId,
      );
    } on BankAccountRefused catch (e, st) {
      TraceLogger.instance.warn('money', 'bank statement refused for its account: $e', error: e, stackTrace: st);
      return (result: null, refused: null, accountRefused: e, originalLost: false);
    }
    // #2380 — the original after its statement: the server keeps a file only
    // for a statement its uploader imported (0621). #5136 -- a failed upload
    // of a new statement is said with the import, which did happen: importing
    // the same file again finds it repeated and keeps the file then. A
    // repeated file another member imported is theirs to keep, so its refusal
    // is logged, not reported.
    var originalLost = false;
    try {
      await _repository.storeOriginal(
        workspaceId,
        sourceSha256: digest,
        bytes: bytes,
      );
    } on Object catch (e, st) {
      originalLost = !result.repeated;
      TraceLogger.instance.warn(
        'money',
        'bank original of a ${result.repeated ? 'repeated' : 'new'} statement not kept: $e',
        error: e,
        stackTrace: st,
      );
    }
    return (result: result, refused: null, accountRefused: null, originalLost: originalLost);
  }

  /// Confirms [line] against [invoiceId] with the resolution its amount
  /// demands against [dueCents]: exact, under (accepted, a note is
  /// required) or over ([overResolution], a forced one needs a note).
  Future<BankLineStatus?> confirm(
    StoredBankLine line, {
    required String invoiceId,
    required int dueCents,
    MatchResolution overResolution = MatchResolution.overCreditNote,
    String note = '',
  }) => _repository.matchLine(
    line.id,
    invoiceId: invoiceId,
    resolution: line.amountCents == dueCents
        ? MatchResolution.exact
        : line.amountCents > dueCents
        ? overResolution
        : MatchResolution.underAccepted,
    note: note.trim(),
  );

  /// Confirms the sure matches of [batch] ([BankWorkList.sureBatch]), one after
  /// the other, and answers what became of each. One that fails stops none of
  /// the others. Each is sent under a request id of its own, which it keeps
  /// until the server answered, so what is sent again is never booked twice.
  Future<List<BankBatchLine>> confirmSureMatches(List<BankWorkItem> batch) async => [
    for (final item in batch)
      if (item.sureMatch case final match?) await _confirmSure(item, match.invoice),
  ];

  /// Lets [item] pay the whole of [invoice].
  Future<BankBatchLine> _confirmSure(BankWorkItem item, OpenInvoice invoice) async {
    final due = invoice.dueCents;
    try {
      final status = await allocate(item.line, parts: [(invoiceId: invoice.id, amountCents: due, dueCents: due)]);
      return (item: item, status: status, error: null);
      // Whatever went wrong is this movement's alone: the others are still sent.
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'a sure match of the batch was not saved', error: e, stackTrace: st);
      return (item: item, status: null, error: e);
    }
  }

  Future<BankLineStatus?> review(StoredBankLine line, {required bool duplicate}) =>
      _repository.reviewLine(line.id, duplicate: duplicate);

  Future<BankLineStatus?> reconcileOut(
    StoredBankLine line, {
    required String outgoingPaymentId,
  }) => _repository.reconcileOut(line.id, outgoingPaymentId: outgoingPaymentId);

  /// Undoes [line]'s reconciliation for [reason] under [requestId]; null
  /// when nothing was sent: the line reconciles nothing, or no reason is
  /// given. A reason longer than its column is cut to it.
  Future<BankLineStatus?> unreconcileOut(
    StoredBankLine line, {
    required String reason,
    required String requestId,
    String? paymentId,
  }) async {
    final why = reason.trim();
    // #5202 -- a movement partly mapped is undone payment by payment too.
    if ((line.status != BankLineStatus.reconciled && !line.isPartlyMapped) || why.isEmpty) return null;
    return _repository.unreconcileOut(
      line.id,
      reason: _cut(why, BankColumnWidths.unreconcileReason),
      requestId: requestId,
      paymentId: paymentId,
    );
  }

  /// Undoes [line]'s match to an invoice for [reason] under [requestId]; null
  /// when nothing was sent: the movement is not money in matched to an
  /// invoice, or no reason is given. A reason longer than its column is cut
  /// to it. The server decides whether this match is one it undoes and says
  /// why not in a refusal the caller shows.
  Future<BankLineStatus?> unmatchIn(
    StoredBankLine line, {
    required String reason,
    required String requestId,
  }) async {
    final why = reason.trim();
    // #5136 L3 -- a customer's payment with no invoice is taken back the same way; BK1 (#5213) a line attached
    // to a declared payment is detached.
    final undoable = line.status == BankLineStatus.matched || line.isCustomerPayment || line.declaredPayment != null;
    if (!undoable || !line.isMoneyIn || why.isEmpty) return null;
    return _repository.unmatchIn(
      line.id,
      reason: _cut(why, BankColumnWidths.unreconcileReason),
      requestId: requestId,
    );
  }

  /// Splits what is free of [line] over [parts], all of them or none; the
  /// rest stays its credit. Null when nothing was sent: it is not money in
  /// that can pay now, no part is given, one is not above zero or above its
  /// due amount, or an invoice is named twice.
  Future<BankLineStatus?> allocate(StoredBankLine line, {required List<BankSplitPart> parts, String note = ''}) async {
    final pays = switch (line.status) {
      BankLineStatus.open || BankLineStatus.recorded || BankLineStatus.matched => line.isMoneyIn,
      _ => false,
    };
    final fits = parts.every((p) => p.amountCents > 0 && p.amountCents <= p.dueCents);
    if (!pays || parts.isEmpty || !fits || {for (final p in parts) p.invoiceId}.length < parts.length) return null;
    final said = note.trim();
    try {
      return await _requests.send(
        '${line.id} pays ${[for (final p in parts) '${p.invoiceId}:${p.amountCents}/${p.dueCents}'].join(' ')} $said',
        (id) => _repository.allocateLine(line.id, parts: parts, note: said, requestId: id),
      );
    } on Object catch (e, st) {
      Error.throwWithStackTrace(_shownRefusal(e), st);
    }
  }

  /// Undoes what [line] paid on the invoice [invoiceId] for [reason]; its
  /// other parts stand. Null when nothing was sent: no part of it that stands
  /// is on that invoice, or no reason is given. A reason longer than its
  /// column is cut to it.
  Future<BankLineStatus?> unallocate(StoredBankLine line, {required String invoiceId, required String reason}) async {
    final why = _cut(reason.trim(), BankColumnWidths.unreconcileReason);
    if (why.isEmpty || !line.allocations.any((a) => a.invoiceId == invoiceId && !a.pending)) return null;
    return _requests.send(
      '${line.id} frees $invoiceId $why',
      (id) => _repository.unallocateLine(line.id, invoiceId: invoiceId, reason: why, requestId: id),
    );
  }

  /// #5136 L3 -- [line], money in still open, becomes [memberId]'s payment
  /// with no invoice yet; null when nothing was sent: it is not open money
  /// in, or no member is named.
  Future<BankLineStatus?> takeAsPayment(
    StoredBankLine line, {
    required String memberId,
    required String requestId,
  }) async {
    if (!line.isMoneyIn || line.status != BankLineStatus.open || memberId.isEmpty) {
      return null;
    }
    return _repository.takeAsPayment(line.id, memberId: memberId, requestId: requestId);
  }

  /// #5136 L5 -- [line], money out still open, pays [bill]; null when nothing
  /// was sent: it is not open money out, nothing is left of it, or nothing
  /// remains of the bill. #5202 -- the server pays the least of the two.
  Future<BankLineStatus?> payBill(
    StoredBankLine line, {
    required BillCandidate bill,
    required String requestId,
  }) async {
    if (line.isMoneyIn || line.status != BankLineStatus.open || line.leftCents <= 0 || bill.remainingCents <= 0) {
      return null;
    }
    return _repository.payBill(line.id, bill: bill, requestId: requestId);
  }

  /// #5136 L5 -- undoes [line]'s payment of a bill for [reason]: the line and
  /// the bill are open again. Null when nothing was sent: the line pays no
  /// bill, or no reason is given.
  Future<BankLineStatus?> reverseBillPayment(
    StoredBankLine line, {
    required String reason,
    required String requestId,
    String? paymentId,
  }) async {
    final why = reason.trim();
    // #5202 -- the payment named pays a bill, else the line's only one does.
    final paysBill = paymentId == null
        ? line.billPayment
        : line.payments.any((p) => p.id == paymentId && p.billPayment);
    if ((line.status != BankLineStatus.reconciled && !line.isPartlyMapped) || !paysBill || why.isEmpty) return null;
    return _repository.reverseBillPayment(
      line.id,
      reason: _cut(why, BankColumnWidths.unreconcileReason),
      requestId: requestId,
      paymentId: paymentId,
    );
  }

  /// #5136 L6 -- [line], money in still open, is the arrival of [payout]; null
  /// when nothing was sent: it is not open money in, or the payout is not of
  /// its amount.
  Future<BankLineStatus?> linkPayout(
    StoredBankLine line, {
    required PayoutCandidate payout,
    required String requestId,
  }) async {
    if (!line.isMoneyIn || line.status != BankLineStatus.open || payout.amountCents != line.amountCents) {
      return null;
    }
    return _repository.linkPayout(line.id, payoutId: payout.id, requestId: requestId);
  }

  /// #5136 L8 -- [line], still open, is set aside as [kind] with [note]; null
  /// when nothing was sent: it is not open, or [BankSetAsideKind.other] has no
  /// note. A note longer than its column is cut to it.
  Future<BankLineStatus?> setAside(
    StoredBankLine line, {
    required BankSetAsideKind kind,
    required String note,
    required String requestId,
  }) async {
    final said = note.trim();
    if (line.status != BankLineStatus.open || (kind == BankSetAsideKind.other && said.isEmpty)) return null;
    return _repository.setAside(
      line.id,
      kind: kind,
      note: _cut(said, bankSetAsideNoteWidth),
      requestId: requestId,
    );
  }

  /// Books what is left of [line] without a bill: a cost under [categoryId] with the rate [vatRateId] or none, or an
  /// income. The server refuses what may not be booked.
  Future<BankLineStatus?> book(StoredBankLine line, {required String note, required String requestId, String? categoryId, String? vatRateId}) =>
      _repository.bookLine(line.id, note: _cut(note.trim(), bankSetAsideNoteWidth), requestId: requestId, categoryId: categoryId, vatRateId: vatRateId);

  /// Books [feeCents] the bank kept of [line], money in, under [categoryId]: the invoices may take that much more.
  Future<BankLineStatus?> bookFee(StoredBankLine line, {required int feeCents, required String categoryId, required String requestId}) =>
      _repository.bookLine(line.id, note: '', requestId: requestId, categoryId: categoryId, feeCents: feeCents);

  /// Takes [entry] of [line] back for [reason]. The server refuses while a payment needs it.
  Future<BankLineStatus?> unbook(StoredBankLine line, BankLineEntry entry, {required String reason, required String requestId}) =>
      _repository.unbookLine(line.id, reason: _cut(reason.trim(), bankSetAsideNoteWidth), requestId: requestId, entryId: entry.id);

  /// #5136 L9 -- [line], set aside or a payout's arrival, is opened again for
  /// [reason]; null when nothing was sent: it is neither, or no reason is
  /// given. A reason longer than its column is cut to it.
  Future<BankLineStatus?> reopen(
    StoredBankLine line, {
    required String reason,
    required String requestId,
  }) async {
    final why = reason.trim();
    if (!line.status.isClosed || why.isEmpty) return null;
    return _repository.reopen(
      line.id,
      reason: _cut(why, BankColumnWidths.unreconcileReason),
      requestId: requestId,
    );
  }

  /// Money in [line] pays back the supplier's credit [creditId].
  Future<BankLineStatus?> matchSupplierCredit(StoredBankLine line, {required String creditId, required String requestId}) =>
      _repository.matchSupplierCredit(line.id, creditId: creditId, requestId: requestId);

  /// The supplier's refunds that [line] carries, taken back for [reason].
  Future<BankLineStatus?> unmatchSupplierCredit(StoredBankLine line, {required String reason, required String requestId}) =>
      _repository.unmatchSupplierCredit(line.id, reason: reason, requestId: requestId);

  BankTillDepositCommands get tillDeposits => BankTillDepositCommands(_repository);
  BankOwnMoneyCommands get ownMoney => BankOwnMoneyCommands(_repository);

  /// #5285 -- [line], open or set aside alone as a transfer between own
  /// accounts, and [other], one of the lines proposed for it, are the two
  /// sides of one transfer; null when nothing was sent: [line] is paired
  /// already, or [other] is not of the opposite amount.
  Future<BankLineStatus?> pair(
    StoredBankLine line, {
    required BankPairLine other,
    required String requestId,
  }) async {
    final alone = line.status == BankLineStatus.open ||
        (line.status == BankLineStatus.setAside && line.setAside?.kind == BankSetAsideKind.ownTransfer);
    if (!alone || line.pairedLine != null || other.amountCents != -line.amountCents) return null;
    return _repository.pairLines(line.id, otherLineId: other.id, requestId: requestId);
  }

  /// #5286 -- [line], money in still open, brought back [original], one of the
  /// payments out of its account proposed for it: each payment [original]
  /// made is undone for [reason] and a bill it paid is due again; null when
  /// nothing was sent: [line] is not open money in, [original] is not of its
  /// amount, or no reason is given.
  Future<BankLineStatus?> returnPayment(
    StoredBankLine line, {
    required BankPairLine original,
    required String reason,
    required String requestId,
  }) async {
    final said = reason.trim();
    if (!line.isMoneyIn || line.status != BankLineStatus.open || original.amountCents != -line.amountCents) return null;
    if (said.isEmpty) return null;
    return _repository.returnLine(original.id, returnLineId: line.id, reason: said, requestId: requestId);
  }

  /// BK1 (#5213) -- [line], money in still open, is attached to the declared
  /// payment [payment]; null when nothing was sent: it is not open money in, or
  /// the payment is not of its amount.
  Future<BankLineStatus?> attachDeclared(
    StoredBankLine line, {
    required DeclaredPayment payment,
    required String requestId,
  }) async {
    if (!line.isMoneyIn || line.status != BankLineStatus.open || payment.amountCents != line.amountCents) {
      return null;
    }
    return _repository.attachDeclared(line.id, paymentLedgerId: payment.id, requestId: requestId);
  }

  /// BK1 (#5204) -- [line], money out still open, paid back [refund]; null when
  /// nothing was sent: it is not open money out, or the refund is not of its
  /// amount.
  Future<BankLineStatus?> reconcileRefund(
    StoredBankLine line, {
    required RefundCandidate refund,
    required String requestId,
  }) async {
    if (line.isMoneyIn || line.status != BankLineStatus.open || refund.amountCents != -line.amountCents) {
      return null;
    }
    return _repository.reconcileRefund(line.id, invoiceId: refund.invoiceId, refundId: refund.refundId, requestId: requestId);
  }

  /// BK1 (#5204) -- [line]'s refund undone for [reason]; null when nothing was
  /// sent: it paid back no refund, or no reason is given. A reason longer than
  /// its column is cut to it.
  Future<BankLineStatus?> unreconcileRefund(
    StoredBankLine line, {
    required String reason,
    required String requestId,
  }) async {
    final why = reason.trim();
    if (!line.isRefund || why.isEmpty) return null;
    return _repository.unreconcileRefund(
      line.id,
      reason: _cut(why, BankColumnWidths.unreconcileReason),
      requestId: requestId,
    );
  }

  /// #2380 — the original file of [statement], as it was imported.
  Future<Uint8List> original(String workspaceId, StoredBankStatement statement) =>
      _repository.fetchOriginal(workspaceId, statement.sourceSha256);
}

/// What a spreadsheet's mapping still lacks, field by field.
enum BankCsvMappingProblem { account, currency, date, amount, duplicateColumn }

/// The problems of a mapping as the person filled it in: an account named
/// in at most [BankColumnWidths.account] characters, a currency of the
/// supported list, a date column and an amount column chosen, and no column
/// chosen for two meanings.
Set<BankCsvMappingProblem> bankCsvMappingProblems({
  required String account,
  required String currency,
  required int? dateColumn,
  required int? amountColumn,
  int? currencyColumn,
  List<int?> otherColumns = const [],
}) {
  final chosen = [
    dateColumn,
    amountColumn,
    currencyColumn,
    ...otherColumns,
  ].nonNulls.toList();
  return {
    if (account.trim().isEmpty ||
        account.trim().length > BankColumnWidths.account)
      BankCsvMappingProblem.account,
    if (currencyColumn == null &&
        !supportedCurrencies.contains(currency.trim().toUpperCase()))
      BankCsvMappingProblem.currency,
    if (dateColumn == null) BankCsvMappingProblem.date,
    if (amountColumn == null) BankCsvMappingProblem.amount,
    if (chosen.toSet().length < chosen.length)
      BankCsvMappingProblem.duplicateColumn,
  };
}
