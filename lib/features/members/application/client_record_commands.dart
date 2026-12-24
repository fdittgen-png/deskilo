// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- the one door for writing in a client record and recording a consent. What the form can check is
// checked first (nothing is sent for a draft the server would refuse); the server decides who may and whether the note
// or the consent is still the one that was read. A form keeps one [ClientRecordAttempt]: the same content sent again
// after an answer that never came carries the same request id, and the server answers it once.
import '../../../core/backend/sent_requests.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../domain/client_consent.dart';
import '../domain/client_record.dart';
import '../domain/client_record_reads.dart';
import '../domain/client_record_repository.dart';

/// What one open form keeps across its sends: a request id per content it asked for, and which had no answer.
class ClientRecordAttempt {
  final _ids = <String, String>{};
  final _sent = SentRequests();

  /// The outcome of [act], sent under the request id of [content]; [what] names it in the trace.
  Future<CommandOutcome<T>> _send<T>(
    List<Object?> content,
    Future<T> Function(String requestId) act, {
    required String what,
  }) async {
    final requestId = _idFor(content);
    return _sent.read(requestId, await runCommand(() => act(requestId), what: what));
  }

  String _idFor(List<Object?> content) => _ids.putIfAbsent(content.join(_fieldEnd), newRequestId);

  /// Ends each field of a content, so that two fields never read as one longer field.
  static const _fieldEnd = '\u001f';
}

/// A draft the form should not have sent: the server is not asked.
final class ClientRecordDraftInvalid {
  const ClientRecordDraftInvalid(this.consentProblems);

  final Set<ConsentProblem> consentProblems;
}

class ClientRecordCommands {
  const ClientRecordCommands(this._repository);

  final ClientRecordRepository _repository;

  /// Why [outcome] was refused, in the record's own terms; null when it was not refused by the server.
  static ClientRecordRefusal? refusalOf(CommandOutcome<Object?> outcome) => switch (outcome) {
    CommandRefused(:final refusal) when refusal.cause is! ClientRecordDraftInvalid =>
      ClientRecordRefusal.of(refusal.code, refusal.details),
    _ => null,
  };

  /// Whether a failed read [error] is the server saying the page is closed to the person.
  static bool isClosed(Object error) => switch (appFailureFrom(error)) {
    Refusal(:final code, :final details) => ClientRecordRefusal.of(code, details) == ClientRecordRefusal.closed,
    _ => false,
  };

  /// Opens a record of [category] for the customer [memberId]; done with its id.
  Future<CommandOutcome<String>> create(
    String workspaceId, {
    required String memberId,
    required String purpose,
    required ClientRecordCategory category,
    String? policyId,
    ClientRecordAttempt? attempt,
  }) {
    return (attempt ?? ClientRecordAttempt())._send(
      ['create', memberId, purpose.trim(), category.wire, policyId],
      (requestId) => _repository.create(
        workspaceId,
        memberId: memberId,
        purpose: purpose.trim(),
        category: category,
        policyId: policyId,
        requestId: requestId,
      ),
      what: 'client record not created',
    );
  }

  /// Writes [draft]: a new note or a correction over the revision read; done with the revision written.
  Future<CommandOutcome<int>> writeNote(String workspaceId, ClientNoteDraft draft, {ClientRecordAttempt? attempt}) {
    if (!draft.sendable) {
      return Future.value(const CommandRefused(Refusal(cause: ClientRecordDraftInvalid({}))));
    }
    return (attempt ?? ClientRecordAttempt())._send(
      ['note', draft.recordId, draft.noteId, draft.expectedRevision, draft.category.wire, draft.body],
      (requestId) => _repository.writeNote(workspaceId, draft, requestId: requestId),
      what: 'client note not written',
    );
  }

  /// Records [draft] for the customer [memberId] over the [consents] read; [byStaff] when the person recording it is
  /// not the customer. Done with the version recorded.
  Future<CommandOutcome<int>> recordConsent(
    String workspaceId,
    String memberId,
    ConsentDraft draft, {
    required bool byStaff,
    required List<ClientConsent> consents,
    ClientRecordAttempt? attempt,
  }) {
    final problems = checkConsent(draft, byStaff: byStaff, consents: consents);
    if (problems.isNotEmpty) {
      return Future.value(CommandRefused(Refusal(cause: ClientRecordDraftInvalid(problems))));
    }
    final expected = latestConsent(consents, draft.purpose)?.version ?? 0;
    return (attempt ?? ClientRecordAttempt())._send(
      ['consent', memberId, draft.purpose.trim(), draft.documentVersion.trim(), draft.decision.wire, expected,
       draft.evidence?.trim()],
      (requestId) => _repository.recordConsent(workspaceId, memberId, draft, expectedVersion: expected, requestId: requestId),
      what: 'client consent not recorded',
    );
  }

  /// Exports the record of the client [memberId] for the client, with the [reason]. The same reason sent again with the
  /// same [attempt] is the same export; the server asks again whether the person may have it.
  Future<CommandOutcome<ClientRecordExport>> export(
    String workspaceId, {
    required String memberId,
    required String reason,
    required ClientRecordAttempt attempt,
  }) {
    final sent = reason.trim();
    if (sent.isEmpty || sent.length > ClientRecordLimits.exportReason) {
      return Future.value(const CommandRefused(Refusal(cause: ClientRecordDraftInvalid({}))));
    }
    return attempt._send(
      ['export', memberId, sent],
      (requestId) => _repository.export(workspaceId, memberId: memberId, reason: sent, requestId: requestId),
      what: 'client record not exported',
    );
  }
}
