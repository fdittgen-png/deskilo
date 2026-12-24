// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 A2 -- issuing a credit note of an issued invoice whose answer may never
// come back. The attempt (the workspace, the invoice, the lines and the request
// id, drawn when the person confirmed) is sent once; a lost answer is UNKNOWN,
// and the only thing offered is to look for the receipt of THAT request. The
// same request id never credits twice: the server answers the first credit.
import '../../../core/backend/sent_requests.dart';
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

/// Previews and issues credit notes, and looks for a lost answer.
class CreditNoteIssuance {
  const CreditNoteIssuance(this._commands, this._queries);

  final StandaloneInvoiceCommands _commands;
  final InvoiceQueries _queries;

  /// Sends [attempt] once: the credit note, a refusal in the server's words,
  /// or not reached, which is never a reason to send it again by itself. A
  /// server that stopped issued nothing, unless an earlier answer to the same
  /// request was lost: then that one may stand.
  Future<CommandOutcome<StandaloneIssued>> issue(CreditNoteAttempt attempt) async =>
      sentRequests.read(
        attempt.requestId,
        await runCommand(
          () => _commands.issueCreditNote(
            workspaceId: attempt.workspaceId,
            invoiceId: attempt.invoiceId,
            requestId: attempt.requestId,
            lines: attempt.lines,
            reason: attempt.reason,
            goods: attempt.goods,
          ),
          what: 'invoice credit note failed',
        ),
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
      return lookUnreached(e);
    }
  }
}
