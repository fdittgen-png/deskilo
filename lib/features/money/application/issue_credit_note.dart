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
import '../domain/invoice_queries.dart';
import '../domain/standalone_invoice.dart';

/// What the person confirmed. Immutable, so a look concerns this attempt only.
final class CreditNoteAttempt {
  const CreditNoteAttempt({
    required this.workspaceId,
    required this.invoiceId,
    required this.requestId,
    required this.lines,
  });

  final String workspaceId;
  final String invoiceId;
  final String requestId;
  final List<({String lineId, String quantity})> lines;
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
        ),
        what: 'invoice credit note failed',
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

/// Why the server refused a credit note, as the sheet words it.
enum CreditNoteRefusal {
  /// A line was already credited meanwhile: less is left than was asked.
  overLeft,

  /// The invoice was marked erroneous meanwhile.
  voided,

  /// Credit notes are off for this business.
  featureOff,

  /// Anything else: the invoice is no longer one a credit note corrects.
  other,
}

/// [refusal] in the sheet's terms (DKI01 with its details, DKI03).
CreditNoteRefusal creditNoteRefusalOf(Refusal refusal) {
  final details = refusal.details ?? '';
  return switch (refusal.code) {
    DkCode.dki03 => CreditNoteRefusal.voided,
    DkCode.dki01 when details.contains('invoice_feature_disabled') =>
      CreditNoteRefusal.featureOff,
    DkCode.dki01 when details.contains('_quantity_over') =>
      CreditNoteRefusal.overLeft,
    _ => CreditNoteRefusal.other,
  };
}
