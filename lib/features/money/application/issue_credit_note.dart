// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 A2 -- issuing a credit note of an issued invoice whose answer may never
// come back. The attempt (the workspace, the invoice, the lines and the request
// id, drawn when the person confirmed) is sent once; a lost answer is UNKNOWN,
// and the only thing offered is to look for the receipt of THAT request. The
// same request id never credits twice: the server answers the first credit.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/command_receipt.dart';
import '../domain/credit_note_check.dart';
import '../domain/invoice_queries.dart';
import '../domain/standalone_invoice.dart';

/// What the person confirmed. Immutable, so a look concerns this attempt only.
final class CreditNoteAttempt {
  const CreditNoteAttempt({
    required this.workspaceId,
    required this.invoiceId,
    required this.requestId,
    required this.lines,
    this.reason,
    this.goods,
  });

  final String workspaceId;
  final String invoiceId;
  final String requestId;
  final List<({String lineId, String quantity})> lines;

  /// A code of [CreditNoteReason] or the person's own words; null: none given.
  final String? reason;

  /// Where the credited goods go; null: back where they came from.
  final CreditNoteGoods? goods;
}

class CreditNoteIssuance {
  const CreditNoteIssuance(this._commands, this._queries);

  final StandaloneInvoiceCommands _commands;
  final InvoiceQueries _queries;

  /// Sends [attempt] once: the credit note, a refusal in the server's words,
  /// or not reached, which is never a reason to send it again by itself.
  Future<CommandOutcome<StandaloneIssued>> issue(CreditNoteAttempt attempt) =>
      runCommand(
        () => _commands.issueCreditNote(
          workspaceId: attempt.workspaceId,
          invoiceId: attempt.invoiceId,
          requestId: attempt.requestId,
          lines: attempt.lines,
          reason: attempt.reason,
          goods: attempt.goods,
        ),
        what: 'invoice credit note failed',
      );

  /// The figures of a credit note over [lines] before it is issued, each of
  /// them the server's; nothing is kept, so it may be asked again at any time.
  Future<CommandOutcome<CreditNotePreview>> preview({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) => runCommand(
    () => _commands.previewCreditNote(
      workspaceId: workspaceId,
      invoiceId: invoiceId,
      lines: lines,
      goods: goods,
    ),
    what: 'invoice credit note preview failed',
  );

  /// Reads THAT request's receipt in [attempt]'s own workspace: the credit
  /// note when it exists, otherwise the same [unknown] it started from.
  Future<CommandOutcome<StandaloneIssued>> look(
    CreditNoteAttempt attempt,
    CommandUnreached<StandaloneIssued> unknown,
  ) async {
    try {
      final receipt = await _queries.invoiceCommandOutcome(
        workspaceId: attempt.workspaceId,
        requestId: attempt.requestId,
      );
      return switch (receipt.state) {
        CommandReceiptState.applied => CommandDone(
          StandaloneIssued(
            invoiceId: receipt.invoiceId!,
            number: null,
            replayed: true,
          ),
        ),
        _ => unknown,
      };
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'credit note receipt unreadable',
        error: e,
        stackTrace: st,
      );
      return CommandUnreached(appFailureFrom(e));
    }
  }
}

/// Why the server refused a credit note, its figures or its payout, as the
/// app words it.
enum CreditNoteRefusal {
  /// A line was already credited meanwhile: less is left than was asked.
  overLeft,

  /// The invoice was marked erroneous meanwhile.
  voided,

  /// Credit notes are off for this business.
  featureOff,

  /// The payout waits for a second person.
  approval,

  /// Where the goods go is not one of the choices.
  goods,

  /// The place chosen for the goods takes none.
  goodsPlace,

  /// The reason has more characters than a credit note takes.
  reasonTooLong,

  /// The amount to pay back is not accepted.
  refundAmount,

  /// The way of paying back is not accepted.
  refundWay,

  /// The payout is dated in the future.
  refundDayFuture,

  /// The payout is dated before the credit note.
  refundDayBefore,

  /// A payout already waits, or everything is paid back.
  refundWaits,

  /// Nothing is to be paid back.
  nothingToRefund,

  /// More than is due was asked to be paid back.
  refundBeyond,

  /// The person has no right to it.
  noRight,

  /// The day lies in a closed period of the books.
  closedPeriod,

  /// Anything else: the invoice is no longer one a credit note corrects.
  other,
}

/// [refusal] in the app's terms, by its code and, where one code says several
/// things, by its detail; the closed period has no code of its own.
CreditNoteRefusal creditNoteRefusalOf(Refusal refusal) {
  final details = refusal.details ?? '';
  return switch (refusal.code) {
    DkCode.dki03 => CreditNoteRefusal.voided,
    DkCode.dki06 => CreditNoteRefusal.refundWaits,
    DkCode.dki11 => CreditNoteRefusal.nothingToRefund,
    DkCode.dk409 => CreditNoteRefusal.refundBeyond,
    DkCode.dkn01 => CreditNoteRefusal.noRight,
    DkCode.dki01 => _essentialOf(details),
    DkCode.dkb02 => switch (details) {
      'refund_amount' => CreditNoteRefusal.refundAmount,
      'refund_way' => CreditNoteRefusal.refundWay,
      'refund_day_future' => CreditNoteRefusal.refundDayFuture,
      'refund_day_before' => CreditNoteRefusal.refundDayBefore,
      _ => CreditNoteRefusal.other,
    },
    _ when (refusal.message ?? '').contains('closed period') =>
      CreditNoteRefusal.closedPeriod,
    _ => CreditNoteRefusal.other,
  };
}

/// What DKI01 misses, by its [details].
CreditNoteRefusal _essentialOf(String details) => switch (details) {
  'approval_required' => CreditNoteRefusal.approval,
  'goods' => CreditNoteRefusal.goods,
  'goods_place' => CreditNoteRefusal.goodsPlace,
  'reason_too_long' => CreditNoteRefusal.reasonTooLong,
  _ when details.contains('invoice_feature_disabled') =>
    CreditNoteRefusal.featureOff,
  _ when details.contains('_quantity_over') => CreditNoteRefusal.overLeft,
  _ => CreditNoteRefusal.other,
};
