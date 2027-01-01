// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- issuing a standalone invoice whose answer may never come back.
//
// The server commits and then answers; a lost connection or an answer that
// does not decode leaves the commit UNKNOWN, not refused. The attempt -- the
// workspace, the draft, the CONFIRMED revision and the request id, captured
// when the person confirmed -- is kept, and the only thing offered is to
// LOOK: the receipt of THAT request in the attempt's own workspace. Looking
// never writes; a change of the selected workspace or account since does not
// move it. The request id makes a resend safe too: the server answers the
// invoice of the first attempt, never a second one.
import '../../../core/backend/open_requests.dart';
import '../../../core/backend/sent_requests.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/named_component.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/command_receipt.dart';
import '../domain/invoice_queries.dart';
import '../domain/previewed_document.dart';
import '../domain/standalone_invoice.dart';
import '../domain/standalone_missing.dart' show standaloneLineMissing;

/// What the person confirmed. Immutable, so a look concerns this attempt only.
final class StandaloneIssueAttempt {
  const StandaloneIssueAttempt({
    required this.workspaceId,
    required this.draftId,
    required this.revision,
    required this.requestId,
  });

  final String workspaceId;
  final String draftId;
  final int revision;

  /// Drawn once when the draft becomes an attempted command.
  final String requestId;
}

/// A saved draft and the document the server would freeze of it.
typedef CheckedDraft = ({StandaloneSaved basis, PreviewedDocument document});

class StandaloneIssuance {
  const StandaloneIssuance(this._commands, this._queries);

  final StandaloneInvoiceCommands _commands;
  final InvoiceQueries _queries;

  /// Saves [draft] and asks what issuing it would freeze: the saved draft and the server's own preview, or a refusal in the server's
  /// words, or not reached. Nothing is issued. A new draft is made once however often [first] has to ask for it.
  Future<CommandOutcome<CheckedDraft>> check({
    required String workspaceId,
    required StandaloneDraft draft,
    required FirstSave<StandaloneDraft, CheckedDraft> first,
  }) => runCommand(
    () => draft.draftId != null
        ? _saveAndPreview(workspaceId, draft)
        : first.save(
            draft,
            make: (draft, requestId) => _saveAndPreview(workspaceId, draft.madeBy(requestId)),
            change: (draft, made) => _saveAndPreview(workspaceId, draft.on(made.basis)),
          ),
    what: 'standalone invoice check failed',
  );

  /// The draft is there once it is saved: a preview that stopped leaves the request open, which finds that draft again.
  Future<CheckedDraft> _saveAndPreview(String workspaceId, StandaloneDraft draft) async {
    final saved = await _commands.saveDraft(workspaceId: workspaceId, draft: draft);
    final preview = await afterFirstWrite(
      () => _commands.preview(workspaceId: workspaceId, draftId: saved.draftId, revision: saved.revision),
    );
    return (basis: saved, document: preview);
  }

  /// Sends [attempt] once: the invoice, a refusal in the server's words, or
  /// not reached (a decoding or transport error), which is never a reason to
  /// try again by itself.
  Future<CommandOutcome<StandaloneIssued>> issue(
    StandaloneIssueAttempt attempt,
  ) => runCommand(
    () => _commands.issue(
      workspaceId: attempt.workspaceId,
      draftId: attempt.draftId,
      revision: attempt.revision,
      requestId: attempt.requestId,
    ),
    what: 'standalone invoice issue failed',
  );

  /// Reads THAT request's receipt in [attempt]'s own workspace: the invoice
  /// when it exists, otherwise the same [unknown] it started from. A missing
  /// receipt is only "not observed"; a failing read is not reached too.
  Future<CommandOutcome<StandaloneIssued>> look(
    StandaloneIssueAttempt attempt,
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
      TraceLogger.instance.error('money', 'standalone receipt unreadable',
          error: e, stackTrace: st);
      return lookUnreached(e);
    }
  }
}

/// The facts the server named when it refused a draft (`DKI01`, its detail:
/// stable keys such as `line_1_quantity`, `due_on`, `draft_stale`); empty for
/// any other failure. A line refused for a component of its item names it behind the fact
/// (`line_1_stock_not_enough:Milk`).
List<String> standaloneRefusalKeys(Object error) {
  final details = serverErrorDetails(error);
  if (serverErrorCode(error) != DkCode.dki01 || details == null || details.isEmpty) return const [];
  final component = namedComponentOf(error);
  return [
    for (final key in details.split(','))
      if (component != null && standaloneLineMissing(key) != null) '$key:$component' else key,
  ];
}
